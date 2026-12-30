import XCTest
@testable import Model
@testable import YAML
@testable import Engine
@testable import JetStream
@testable import Passport

final class TestClock {
    var now = ISO8601DateFormatter().date(from: "2026-12-01T09:00:00Z")!
    func advance(days: Int) { now = now.addingTimeInterval(TimeInterval(days * 86_400)) }
}

final class AvalonCoreTests: XCTestCase {
    var clock: TestClock!
    var services: GroundServices!
    var tower: FlightTower!
    let captain = TowerMember(id: "M-CAP", displayName: "Captain", role: .captain)
    let coCaptain = TowerMember(id: "M-CO", displayName: "Co-Captain", role: .coCaptain)
    let passenger = TowerMember(id: "M-PAX", displayName: "Passenger", role: .passenger)
    let advisor = CrewMember(id: "CW-ADV", displayName: "Advisor", role: .pilot, airlineId: "AL-WM")
    let attorney = CrewMember(id: "CW-ATT", displayName: "Attorney", role: .pilot, airlineId: "AL-LAW")
    let agent = CrewMember(id: "CW-AGT", displayName: "Agent", role: .crew, kind: .agent, airlineId: "AL-LAW")
    var advisorCred: Credential!
    var attorneyCred: Credential!
    var agentCred: Credential!

    var review: BoardingPass { tower.journey.boardingPasses[0] }
    var trust: BoardingPass { tower.journey.boardingPasses[1] }
    var sign: BoardingPass { tower.journey.boardingPasses[2] }

    override func setUpWithError() throws {
        clock = TestClock()
        services = .inMemory()
        let pkg = SampleCatalog.protectedEstate
        let c = clock!
        tower = FlightTower.create(from: pkg.journeyTemplates[0], in: pkg, captain: captain,
                                   others: [coCaptain, passenger], start: c.now, services: services, clock: { c.now })
        tower.human = HumanGate(.notRequired)   // HumanGateTests covers the real thing
        advisorCred = try tower.addCrew(advisor, to: tower.journey.boardingPasses[0].id, by: captain.id)
        attorneyCred = try tower.addCrew(attorney, to: tower.journey.boardingPasses[1].id, by: captain.id)
        agentCred = try tower.addCrew(agent, to: tower.journey.boardingPasses[1].id, by: captain.id)
        try tower.linkConnector(Connector(id: "C-1", type: .storage, provider: "dropbox", auth: "iOS Files",
                                          rootPath: "/Avalon", capabilities: ["read"]), by: captain.id)
        try tower.addRepository(connectorId: "C-1", path: "/Avalon/Estate", by: captain.id)
    }

    func crewProposal(_ crew: CrewMember, _ bp: BoardingPass, _ change: StatusChange? = nil,
                      notice: DeliverableNotice? = nil, actions: [ActionRequest] = [], message: String = "update") -> Proposal {
        Proposal(boardingPassId: bp.id, authorId: crew.id, authorType: .crew, reportedAt: clock.now, message: message,
                 statusChange: change, deliverableNotice: notice, actionRequests: actions)
    }

    /// Departs and lands the review flight with a filed deliverable.
    func completeReview() throws {
        var p = tower.submit(crewProposal(advisor, review, StatusChange(status: .departed)), credentialId: advisorCred.id)
        try tower.approve(p.id, by: captain.id)
        p = tower.submit(crewProposal(advisor, review, StatusChange(status: .landed),
                                      notice: DeliverableNotice(title: "Summary", sentVia: "secure email")),
                         credentialId: advisorCred.id)
        try tower.approve(p.id, by: captain.id)
        let d = tower.journey.deliverables.first { $0.boardingPassId == review.id }!
        try tower.markDeliverable(d.id, as: .filed, filedPath: "/Avalon/Estate/summary.pdf", by: captain.id)
    }

    // MARK: Template instantiation

    func testPackageCreatesBoardingPassesInSequence() {
        let passes = tower.journey.boardingPasses
        XCTAssertEqual(passes.map(\.code), ["PE-101", "PE-201", "PE-301", "PE-401"])
        XCTAssertEqual(passes[2].kind, .customs)
        XCTAssertEqual(passes[1].dependsOn, [passes[0].id])
        XCTAssertEqual(passes[1].engineIds, ["hcs.decision-nudge"])
        XCTAssertNotNil(tower.runner.packageEngines["hcs.decision-nudge"])
    }

