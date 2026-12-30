import CryptoKit
import XCTest
@testable import Model
@testable import YAML
@testable import Engine

// Build 35: decisions that need a verified human are refused without a signature for that exact item.
extension AvalonCoreTests {

    func proof(for request: HumanRequest, key: P256.Signing.PrivateKey) throws -> HumanProof {
        try HumanProof.make(for: request, at: clock.now) { try key.signature(for: $0).derRepresentation }
    }

    /// Turns the gate on, as in the app, and returns the person's key.
    func requirePerson() -> P256.Signing.PrivateKey {
        let key = P256.Signing.PrivateKey()
        tower.human = HumanGate(.key(key.publicKey.x963Representation))
        return key
    }

    var newcomer: CrewMember { CrewMember(id: "CW-NEW", displayName: "New agent", role: .crew, kind: .agent, airlineId: "AL-LAW") }

    func testANewTowerIsLockedUntilTheAppSetsAKey() throws {
        let c = clock!
        let pkg = SampleCatalog.protectedEstate
        let fresh = FlightTower.create(from: pkg.journeyTemplates[0], in: pkg, captain: captain, start: c.now, clock: { c.now })
        XCTAssertThrowsError(try fresh.addCrew(advisor, to: fresh.journey.boardingPasses[0].id, by: captain.id))
        XCTAssertTrue(fresh.state.credentials.isEmpty)
    }

    func testLettingSomeoneInNeedsAPerson() throws {
        let key = requirePerson()
        XCTAssertThrowsError(try tower.addCrew(newcomer, to: trust.id, by: captain.id), "The Captain's role alone isn't enough")
        XCTAssertNil(tower.journey.crewMember("CW-NEW"))

        let request = HumanRequest.addCrew(newcomer, to: trust.id, journey: tower.journey, by: captain.id)
        XCTAssertTrue(request.item.contains("AI agent"), request.item)
        let yes = try proof(for: request, key: key)
        try tower.addCrew(newcomer, to: trust.id, by: captain.id, proof: yes)
        XCTAssertNotNil(tower.journey.crewMember("CW-NEW"))
        let logged = tower.events.last { $0.type == .humanVerified }
        XCTAssertEqual(logged?.payload["proofId"], yes.id)
        XCTAssertNil(tower.state.log.verify())

        XCTAssertThrowsError(try tower.addCrew(newcomer, to: trust.id, by: captain.id, proof: yes), "Each yes counts once")
    }

    func testAYesForOneItemCantBeUsedForAnother() throws {
        let key = requirePerson()
        let yes = try proof(for: .addCrew(newcomer, to: trust.id, journey: tower.journey, by: captain.id), key: key)
        var other = newcomer
        other.displayName = "Someone else"
        XCTAssertThrowsError(try tower.addCrew(other, to: trust.id, by: captain.id, proof: yes))
        XCTAssertThrowsError(try tower.addCrew(newcomer, to: sign.id, by: captain.id, proof: yes))
        XCTAssertThrowsError(try tower.addCrew(newcomer, to: trust.id, by: captain.id, permissions: [.read], proof: yes))
        XCTAssertNoThrow(try tower.addCrew(newcomer, to: trust.id, by: captain.id, proof: yes))
    }

    func testAnotherKeyOrAnOldYesIsRefused() throws {
        let key = requirePerson()
        let request = HumanRequest.addCrew(newcomer, to: trust.id, journey: tower.journey, by: captain.id)
        XCTAssertThrowsError(try tower.addCrew(newcomer, to: trust.id, by: captain.id,
                                               proof: proof(for: request, key: P256.Signing.PrivateKey())), "An agent's own key")
        let yes = try proof(for: request, key: key)
        clock.now = clock.now.addingTimeInterval(HumanGate.validSeconds + 1)
        XCTAssertThrowsError(try tower.addCrew(newcomer, to: trust.id, by: captain.id, proof: yes))
    }

    func testInstallingAnEngineNeedsAPerson() throws {
        let key = requirePerson()
        var engine = SampleCatalog.acceleratorPassport
        engine.version = "9.0"
        XCTAssertThrowsError(try tower.installEngine(engine, by: captain.id))
        XCTAssertNil(tower.runner.packageEngines[engine.id])
        try tower.installEngine(engine, by: captain.id,
                                proof: proof(for: .installEngine(engine, journey: tower.journey, by: captain.id), key: key))
        XCTAssertEqual(tower.runner.packageEngines[engine.id]?.version, "9.0")
    }

