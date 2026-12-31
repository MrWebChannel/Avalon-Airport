import XCTest
@testable import Model
import Engine

// Build 48: the public flight list.
final class FlightListTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let airport = Airport(id: "AP-1", name: "Trail Airport", summary: "Hikes", airlineIds: ["AL-1", "AL-2"], brigadier: "Joe")
    let airlines = [Airline(id: "AL-1", name: "Trails", type: "hikes", contact: BusinessContact(name: "Joe", phone: "+1 555 0100")), Airline(id: "AL-2", name: "Kayaks", type: "water")]

    func offering(_ title: String, _ days: Double?, airline: String = "AL-1") -> FlightOffering {
        FlightOffering(id: title, airlineId: airline, title: title, start: days.map { now.addingTimeInterval($0 * 86_400) }, end: days.map { now.addingTimeInterval($0 * 86_400 + 3_600) },
                       timeZone: "America/Los_Angeles", url: "https://example.com/book")
    }

    func testTheListHoldsOnlyWhatIsAheadAndPublic() throws {
        let list = FlightList(airport: airport, airlines: airlines, offerings: [offering("Later", 9), offering("Any time", nil), offering("Over", -1), offering("Sooner", 2)], at: now)
        XCTAssertEqual(list.flights.map(\.title), ["Sooner", "Later", "Any time"])
        XCTAssertEqual(list.airlines.map(\.id), ["AL-1"], "Only airlines that fly")
        let text = String(decoding: try list.json(), as: UTF8.self)
        XCTAssertFalse(text.contains("555"), "No contact details"); XCTAssertFalse(text.contains("Joe"))
        XCTAssertTrue(text.contains("\"format\":\"avalon-flights/1\"")); XCTAssertTrue(text.contains("https://example.com/book"), "Slashes stay readable")
        XCTAssertEqual(try list.json(), try list.json(), "The same list gives the same text")
        XCTAssertEqual(try FlightList.fromJSON(try list.json()), list)
    }

    func testReadsTheWidgetsSampleShape() throws {
        let json = #"{"format":"avalon-flights/1","airport":{"id":"A","name":"HCS"},"airlines":[],"flights":[{"id":"1","title":"X","start":"2027-01-21T18:30:00-08:00"},{"id":"2","title":"Day","start":"2027-01-22"}]}"#
        let list = try FlightList.fromJSON(Data(json.utf8))
        XCTAssertEqual(list.flights[0].start, ISO8601DateFormatter().date(from: "2027-01-22T02:30:00Z"))
        XCTAssertNotNil(list.flights[1].start)
        XCTAssertThrowsError(try FlightList.fromJSON(Data(#"{"format":"other/1","airport":{"id":"A","name":"x"},"airlines":[],"flights":[]}"#.utf8)))
        XCTAssertThrowsError(try FlightList.fromJSON(Data("<html>".utf8)))
    }

    func testProblemsAreFoundBeforePublishing() {
        XCTAssertEqual(offering("Fine", 2).problems(), [])
        for bad in ["http://example.com", "javascript:alert(1)", "example.com", "https://localhost"] {
            var o = offering("Bad", 2); o.url = bad
            XCTAssertEqual(o.problems().count, 1, bad); XCTAssertFalse(o.canBook)
        }
        var o = offering("", 2); XCTAssertEqual(o.problems().count, 1)
        o = offering("Backwards", 2); o.end = o.start; XCTAssertEqual(o.problems().count, 1)
        o = offering("Video", 2); o.video = "https://youtu.be/dQw4w9WgXcQ"; XCTAssertEqual(o.problems(), [])
        o.video = "https://youtube.com.evil.example/x"; XCTAssertEqual(o.problems().count, 1)
        o = offering("Full", 2); o.seatsLeft = 0; XCTAssertFalse(o.canBook)
    }

    func testTheConfirmationCoversEveryWordAndTheAddress() {
        let a = FlightList(airport: airport, airlines: airlines, offerings: [offering("Hike", 2)], at: now)
        var changed = offering("Hike", 2); changed.price = "$5"
        let b = FlightList(airport: airport, airlines: airlines, offerings: [changed], at: now)
        let request = HumanRequest.publishFlights(a, to: "https://x.example/1", by: "K")
        XCTAssertEqual(request.item, "Publish 1 flight from Trail Airport for everyone to see")
        XCTAssertNotEqual(request, .publishFlights(b, to: "https://x.example/1", by: "K"))
        XCTAssertNotEqual(request, .publishFlights(a, to: "https://x.example/2", by: "K"))
    }

    func testAHubFileCanPointToItsList() {
        var file = SampleCatalog.hubFiles[0]
        XCTAssertEqual(file.problems(), [])
        let before = file.fingerprint
        file.packages[0].airports[0].flightList = "https://x.example/list.json"
        XCTAssertNotEqual(file.fingerprint, before, "Part of what the owner signs")
        XCTAssertEqual(file.problems(), [])
        file.packages[0].airports[0].flightList = "ftp://x"
        XCTAssertEqual(file.problems().count, 1)
    }
}
