import XCTest
@testable import Model
@testable import Engine

// Build 31: the authority track. Initiated → Requested → Granted | Rejected | Expired.
final class AuthorityTests: XCTestCase {
    private func tower(now: Date) throws -> FlightTower {
        let pkg = SampleCatalog.protectedEstate
        let template = try XCTUnwrap(pkg.journeyTemplates.first)
        let t = FlightTower.create(from: template, in: pkg,
                                   captain: TowerMember(id: "M-CAP", displayName: "Kole", role: .captain), start: now)
        t.clock = { now }
        return t
    }

    func testLifecycleAndOnlyHumansAnswer() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let t = try tower(now: now)
        let bp = try XCTUnwrap(t.journey.boardingPasses.first).id
        let r = try t.initiateAuthority(on: bp, title: "Pay the filing fee", unlocks: (.authorize, .execute),
                                        requestedBy: "Harbor pilot agent", byAgent: true)
        XCTAssertEqual(t.journey.boardingPass(bp)?.authority?.first?.state, .initiated)
        XCTAssertThrowsError(try t.grantAuthority(r.id, by: "M-CAP"), "can't grant before it's sent")
        try t.sendAuthority(r.id, expiresInDays: 2)
        XCTAssertEqual(t.journey.boardingPass(bp)?.authority?.first?.state, .requested)
        XCTAssertTrue(t.journey.waitingActions().contains { $0.authorityId == r.id && $0.ring == .inner })
        XCTAssertThrowsError(try t.grantAuthority(r.id, by: "nobody"), "only a Captain or Co-Captain answers")
        try t.rejectAuthority(r.id, reason: .unclearPurpose, note: "Which fee?", by: "M-CAP")
        let done = try XCTUnwrap(t.journey.boardingPass(bp)?.authority?.first)
        XCTAssertEqual(done.state, .rejected)
        XCTAssertEqual(done.reason, .unclearPurpose)
        XCTAssertEqual(done.answeredBy, "Kole")
        XCTAssertTrue(t.state.log.events.contains { $0.type == .authorityRejected })
    }

    func testUnansweredRequestsExpireAtTheirDeadline() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let t = try tower(now: now)
        let bp = try XCTUnwrap(t.journey.boardingPasses.first).id
        let r = try t.initiateAuthority(on: bp, title: "Approve the plan", requestedBy: "Kole")
        try t.sendAuthority(r.id, expiresInDays: 1)
        XCTAssertEqual(t.expireAuthority(now: now.addingTimeInterval(3_600)), 0)
        XCTAssertEqual(t.expireAuthority(now: now.addingTimeInterval(2 * 86_400)), 1)
        XCTAssertEqual(t.journey.boardingPass(bp)?.authority?.first?.state, .expired)
        XCTAssertThrowsError(try t.grantAuthority(r.id, by: "M-CAP"), "an expired request can't be granted")
    }

    func testBuiltFlightAuthorizeTileRaisesARequestOnce() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let t = try tower(now: now)
        let bp = try XCTUnwrap(t.journey.boardingPasses.first)
        var request = PassportRequest(kind: .form, engineId: "e", ruleId: "FL-B-1.w1.a1", title: "Kickoff: Captain authorizes",
                                      prompt: "Approve the next step", stampId: "s", stampTitle: "s",
                                      ref: PassportRef(journeyId: t.journey.id, journeyTitle: t.journey.title, boardingPassId: bp.id))
        request.authorizer = "Captain"
        XCTAssertNotNil(t.raiseAuthority(from: request))
        XCTAssertNil(t.raiseAuthority(from: request), "raised once per rule")
        XCTAssertEqual(t.journey.boardingPass(bp.id)?.authority?.first?.state, .requested)
    }

    func testDemoHasRequestedAndGrantedAuthority() {
        let journeys = DemoJourneys.make(captainName: "Kole").map(\.journey)
        let states = journeys.flatMap { $0.authorityRequests.map(\.request.state) }
        XCTAssertTrue(states.contains(.requested))
        XCTAssertTrue(states.contains(.granted))
        let ids = journeys.flatMap { $0.waitingActions() }.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }
}
