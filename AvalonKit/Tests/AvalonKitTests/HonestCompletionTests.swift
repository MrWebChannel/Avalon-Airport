import XCTest
@testable import Model
@testable import Engine
@testable import Passport

// Build 44: a journey arrives when what it promised is there, and a Stamp says what stands behind it.
final class HonestCompletionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let captain = TowerMember(id: "M-CAP", displayName: "Kole", role: .captain)

    private func tower() -> FlightTower {
        let pkg = SampleCatalog.protectedEstate
        let t = FlightTower.create(from: pkg.journeyTemplates[0], in: pkg, captain: captain,
                                   others: [TowerMember(id: "M-PAX", displayName: "Pat", role: .passenger)], start: now)
        t.clock = { [now] in now }
        return t
    }

    private func land(_ t: FlightTower, _ bp: BoardingPass, as status: FlightStatus = .landed) {
        t.submit(Proposal(boardingPassId: bp.id, authorId: captain.id, authorType: .member, reportedAt: now, message: "x",
                          statusChange: StatusChange(status: status)))
    }

    // MARK: Finding 14

    func testAJourneyWaitsForWhatItPromised() throws {
        let t = tower()
        for bp in t.journey.boardingPasses { land(t, bp) }
        XCTAssertTrue(t.journey.allLegsLanded)
        XCTAssertEqual(t.journey.status, .active)
        XCTAssertEqual(t.journey.leftToArrive.count, 4, "One promised item per leg")
        let left = t.journey.leftToArrive
        XCTAssertThrowsError(try t.settle(left[0].item, on: left[0].leg.id, as: .waived, by: captain.id), "A waiver needs a reason")
        XCTAssertThrowsError(try t.settle(left[0].item, on: left[0].leg.id, as: .done, by: "M-PAX"), "Only a Captain or Co-Captain")
        XCTAssertThrowsError(try t.settle("Something else", on: left[0].leg.id, as: .done, by: captain.id))
        try t.settle(left[0].item, on: left[0].leg.id, as: .waived, reason: "The client did this last year", by: captain.id)
        for item in left.dropFirst() {
            XCTAssertEqual(t.journey.status, .active)
            try t.settle(item.item, on: item.leg.id, as: .done, by: captain.id)
        }
        XCTAssertEqual(t.journey.status, .arrived)
        XCTAssertEqual(t.journey.boardingPasses[0].settled?.first?.reason, "The client did this last year")
        XCTAssertTrue(t.events.contains { $0.type == .deliverableSettled })
        XCTAssertNil(t.state.log.verify())
    }

    func testAnOpenApprovalKeepsTheJourneyOpen() throws {
        let t = tower()
        let leg = t.journey.boardingPasses[0]
        let request = try t.initiateAuthority(on: leg.id, title: "Pay the fee", requestedBy: "Advisor")
        try t.sendAuthority(request.id)
        for bp in t.journey.boardingPasses { land(t, bp) }
        for left in t.journey.leftToArrive where !left.item.hasPrefix("Answer") { try t.settle(left.item, on: left.leg.id, as: .done, by: captain.id) }
        XCTAssertEqual(t.journey.leftToArrive.map(\.item), ["Answer: Pay the fee"])
        XCTAssertEqual(t.journey.status, .active)
        try t.grantAuthority(request.id, by: captain.id)
        XCTAssertEqual(t.journey.status, .arrived)
    }

    func testACancelledLegOwesNothing() throws {
        let t = tower()
        for bp in t.journey.boardingPasses.dropLast() { land(t, bp) }
        land(t, t.journey.boardingPasses.last!, as: .cancelled)
        XCTAssertEqual(t.journey.leftToArrive.count, 3)
    }

    // MARK: Finding 15

    private var draft: FlightDraft {
        FlightDraft(title: "Kickoff", author: "Ana", waypoints: [
            DraftWaypoint(title: "Start", actions: [DraftAction(kind: .verify, prompt: "Read the plan"), DraftAction(kind: .authorize, prompt: "Begin")]),
            DraftWaypoint(title: "Venue", actions: [DraftAction(kind: .arrive), DraftAction(kind: .quiz)])
        ], createdAt: now, updatedAt: now)
    }

    func testApprovalsQuizzesAndArrivalsCantBeSelfReported() {
        var quiz = draft
        quiz.waypoints[1].actions[1].quiz = QuizSpec()
        quiz.waypoints[1].actions[0].arrival = ArrivalSpec(address: "1 Main St")
        let flight = FlightPublisher.ids(for: quiz).flight
        let rules = FlightPublisher.formRules(for: quiz, flightId: flight)
        let engine = EngineDescriptor(id: "E", name: "E", type: .contentBehavior, tier: .package, signature: Hashing.sha256(""),
                                      passport: PassportRules(forms: rules), flights: [flight])
        let leg = BoardingPass(id: "BP-1", code: "K-101", title: "Kickoff", kind: .flight, flightId: flight, status: .departed,
                               dependsOn: [], crewIds: [], waypoints: [], deliverableIds: [], engineIds: ["E"])
        XCTAssertEqual(EngineRunner.knownActions(for: leg, engines: [engine]).map(\.title), ["Read the plan"])
    }

    func testAStampSaysWhatStandsBehindIt() throws {
        var passport = Passport()
        let ref = PassportRef(journeyId: "J", journeyTitle: "J", boardingPassId: "BP-1")
        func ask(_ id: String, arrival: ArrivalSpec? = nil, quiz: Bool = false) throws -> String {
            var r = PassportRequest(kind: .form, engineId: "E", ruleId: id, title: id, stampId: id, stampTitle: id, ref: ref, arrival: arrival)
            r.isQuiz = quiz ? true : nil
            return try XCTUnwrap(passport.receive(r, at: now).form).id
        }
        XCTAssertEqual(try passport.verify(formId: ask("plain"), at: now).basis, .confirmed)

        let missed = try passport.verify(formId: ask("missed", arrival: ArrivalSpec(address: "x")), at: now)
        XCTAssertEqual(missed.basis, .selfReported)
        XCTAssertFalse(passport.hasStamp("missed"), "A self-reported arrival earns no badge")
        let there = try ask("there", arrival: ArrivalSpec(address: "x"))
        passport.markArrived(formId: there, at: now)
        XCTAssertEqual(try passport.verify(formId: there, at: now).basis, .arrived)
        XCTAssertTrue(passport.hasStamp("there"))

        let quiz = try ask("quiz", quiz: true)
        XCTAssertThrowsError(try passport.verify(formId: quiz, at: now), "Not before it is passed")
        passport.recordQuiz(formId: quiz, questions: nil, usedIds: [], attempts: 1, locked: false, passed: true)
        XCTAssertEqual(try passport.verify(formId: quiz, at: now).basis, .quizPassed)

        let approved = try XCTUnwrap(passport.recordApproval(stampId: "ok", title: "Begin", engineId: "E", ref: ref, by: "Kole", at: now))
        XCTAssertEqual(approved.basis, .authorized)
        XCTAssertNil(passport.recordApproval(stampId: "ok", title: "Begin", engineId: "E", ref: ref, by: "Kole", at: now), "Once")
        XCTAssertEqual(try passport.verifyAction(stampId: nil, title: "Call", engineId: nil, ref: ref, happenedAt: now, now: now).basis, .selfReported)

        XCTAssertNil(passport.verifyStamps())
        let edited = String(decoding: try passport.save(), as: UTF8.self).replacingOccurrences(of: "selfReported", with: "authorized")
        XCTAssertNotNil(try Passport.load(Data(edited.utf8)).verifyStamps(), "Changing what stands behind a stamp shows")
    }

    // MARK: Finding 22

    func testNeutralThingsDontLowerTrust() throws {
        func overall(_ change: (FlightTower) throws -> Void) rethrows -> TrustProfile? {
            let sources = try (0..<4).map { n -> TrustEngine.Source in
                let t = tower()
                if n < 3 { land(t, t.journey.boardingPasses[0]) } else { try change(t) }
                return t.trustSource
            }
            // Each journey needs its own id; Ids.make gives one.
            return TrustEngine.profiles(sources: sources, now: now).first { $0.subjectId == SampleCatalog.wealthFirm.id }
        }
        let untouched = overall { _ in }
        let cancelledByCaptain = overall { self.land($0, $0.journey.boardingPasses[0], as: .cancelled) }
        let noBudget = try overall { t in
            let r = try t.initiateAuthority(on: t.journey.boardingPasses[0].id, title: "x", requestedBy: SampleCatalog.wealthFirm.displayName)
            try t.sendAuthority(r.id)
            try t.rejectAuthority(r.id, reason: .resourceConflict, by: self.captain.id)
        }
        XCTAssertEqual(untouched?.flights, 3)
        for other in [cancelledByCaptain, noBudget] {
            XCTAssertEqual(other?.reliability, untouched?.reliability)
            XCTAssertEqual(other?.credibility, untouched?.credibility)
            XCTAssertEqual(other?.overall, untouched?.overall)
        }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(untouched?.reliability), .good, "Three on time out of three")
    }

    // MARK: Finding 36

    func testDemoHistoryIsInThePast() {
        for journey in DemoJourneys.make(captainName: "Kole", now: now).map(\.journey) {
            for item in journey.authorityRequests { if let at = item.request.answeredAt { XCTAssertLessThanOrEqual(at, now) } }
        }
    }
}