    // MARK: Governance

    func testCrewProposalWaitsForCaptain() throws {
        let p = tower.submit(crewProposal(advisor, review, StatusChange(status: .departed)), credentialId: advisorCred.id)
        XCTAssertEqual(p.status, .pending)
        XCTAssertEqual(review.status, .scheduled, "Nothing changes until a Captain approves")
        let notifier = services.notifier as! InMemoryNotifier
        XCTAssertTrue(notifier.sent.contains { $0.recipientId == captain.id })
        let approved = try tower.approve(p.id, by: coCaptain.id)
        XCTAssertEqual(approved.status, .approved)
        XCTAssertEqual(review.status, .departed)
    }

    func testOnlyCommittersCanApprove() {
        let p = tower.submit(crewProposal(advisor, review, StatusChange(status: .departed)), credentialId: advisorCred.id)
        XCTAssertThrowsError(try tower.approve(p.id, by: passenger.id))
    }

    func testPassengerCannotPropose() {
        let p = tower.submit(Proposal(boardingPassId: review.id, authorId: passenger.id, authorType: .member,
                                      reportedAt: clock.now, message: "x", statusChange: StatusChange(status: .departed)))
        XCTAssertEqual(p.status, .blocked)
    }

    func testCrewOutsideScopeIsBlocked() {
        let p = tower.submit(crewProposal(advisor, trust, StatusChange(status: .departed)), credentialId: advisorCred.id)
        XCTAssertEqual(p.status, .blocked)
    }

    func testRevokedCredentialIsBlocked() throws {
        try tower.revokeCredential(advisorCred.id, by: captain.id)
        let p = tower.submit(crewProposal(advisor, review, StatusChange(status: .departed)), credentialId: advisorCred.id)
        XCTAssertEqual(p.status, .blocked)
    }

    func testAgentCannotRequestAccessChanges() {
        let p = tower.submit(crewProposal(agent, trust, actions: [ActionRequest(type: .shareFolderLink,
                                                                                params: ["credentialId": agentCred.id])]),
                             credentialId: agentCred.id)
        XCTAssertEqual(p.status, .blocked)
        XCTAssertTrue(tower.state.storageGrants.isEmpty)
    }

    // MARK: Flight checks

    func testPreFlightBlocksUntilPreviousLandsAndDeliverableIsFiled() throws {
        var p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        XCTAssertEqual(p.status, .blocked)
        XCTAssertTrue(p.decisionNote?.contains("waiting on PE-101") ?? false)

        p = tower.submit(crewProposal(advisor, review, StatusChange(status: .departed)), credentialId: advisorCred.id)
        try tower.approve(p.id, by: captain.id)
        p = tower.submit(crewProposal(advisor, review, StatusChange(status: .landed),
                                      notice: DeliverableNotice(title: "Summary", sentVia: "secure email")),
                         credentialId: advisorCred.id)
        try tower.approve(p.id, by: captain.id)
        XCTAssertEqual(trust.waitingOn?.kind, .passenger, "Next flight waits on the Captain's review")

        p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        XCTAssertEqual(p.status, .blocked)
        XCTAssertTrue(p.decisionNote?.contains("not yet filed") ?? false)

        let d = tower.journey.deliverables[0]
        try tower.markDeliverable(d.id, as: .filed, filedPath: "/Avalon/Estate/summary.pdf", by: captain.id)
        XCTAssertNil(trust.waitingOn)
        p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        XCTAssertEqual(p.status, .pending)
    }

    func testFilingNeedsAPathAndAHuman() throws {
        var p = tower.submit(crewProposal(advisor, review, StatusChange(status: .landed),
                                          notice: DeliverableNotice(title: "Summary", sentVia: "portal")),
                             credentialId: advisorCred.id)
        p = try tower.approve(p.id, by: captain.id)
        let d = tower.journey.deliverables[0]
        XCTAssertEqual(d.status, .sent)
        XCTAssertThrowsError(try tower.markDeliverable(d.id, as: .filed, by: captain.id))
        XCTAssertThrowsError(try tower.markDeliverable(d.id, as: .filed, filedPath: "/x", by: passenger.id))
    }

    // MARK: Delay engine

