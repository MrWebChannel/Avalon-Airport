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

    func testPrivateFlightsNeverLeaveAndTheRestSayTheyArePublic() throws {
        var secret = offering("Secret", 2); secret.visibility = .isPrivate
        let list = FlightList(airport: airport, airlines: airlines, offerings: [offering("Open", 2), secret], at: now)
        XCTAssertEqual(list.flights.map(\.title), ["Open"])
        let text = String(decoding: try list.json(), as: UTF8.self)
        XCTAssertFalse(text.contains("Secret")); XCTAssertTrue(text.contains("\"visibility\":\"public\""), "What the server looks for")
        XCTAssertNotEqual(HumanRequest.decidePublisher("1", name: "HCS", status: "approved", by: "K"), .decidePublisher("1", name: "HCS 2", status: "approved", by: "K"))
    }

    func testTheBoardFollowsTheClock() {
        var o = offering("Hike", 2); o.boardingMinutes = 30   // starts in two days, lasts an hour
        /// The board a number of minutes from now.
        func at(_ minutes: Double) -> (BoardState, String?) { let t = now.addingTimeInterval(minutes * 60); return (o.board(at: t), o.countdown(at: t)) }
        XCTAssertEqual(at(0).0, .onTime); XCTAssertEqual(at(0).1, "Boards in 1 day 23 hours")
        XCTAssertEqual(at(2_880 - 30 - 310).1, "Boards in 5 hours 10 min"); XCTAssertEqual(at(2_880 - 42).1, "Boards in 12 min")
        XCTAssertEqual(at(2_880 - 30).0, .boarding); XCTAssertNil(at(2_880 - 30).1)
        XCTAssertEqual(at(2_880).0, .underWay); XCTAssertFalse(o.isOver(at: now.addingTimeInterval(2_880 * 60)))
        // Two hours late: everything moves with it, and the planned time is kept.
        o.delayedTo = o.start?.addingTimeInterval(7_200)
        XCTAssertEqual(at(0).0, .delayed); XCTAssertEqual(at(0).1, "Boards in 2 days 1 hour"); XCTAssertEqual(at(2_880).0, .delayed)
        XCTAssertFalse(o.isOver(at: now.addingTimeInterval(2_999 * 60))); XCTAssertTrue(o.isOver(at: now.addingTimeInterval(3_060 * 60)))
        XCTAssertEqual(o.problems(), [])
        o.status = .cancelled; XCTAssertEqual(at(0).0, .cancelled); XCTAssertNil(at(0).1); XCTAssertFalse(o.canBook)
        o = offering("Backwards", 2); o.delayedTo = now; XCTAssertEqual(o.problems().count, 1)
        o = offering("Course", nil); XCTAssertEqual(o.board(at: now), .anyTime); XCTAssertNil(o.countdown(at: now))
        o = offering("No boarding", 1); XCTAssertEqual(o.countdown(at: now), "Starts in 1 day")
    }

    func testAPaidTicketFollowsADelayButNotAPrice() throws {
        var o = offering("Hike", 2); o.url = "https://buy.stripe.com/abc"; o.price = "$45"
        let list = FlightList(airport: airport, airlines: airlines, offerings: [o], payments: PaymentAccount(id: "10000000-0000-4000-8000-000000000001"), at: now)
        var ticket = try XCTUnwrap(FlightTicket(for: list.flights[0], in: list, at: now))
        o.price = "$90"; o.delayedTo = o.start?.addingTimeInterval(3_600); o.status = .cancelled
        ticket.follow(o)
        XCTAssertEqual(ticket.offering.price, "$45"); XCTAssertEqual(ticket.offering.delayedTo, o.delayedTo); XCTAssertEqual(ticket.offering.status, .cancelled)
        var other = o; other.id = "x"; other.start = nil; ticket.follow(other); XCTAssertNotNil(ticket.offering.start)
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
