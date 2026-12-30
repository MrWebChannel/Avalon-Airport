import XCTest
@testable import Model
@testable import YAML
@testable import Engine

/// A storage app that can't close a share, like the Files app on iPhone.
private final class HandsOffStorage: StorageService {
    func shareFolder(repository: Repository, folder: String, with recipientName: String) throws -> String? { nil }
    func revokeFolder(repository: Repository, folder: String, link: String?) throws -> Bool { false }
    func fileExists(repository: Repository, path: String) -> Bool { false }
}

// Build 41: what a provider receives, and what they may still change. Each test fails on build 40.
final class ProviderAccessTests: XCTestCase {
    private let captain = TowerMember(id: "M-CAP", displayName: "Kole", role: .captain)
    private let advisor = CrewMember(id: "CW-ADV", displayName: "Advisor", role: .pilot, airlineId: "AL-WM")
    private let attorney = CrewMember(id: "CW-ATT", displayName: "Attorney", role: .pilot, airlineId: "AL-LAW")
    private var clock = TestClock()
    private var tower: FlightTower!
    private var advisorCred: Credential!
    private var attorneyCred: Credential!

    private var review: BoardingPass { tower.journey.boardingPasses[0] }
    private var trust: BoardingPass { tower.journey.boardingPasses[1] }

    override func setUpWithError() throws {
        clock = TestClock()
        let c = clock
        let pkg = SampleCatalog.protectedEstate
        tower = FlightTower.create(from: pkg.journeyTemplates[0], in: pkg, captain: captain, start: c.now,
                                   services: GroundServices(storage: HandsOffStorage(), calendar: InMemoryCalendar(), notifier: InMemoryNotifier()),
                                   clock: { c.now })
        tower.human = HumanGate(.notRequired)
        advisorCred = try tower.addCrew(advisor, to: review.id, by: captain.id)
        attorneyCred = try tower.addCrew(attorney, to: trust.id, by: captain.id)
        try tower.linkConnector(Connector(id: "C-1", type: .storage, provider: "Files", auth: "iOS Files",
                                          rootPath: "/Avalon", capabilities: ["read"]), by: captain.id)
        try tower.addRepository(connectorId: "C-1", path: "/Avalon/Estate", by: captain.id)
    }

    private func update(_ change: StatusChange) -> Proposal {
        Proposal(boardingPassId: review.id, authorId: advisor.id, authorType: .crew, reportedAt: clock.now, message: "update", statusChange: change)
    }

    // MARK: Findings 1 and A

    func testFileNeverCarriesAnotherFirmsLegOrPrivateNotes() throws {
        let asked = try tower.initiateAuthority(on: review.id, title: "PRIVATE-ASK", prompt: "PRIVATE-PROMPT", requestedBy: "Advisor")
        try tower.sendAuthority(asked.id)
        try tower.grantAuthority(asked.id, by: captain.id, note: "PRIVATE-NOTE")
        let yaml = try tower.snapshotManifest(for: attorneyCred.id).yaml()
        let secrets = ["PRIVATE-", try XCTUnwrap(review.flightId), try XCTUnwrap(review.airlineId), review.title]
            + (review.expectedDeliverables ?? []) + review.waypoints.map(\.title)
        for secret in secrets { XCTAssertFalse(yaml.contains(secret), "The attorney's file contains \(secret)") }
        // The advisor's own file leaves out the Captain's notes too.
        XCTAssertFalse(try tower.snapshotManifest(for: advisorCred.id).yaml().contains("PRIVATE-"))
        let other = try XCTUnwrap(try tower.snapshotManifest(for: attorneyCred.id).snapshot?.boardingPasses.first { $0.id == review.id })
        XCTAssertEqual(other, BoardingPass(id: review.id, code: review.code, title: review.code, kind: .flight, status: review.status,
                                           eta: review.eta, dependsOn: [], crewIds: [], waypoints: [], deliverableIds: [], engineIds: []))
    }

    func testFileLeavesOutWhereTheCaptainFiledADocument() throws {
        let p = tower.submit(Proposal(boardingPassId: review.id, authorId: advisor.id, authorType: .crew, reportedAt: clock.now, message: "sent",
                                      deliverableNotice: DeliverableNotice(title: "Summary", sentVia: "secure email")), credentialId: advisorCred.id)
        try tower.approve(p.id, by: captain.id)
        try tower.markDeliverable(tower.journey.deliverables[0].id, as: .filed, filedPath: "/Avalon/Estate/summary.pdf", by: captain.id)
        let yaml = try tower.snapshotManifest(for: advisorCred.id).yaml()
        XCTAssertTrue(yaml.contains("Summary"))
        XCTAssertFalse(yaml.contains("/Avalon/Estate"))
    }

    func testMakingAFileNeedsPermissionToRead() throws {
        let agent = CrewMember(id: "CW-AGT", displayName: "Agent", role: .crew, kind: .agent, airlineId: "AL-LAW")
        let cred = try tower.addCrew(agent, to: trust.id, by: captain.id, permissions: [.propose])
        XCTAssertThrowsError(try tower.snapshotManifest(for: cred.id))
    }

