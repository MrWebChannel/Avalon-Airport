import XCTest
@testable import Model
@testable import Engine

// Build 32: the Trust Engine.
final class TrustTests: XCTestCase {
    func testTiersNeedEnoughFlights() {
        XCTAssertEqual(TrustTier.tier(score: 0.95, flights: 2), .new, "under 3 flights is New, whatever the score")
        XCTAssertEqual(TrustTier.tier(score: 0.30, flights: 10), .training)
        XCTAssertEqual(TrustTier.tier(score: 0.50, flights: 10), .fine)
        XCTAssertEqual(TrustTier.tier(score: 0.70, flights: 10), .good)
        XCTAssertEqual(TrustTier.tier(score: 0.90, flights: 10), .great)
        XCTAssertEqual(TrustTier.new.colorName, "blue")
        XCTAssertEqual(TrustTier.great.colorName, "gold")
    }

    func testAbandonmentGraceRules() {
        let cal = Calendar(identifier: .gregorian)
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: first)! }
        // Six cancellations in one month during the first 90 days: the first five are free.
        let early = (0..<6).map { day(1 + $0) }
        XCTAssertEqual(TrustEngine.countedAbandonments(early, firstFlight: first, now: day(40), calendar: cal), 1)
        // After 90 days every one counts.
        XCTAssertEqual(TrustEngine.countedAbandonments([day(100), day(101)], firstFlight: first, now: day(120), calendar: cal), 2)
        // Older than 12 months: not counted.
        XCTAssertEqual(TrustEngine.countedAbandonments([day(100)], firstFlight: first, now: day(100 + 400), calendar: cal), 0)
    }

    func testDemoProvidersGetProfilesPerHub() {
        let towers = DemoJourneys.make(captainName: "Kole")
        let profiles = TrustEngine.profiles(sources: towers.map(\.trustSource))
        XCTAssertFalse(profiles.isEmpty)
        XCTAssertEqual(Set(profiles.map(\.id)).count, profiles.count, "one profile per provider per hub")
        XCTAssertTrue(profiles.allSatisfy { $0.flights < TrustTier.minimumFlights ? $0.overall == .new : true })
    }
}