    func testOverdueFlightIsAutoDelayedAndBlameFollowsWaitingOn() throws {
        try completeReview()
        let p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        try tower.approve(p.id, by: captain.id)
        clock.advance(days: 40)
        tower.tick()
        XCTAssertEqual(trust.status, .delayed)
        XCTAssertTrue(tower.state.proposals.contains { $0.status == .autoApproved && $0.authorId == DelayEngine.engineId })
        let row = tower.flightBoard().first { $0.id == sign.id }!
        XCTAssertEqual(row.delayedBy, trust.code)
        XCTAssertTrue(tower.flightBoard().first { $0.id == trust.id }!.noContact)
    }

    func testDelayedEtaChangeNeedsReasonAndCause() throws {
        try completeReview()
        var p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        try tower.approve(p.id, by: captain.id)
        clock.advance(days: 40)
        tower.tick()
        let later = clock.now.addingTimeInterval(7 * 86_400)
        p = tower.submit(crewProposal(attorney, trust, StatusChange(eta: later)), credentialId: attorneyCred.id)
        XCTAssertEqual(p.status, .blocked)
        p = tower.submit(crewProposal(attorney, trust, StatusChange(eta: later, reason: "Waiting on list", cause: .passenger)),
                         credentialId: attorneyCred.id)
        XCTAssertEqual(p.status, .pending)
    }

    // MARK: Engine runner

    func testRunOrderAndTypeLimits() {
        XCTAssertEqual(tower.runner.runOrder, [.security, .analytics, .contentBehavior])
        let script = "function evaluate(ctx) { return [{severity: 'block', message: 'loud content'}]; }"
        let loud = EngineDescriptor(id: "test.loud", name: "Loud", type: .contentBehavior, tier: .package,
                                    signature: Hashing.sha256(script), script: script)
        let runner = EngineRunner(defaults: [], runtime: StubRuntime(output: "[{\"severity\":\"block\",\"message\":\"loud\"}]"),
                                  trust: EngineTrust(scripts: [script]))
        XCTAssertTrue(runner.register(loud))
        var bp = review
        bp.engineIds = ["test.loud"]
        let result = runner.run(EngineContext(trigger: .onSchedule, now: clock.now, journey: tower.journey, boardingPass: bp))
        XCTAssertEqual(result.findings.first?.severity, .info, "contentBehavior may only inform")
        XCTAssertFalse(result.blocked)
    }

    func testUnsignedOrTamperedEngineIsRejected() {
        var tampered = SampleCatalog.decisionNudge
        tampered.id = "test.tampered"
        tampered.script = (tampered.script ?? "") + "\n// changed"
        XCTAssertFalse(tower.runner.register(tampered))
        var impostor = SampleCatalog.decisionNudge
        impostor.id = "avalon.security"
        XCTAssertFalse(tower.runner.register(impostor), "A package engine cannot replace a default")
    }

    func testEnginesOnlyRunOnTheirFlight() {
        let runner = EngineRunner(defaults: [], runtime: StubRuntime(output: "[{\"severity\":\"info\",\"message\":\"hi\"}]"))
        runner.register(SampleCatalog.decisionNudge)
        let onReview = runner.run(EngineContext(trigger: .onSchedule, now: clock.now, journey: tower.journey, boardingPass: review))
        let onTrust = runner.run(EngineContext(trigger: .onSchedule, now: clock.now, journey: tower.journey, boardingPass: trust))
        XCTAssertTrue(onReview.findings.isEmpty)
        XCTAssertEqual(onTrust.findings.count, 1)
    }

    #if canImport(JavaScriptCore)
    func testDecisionNudgeRunsInJavaScriptCore() throws {
        try completeReview()
        var p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        try tower.approve(p.id, by: captain.id)
        p = tower.submit(crewProposal(attorney, trust, StatusChange(waitingOn: WaitingOn(kind: .passenger, ref: captain.id, since: clock.now))),
                         credentialId: attorneyCred.id)
        try tower.approve(p.id, by: captain.id)
        clock.advance(days: 4)
        let findings = tower.tick()
        XCTAssertTrue(findings.contains { $0.engineId == "hcs.decision-nudge" && $0.recommendation != nil })
    }
    #endif

    // MARK: Ground Crew and storage

