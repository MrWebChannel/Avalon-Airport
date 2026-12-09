import XCTest
@testable import Model
@testable import Engine
@testable import Passport

// Build 26: arrival checks (geofence) on waypoints with a place.
final class ArrivalTests: XCTestCase {
    let place = ArrivalSpec(address: "1200 Ocean Ave, Santa Monica", latitude: 34.01, longitude: -118.49, windowMinutes: 90)

    func testWindowAroundTheAppointment() throws {
        let appointment = Date(timeIntervalSince1970: 1_800_000_000)
        let w = try XCTUnwrap(place.window(appointment: appointment, legDue: nil))
        XCTAssertEqual(w.start, appointment.addingTimeInterval(-90 * 60))
        XCTAssertEqual(w.end, appointment.addingTimeInterval(90 * 60))
    }

    func testWindowFallsBackToTheDueDay() throws {
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let w = try XCTUnwrap(place.window(appointment: nil, legDue: due))
        XCTAssertTrue(w.contains(due))
        XCTAssertEqual(w.duration, 86_400, accuracy: 3_600)
        XCTAssertNil(place.window(appointment: nil, legDue: nil))
    }

    func testWindowStaysBetween30MinutesAnd4Hours() {
        XCTAssertEqual(ArrivalSpec(address: "x", windowMinutes: 10).windowMinutes, 30)
        XCTAssertEqual(ArrivalSpec(address: "x", windowMinutes: 600).windowMinutes, 240)
        XCTAssertEqual(ArrivalSpec.windowChoices.first, 30)
        XCTAssertEqual(ArrivalSpec.windowChoices.last, 240)
        XCTAssertEqual(ArrivalSpec(address: "x").radiusMeters, 200)
    }

    func testArriveTileBecomesAnArrivalFormAndMissedArrivalIsFog() throws {
        var arrive = DraftAction.new(.arrive)
        XCTAssertTrue(arrive.needsDetails, "needs a place found on the map")
        arrive.arrival = place
        XCTAssertFalse(arrive.needsDetails)
        let draft = FlightDraft(title: "Checkup", author: "Pat", waypoints: [DraftWaypoint(title: "Clinic", actions: [arrive])],
                                createdAt: Date(), updatedAt: Date())
        XCTAssertEqual(FlightPublisher.deliverables(for: draft), ["Clinic: Arrival verified"])
        let rule = try XCTUnwrap(FlightPublisher.formRules(for: draft, flightId: "FL-X").first)
        XCTAssertEqual(rule.arrival, place)

        var passport = Passport()
        let request = PassportRequest(kind: .form, engineId: "e", ruleId: rule.id, title: rule.title, prompt: rule.prompt,
                                      stampId: rule.stamp, stampTitle: rule.stampTitle ?? rule.title,
                                      ref: PassportRef(journeyId: "J", journeyTitle: "J", boardingPassId: "BP-1"), arrival: rule.arrival)
        let form = try XCTUnwrap(passport.receive(request, at: Date()).form)
        XCTAssertEqual(form.arrival, place)

        let appointment = Date().addingTimeInterval(-5 * 3600)
        passport.setAppointment(formId: form.id, at: appointment)
        let stored = try XCTUnwrap(passport.form(form.id))
        XCTAssertTrue(stored.arrivalMissed(legDue: nil), "window closed 3.5 hours ago, still pending")
        passport.markArrived(formId: form.id, at: Date())
        XCTAssertEqual(passport.form(form.id)?.status, .pending, "location never stamps on its own")
    }
}