    // MARK: Finding 12

    func testAReplyKeyWorksForOneFileAndALimitedTime() throws {
        let first = try tower.snapshotManifest(for: advisorCred.id), second = try tower.snapshotManifest(for: advisorCred.id)
        XCTAssertNotEqual(first.keyCode, second.keyCode)
        let reply = first.reply(with: update(StatusChange(status: .departed)), sentAt: clock.now)
        XCTAssertEqual(try tower.receive(reply).status, .pending)
        XCTAssertThrowsError(try tower.receive(reply), "The same reply twice")
        // Another provider can't use it.
        var stolen = first.reply(with: update(StatusChange(status: .departed)), sentAt: clock.now)
        stolen.credentialId = attorneyCred.id
        XCTAssertThrowsError(try tower.receive(stolen))
        clock.advance(days: ReplyKey.validDays + 1)
        XCTAssertThrowsError(try tower.receive(second.reply(with: update(StatusChange(status: .departed)), sentAt: clock.now)))
    }

    func testKeysAreNotKeptOnlyTheirFingerprint() throws {
        let key = try XCTUnwrap(try tower.snapshotManifest(for: advisorCred.id).keyCode)
        XCTAssertFalse(String(decoding: try tower.save(), as: UTF8.self).contains(key))
        XCTAssertEqual(try FlightTower.load(try tower.save()).state.replyKeys?.count, 1)
    }

    // MARK: Finding 11

    func testAShareStaysListedUntilTheCaptainRemovesIt() throws {
        try tower.requestAction(ActionRequest(type: .shareFolderLink, params: ["credentialId": advisorCred.id, "folder": "/ForAdvisor"]),
                                boardingPassId: review.id, by: captain.id, message: "share")
        XCTAssertTrue(tower.sharesToRemove.isEmpty, "Nothing to remove while it is shared on purpose")
        try tower.revokeCredential(advisorCred.id, by: captain.id)
        let open = try XCTUnwrap(tower.sharesToRemove.first)
        XCTAssertEqual(open.status, .revoked)
        try tower.confirmShareRemoved(open.id, by: captain.id)
        XCTAssertTrue(tower.sharesToRemove.isEmpty)
        XCTAssertThrowsError(try tower.confirmShareRemoved(open.id, by: captain.id))
    }

    // MARK: Findings 20 and 21

    func testABlockedUpdateDoesNotCountAsContact() throws {
        try tower.revokeCredential(advisorCred.id, by: captain.id)
        XCTAssertEqual(tower.submit(update(StatusChange(status: .departed)), credentialId: advisorCred.id).status, .blocked)
        XCTAssertNil(review.lastContactAt)
    }

    func testTakingAccessAwayStopsWhatWasWaiting() throws {
        let p = tower.submit(update(StatusChange(status: .departed)), credentialId: advisorCred.id)
        XCTAssertEqual(p.status, .pending)
        try tower.revokeCredential(advisorCred.id, by: captain.id)
        XCTAssertThrowsError(try tower.approve(p.id, by: captain.id))
        XCTAssertEqual(tower.state.proposals.first { $0.id == p.id }?.status, .blocked)
        XCTAssertEqual(review.status, .scheduled)
    }

    func testApprovingChecksTheFlightRulesAgain() throws {
        // A new ETA arrives, then the leg becomes delayed: now a reason is needed.
        let p = tower.submit(update(StatusChange(eta: clock.now.addingTimeInterval(90 * 86_400))), credentialId: advisorCred.id)
        XCTAssertEqual(p.status, .pending)
        clock.advance(days: 60)
        tower.tick()
        XCTAssertEqual(review.status, .delayed)
        XCTAssertThrowsError(try tower.approve(p.id, by: captain.id))
        XCTAssertTrue(tower.pendingProposals.contains { $0.id == p.id }, "It stays in the Inbox to reject")
    }

    // MARK: Finding 13

    func testARequestCannotBeAnsweredAfterItsDeadline() throws {
        for answer in [true, false] {
            let r = try tower.initiateAuthority(on: review.id, title: "Approve \(answer)", requestedBy: "Advisor")
            try tower.sendAuthority(r.id, expiresInDays: 1)
            clock.advance(days: 2)
            if answer { XCTAssertThrowsError(try tower.grantAuthority(r.id, by: captain.id)) }
            else { XCTAssertThrowsError(try tower.rejectAuthority(r.id, reason: .noInterest, by: captain.id)) }
            XCTAssertEqual(review.authority?.first { $0.id == r.id }?.state, .expired)
        }
    }

    func testTheLabelSaysWhoMayAnswer() {
        XCTAssertEqual(AuthorityRequest.label(for: "Captain"), "Captain or Co-Captain")
        XCTAssertEqual(AuthorityRequest.label(for: "Co-Captain"), "Captain or Co-Captain")
    }
}