    func testStorageGrantIsReadOnlyAndExpiresAtLanding() throws {
        try completeReview()
        let repo = tower.journey.repositories[0]
        let p = try tower.requestAction(ActionRequest(type: .shareFolderLink,
                                                      params: ["credentialId": attorneyCred.id, "repositoryId": repo.id,
                                                               "folder": "/ForAttorney", "boardingPassId": trust.id]),
                                        boardingPassId: trust.id, by: captain.id, message: "share")
        XCTAssertEqual(p.status, .approved)
        let grant = try XCTUnwrap(tower.state.storageGrants.first)
        XCTAssertEqual(grant.permission, "read")
        XCTAssertEqual(grant.status, .active)

        var q = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        try tower.approve(q.id, by: captain.id)
        q = tower.submit(crewProposal(attorney, trust, StatusChange(status: .landed),
                                      notice: DeliverableNotice(title: "Trust", sentVia: "in person")),
                         credentialId: attorneyCred.id)
        try tower.approve(q.id, by: captain.id)
        XCTAssertEqual(tower.state.storageGrants.first?.status, .expired)
    }

    func testRepeatedActionIsHarmless() throws {
        let request = ActionRequest(type: .notify, params: ["message": "hello"])
        let p = try tower.requestAction(request, by: captain.id, message: "notify")
        let again = tower.groundCrew.execute(request, for: p, in: tower)
        XCTAssertEqual(again.result, .skipped)
    }

    // MARK: Manifests and the event log

    func testSnapshotHidesOtherFlightsTitlesAndContacts() throws {
        let m = try tower.snapshotManifest(for: attorneyCred.id)
        let passes = try XCTUnwrap(m.snapshot?.boardingPasses)
        XCTAssertEqual(passes.first { $0.id == review.id }?.title, review.code)
        XCTAssertEqual(passes.first { $0.id == trust.id }?.title, "Trust Rewrite")
        XCTAssertTrue(m.snapshot?.crew.allSatisfy { $0.contact == nil } ?? false)
    }

    func testManifestRoundTripThroughYAML() throws {
        let snapshot = try tower.snapshotManifest(for: advisorCred.id)
        let reply = snapshot.reply(with: crewProposal(advisor, review, StatusChange(status: .departed)), sentAt: clock.now)
        let decoded = try Manifest.fromYAML(try reply.yaml())
        let p = try tower.receive(decoded)
        XCTAssertEqual(p.status, .pending)
        XCTAssertEqual(p.authorId, advisor.id)
    }

    func testManifestWithWrongKeyIsRefused() throws {
        var reply = try tower.snapshotManifest(for: advisorCred.id)
            .reply(with: crewProposal(advisor, review, StatusChange(status: .departed)), sentAt: clock.now)
        reply.keyCode = "WRONG1"
        XCTAssertThrowsError(try tower.receive(reply))
    }

    func testEventChainDetectsTampering() throws {
        try completeReview()
        XCTAssertNil(tower.state.log.verify())
        var log = tower.state.log
        var events = log.events
        events[2].payload["title"] = "edited"
        log = try JSONDecoder().decode(EventLog.self, from: JSONEncoder().encode(TamperedLog(events: events)))
        XCTAssertEqual(log.verify(), events[2].id)
    }

    func testSaveAndLoad() throws {
        try completeReview()
        let data = try tower.save()
        let loaded = try FlightTower.load(data)
        XCTAssertEqual(loaded.journey.boardingPasses.map(\.status), tower.journey.boardingPasses.map(\.status))
        XCTAssertNil(loaded.state.log.verify())
        XCTAssertNotNil(loaded.runner.packageEngines["hcs.decision-nudge"])
    }

    func testArrivalWhenEveryFlightLandsAndEveryDocumentIsFiled() throws {
        try completeReview()
        for bp in tower.journey.boardingPasses.dropFirst() {
            _ = tower.submit(Proposal(boardingPassId: bp.id, authorId: captain.id, authorType: .member,
                                      reportedAt: clock.now, message: "close", statusChange: StatusChange(status: .landed)))
        }
        XCTAssertEqual(tower.journey.status, .active, "Landed, but what was promised isn't settled")
        for left in tower.journey.leftToArrive { try tower.settle(left.item, on: left.leg.id, as: .done, by: captain.id) }
        XCTAssertEqual(tower.journey.status, .arrived)
        XCTAssertEqual(tower.journey.destination.status, .achieved)
    }
}

