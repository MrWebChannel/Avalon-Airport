import XCTest
@testable import Model

// Build 49: payment links and tickets.
final class PaymentTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let account = PaymentAccount(id: "10000000-0000-4000-8000-000000000001")

    func list(_ link: String, payments: PaymentAccount?) -> FlightList {
        FlightList(airport: Airport(id: "A", name: "Trail Airport"), airlines: [], offerings: [FlightOffering(id: "1", title: "Hike", price: "$45", url: link)], payments: payments, at: now)
    }

    func testOnlyStripesOwnPagesArePaymentLinks() {
        for good in ["https://buy.stripe.com/abc", "https://buy.stripe.com/test_abc", "https://book.stripe.com/x"] { XCTAssertTrue(StripeLink.isPayment(URL(string: good)), good) }
        for bad in ["http://buy.stripe.com/abc", "https://buy.stripe.com.evil.example/abc", "https://evil.example/buy.stripe.com", "https://buy.stripe.com/", "https://dashboard.stripe.com/x"] {
            XCTAssertFalse(StripeLink.isPayment(URL(string: bad)), bad)
        }
        XCTAssertTrue(StripeLink.isTest(URL(string: "https://buy.stripe.com/test_abc")!)); XCTAssertFalse(StripeLink.isTest(URL(string: "https://buy.stripe.com/abc")!))
    }

    func testStripeGetsTheFingerprintAndNeverTheCode() throws {
        let list = list("https://buy.stripe.com/test_abc?locale=en&client_reference_id=old", payments: account)
        let ticket = try XCTUnwrap(FlightTicket(for: list.flights[0], in: list, at: now))
        let page = try XCTUnwrap(ticket.paymentPage), items = try XCTUnwrap(URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.filter { $0.name == "client_reference_id" }.map(\.value), [ticket.fingerprint + "_1"], "The fingerprint, and which flight")
        XCTAssertEqual(items.first { $0.name == "locale" }?.value, "en")
        XCTAssertFalse(page.absoluteString.contains(ticket.code))
        XCTAssertEqual(ticket.code.count, 64); XCTAssertEqual(ticket.fingerprint.count, 64); XCTAssertTrue(ticket.isTest)
        XCTAssertNotEqual(ticket.code, FlightTicket(for: list.flights[0], in: list, at: now)?.code)
    }

    func testNoTicketWithoutAConnectedAccountOrAStripeLink() {
        for l in [list("https://buy.stripe.com/abc", payments: nil), list("https://example.com/book", payments: account), list("https://buy.stripe.com/abc", payments: PaymentAccount(id: "x"))] {
            XCTAssertNil(FlightTicket(for: l.flights[0], in: l, at: now))
        }
    }

    func testOnlyTheServersAnswerMakesATicketPaid() throws {
        let list = list("https://buy.stripe.com/abc", payments: account)
        var ticket = try XCTUnwrap(FlightTicket(for: list.flights[0], in: list, at: now))
        ticket.update(status: nil, test: false, at: now); XCTAssertEqual(ticket.status, .started)
        ticket.update(status: "something new", test: false, at: now); XCTAssertEqual(ticket.status, .started)
        ticket.update(status: "paid", test: true, at: now); XCTAssertEqual(ticket.status, .paid); XCTAssertTrue(ticket.isTest)
        ticket.update(status: nil, test: false, at: now); XCTAssertEqual(ticket.status, .paid, "Silence doesn't undo a payment")
        ticket.update(status: "refunded", test: true, at: now); XCTAssertEqual(ticket.status, .refunded)
    }

    func testAnOlderListStillLoads() throws {
        let old = #"{"format":"avalon-flights/1","airport":{"id":"A","name":"x"},"airlines":[],"flights":[]}"#
        XCTAssertNil(try FlightList.fromJSON(Data(old.utf8)).payments)
        XCTAssertEqual(try FlightList.fromJSON(try list("https://buy.stripe.com/abc", payments: account).json()).payments, account)
    }
}
