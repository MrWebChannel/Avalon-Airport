import XCTest
import Model
import Engine

final class WatchSnapshotTests: XCTestCase {
    func testSnapshotFromDemoJourneys() throws {
        let towers = DemoJourneys.make(captainName: "Kole")
        let snapshot = WatchSnapshot.make(captainName: "Kole", journeys: towers.map(\.journey), forms: [])
        XCTAssertEqual(snapshot.journeys.count, towers.count)
        XCTAssertFalse(snapshot.allWaiting.isEmpty, "demo journeys wait on someone")
        let data = try JSONEncoder().encode(snapshot)
        let back = try JSONDecoder().decode(WatchSnapshot.self, from: data)
        XCTAssertEqual(back.journeys, snapshot.journeys)
    }

    func testSampleHasEveryRingAndForms() {
        let sample = WatchSnapshot.sample()
        XCTAssertEqual(Set(sample.allWaiting.map(\.item.ring)), Set(BTS3Ring.allCases))
        XCTAssertTrue(sample.forms.contains { $0.media?.isPlayable == true })
        XCTAssertTrue(sample.forms.allSatisfy { $0.status == .pending })
    }
}