extension AvalonCoreTests {
    func testLoungeIsForMembersOnly() throws {
        try tower.postToLounge("Should we ask about the beneficiaries?", by: coCaptain.id)
        try tower.postToLounge("I'm following along", by: passenger.id)
        XCTAssertEqual(tower.loungeMessages.count, 2)
        XCTAssertThrowsError(try tower.postToLounge("Hello from the firm", by: attorney.id))
        let snapshot = try tower.snapshotManifest(for: attorneyCred.id)
        XCTAssertFalse(try snapshot.yaml().contains("beneficiaries"), "The Lounge never leaves the tower")
    }

    func testArrivalAddsAnAtlasEntry() throws {
        XCTAssertTrue(tower.atlasEntries.isEmpty)
        try completeReview()
        for bp in tower.journey.boardingPasses.dropFirst() {
            _ = tower.submit(Proposal(boardingPassId: bp.id, authorId: captain.id, authorType: .member,
                                      reportedAt: clock.now, message: "close", statusChange: StatusChange(status: .landed)))
        }
        XCTAssertEqual(tower.journey.status, .active, "Landed, but what was promised isn't settled")
        for left in tower.journey.leftToArrive { try tower.settle(left.item, on: left.leg.id, as: .done, by: captain.id) }
        XCTAssertEqual(tower.atlasEntries.count, 1)
        XCTAssertEqual(tower.atlasEntries.first?.destinationTitle, "Trust updated and portfolio aligned")
    }

    // MARK: Jet-Stream packages

    func testJetStreamLoungePackageRoundTripsAsYAML() throws {
        let pkg = try JetStreamPackage.lounge(text: "  Chapter 3 notes are in: see line 12  ", from: "Kole",
                                              thread: "J-BOOK", threadTitle: "Book edit", at: clock.now)
        let yaml = try pkg.yaml()
        XCTAssertTrue(yaml.contains("kind: lounge"))
        let back = try JetStreamPackage.fromYAML(yaml)
        XCTAssertEqual(back, pkg)
        XCTAssertEqual(back.text, "Chapter 3 notes are in: see line 12")
    }

    func testJetStreamRefusesEmptyAndOversizedMessages() {
        XCTAssertThrowsError(try JetStreamPackage.lounge(text: "   ", from: "Kole", thread: "J", threadTitle: nil, at: clock.now))
        let huge = String(repeating: "a", count: JetStreamPackage.maxBytes + 1)
        let pkg = JetStreamPackage(kind: .lounge, thread: "J", fromName: "Kole", text: huge, sentAt: clock.now)
        XCTAssertThrowsError(try pkg.yaml())
    }

    // MARK: Business cards

    func testBusinessCardSanitizingDropsUnsafePhotoAndBlanks() {
        let card = BusinessContact(name: "  Joe  ", organization: " ", phone: "+1 555 0199",
                                   website: "joes.example.com", photoURL: "http://insecure.example.com/joe.png").sanitized()
        XCTAssertEqual(card.name, "Joe")
        XCTAssertNil(card.organization)
        XCTAssertNil(card.photoURL)
        XCTAssertEqual(card.website, "https://joes.example.com")
        XCTAssertFalse(card.isEmpty)
        XCTAssertTrue(BusinessContact(organization: "  ").isEmpty)
        XCTAssertEqual(BusinessContact(photoURL: "https://example.com/a.png").sanitized().photoURL, "https://example.com/a.png")
    }

    func testAirlineBusinessCardTravelsInSnapshot() throws {
        XCTAssertNotNil(tower.journey.airline("AL-LAW")?.contact)
        let manifest = try tower.snapshotManifest(for: attorneyCred.id)
        let yaml = try manifest.yaml()
        XCTAssertTrue(yaml.contains("sam@law.example.com"))
        let back = try Manifest.fromYAML(yaml)
        XCTAssertEqual(back.snapshot?.airlines.first { $0.id == "AL-LAW" }?.contact?.phone, "+1 555 0102")
    }

    func testOlderFilesWithoutBusinessCardsStillLoad() throws {
        let json = #"{"id":"AL-OLD","name":"Old Firm","type":"law"}"#
        let airline = try JSONDecoder().decode(Airline.self, from: Data(json.utf8))
        XCTAssertNil(airline.contact)
    }
}

struct TamperedLog: Encodable { var events: [Event] }

final class StubRuntime: ScriptRuntime {
    let output: String
    init(output: String) { self.output = output }
    func run(script: String, contextJSON: String) throws -> String { output }
}