    func testSharingAFolderNeedsAPersonWhicheverWayItIsAsked() throws {
        try completeReview()
        let key = requirePerson()
        let repo = tower.journey.repositories[0]
        let share = ActionRequest(type: .shareFolderLink, params: ["credentialId": attorneyCred.id, "repositoryId": repo.id,
                                                                   "folder": "/ForAttorney", "boardingPassId": trust.id])
        XCTAssertThrowsError(try tower.requestAction(share, boardingPassId: trust.id, by: captain.id, message: "share"))

        // Code that writes the Captain's own proposal, skipping requestAction, only gets as far as the Inbox.
        let p = tower.submit(Proposal(boardingPassId: trust.id, authorId: captain.id, authorType: .member, reportedAt: clock.now,
                                      message: "share", actionRequests: [share]))
        XCTAssertEqual(p.status, .pending)
        XCTAssertTrue(tower.state.storageGrants.isEmpty)
        XCTAssertThrowsError(try tower.approve(p.id, by: captain.id))
        XCTAssertEqual(tower.pendingProposals.map(\.id), [p.id], "A refused approval leaves it waiting")

        let request = tower.accessRequest(p.actionRequests, boardingPassId: p.boardingPassId, by: captain.id)
        XCTAssertEqual(request.item, "Let Attorney read the folder /ForAttorney")
        try tower.approve(p.id, by: captain.id, proof: proof(for: request, key: key))
        XCTAssertEqual(tower.state.storageGrants.first?.status, .active)
    }

    func testAutoApproveRulesNeedAPersonAndClosingAccessDoesNot() throws {
        let key = requirePerson()
        let rules: [AutoApproveRule] = [.delayRule, .etaWithinGraceWindow]
        XCTAssertThrowsError(try tower.setAutoApprove(rules, by: captain.id))
        XCTAssertEqual(tower.state.autoApproveRules, [.delayRule])
        try tower.setAutoApprove(rules, by: captain.id, proof: proof(for: tower.autoApproveRequest(rules, by: captain.id), key: key))
        XCTAssertEqual(tower.state.autoApproveRules, rules)
        XCTAssertNoThrow(try tower.revokeCredential(agentCred.id, by: captain.id))
    }

    func testALoungeInvitationIsOnlyForThatPersonRoleAndLounge() throws {
        let key = requirePerson()
        func request(_ id: String = "A", role: TowerRole = .passenger, room: String = "L1") -> HumanRequest {
            .inviteToLounge(id, person: "Ana (@ana)", role: role, roomId: room, room: "Sunday hike", by: "K")
        }
        XCTAssertEqual(request().item, "Invite Ana (@ana) to the Lounge Sunday hike as Passenger")
        let yes = try proof(for: request(), key: key)
        for other in [request("E"), request(role: .coCaptain), request(room: "L2"),
                      .joinLounge("L1", room: "Sunday hike", as: .passenger, invitation: "1", inviterId: "A", inviter: "Ana (@ana)", by: "K")] {
            XCTAssertThrowsError(try tower.human.check(yes, for: other, now: clock.now))
        }
        XCTAssertNoThrow(try tower.human.check(yes, for: request(), now: clock.now))

        // Build 42, finding 6: joining covers the exact invitation and role.
        func join(_ role: TowerRole = .passenger, _ invitation: String = "1") -> HumanRequest {
            .joinLounge("L1", room: "Sunday hike", as: role, invitation: invitation, inviterId: "K", inviter: "Kole (@koldwyn)", by: "A")
        }
        let joining = try proof(for: join(), key: key)
        for other in [join(.coCaptain), join(.passenger, "2")] {
            XCTAssertThrowsError(try tower.human.check(joining, for: other, now: clock.now))
        }
        XCTAssertNoThrow(try tower.human.check(joining, for: join(), now: clock.now))
    }

    func testEverydayStepsDontAskForAPerson() throws {
        _ = requirePerson()
        XCTAssertNoThrow(try completeReview())
    }
}
