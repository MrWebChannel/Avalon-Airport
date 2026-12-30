// Map
// Does: Turns an approved built flight into hub content, and takes it out again.
// Domain: FlightDraft, Flight, HubFile, FormRule
// Interactions: I-03

import Foundation
import Model

/// Build 19: turns a flight a Pilot or Brigadier built (FlightDraft) into hub content once the Captain
/// approves it: an Airline for the builder, the Flight, a journey template, and a package Engine whose
/// Passport rules hold the Forms (with media and quizzes; the quiz answer key lives only in the Engine).
public enum FlightPublisher {
    /// A name made safe for use in an id.
    static func slug(_ s: String) -> String {
        let cleaned = s.uppercased().replacingOccurrences(of: "[^A-Z0-9]+", with: "-", options: .regularExpression)
        return cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    /// The ids a built flight gets in the hub.
    public static func ids(for draft: FlightDraft) -> (flight: String, engine: String, template: String) {
        let short = String(draft.id.replacingOccurrences(of: "-", with: "").prefix(8)).uppercased()
        return ("FL-B-\(short)", "EN-B-\(short)", "JT-B-\(short)")
    }

    /// What each action delivers, in waypoint order ("Waypoint 1: Quiz passed"). Every action is a deliverable.
    public static func deliverables(for draft: FlightDraft) -> [String] {
        draft.waypoints.enumerated().flatMap { w, wp in
            let place = wp.title.isEmpty ? "Waypoint \(w + 1)" : wp.title
            return wp.actions.map { "\(place): \($0.kind.deliverableName)" }
        }
    }

    /// Build 25: the built flight's waypoints, each with one deliverable per tile.
    public static func waypoints(for draft: FlightDraft) -> [FlightWaypoint] {
        draft.waypoints.enumerated().map { w, wp in
            FlightWaypoint(title: wp.title.isEmpty ? "Waypoint \(w + 1)" : wp.title,
                           deliverables: wp.actions.map(\.kind.deliverableName))
        }
    }

    /// Form rules for every action, in waypoint order. Request authorization becomes a Form the authorizer
    /// answers until the authority track is in code.
    public static func formRules(for draft: FlightDraft, flightId: String) -> [FormRule] {
        var rules: [FormRule] = []
        let when = PassportWhen(event: .flightDeparted, flight: flightId)
        for (w, wp) in draft.waypoints.enumerated() {
            let place = wp.title.isEmpty ? "Waypoint \(w + 1)" : wp.title
            for (a, action) in wp.actions.enumerated() {
                let id = "\(flightId)-\(w + 1)-\(a + 1)"
                let prompt = action.prompt?.trimmingCharacters(in: .whitespaces)
                switch action.kind {
                case .ask, .answers:
                    rules.append(FormRule(id: id, title: "\(place): \(action.kind.name)",
                                          prompt: prompt?.isEmpty == false ? prompt : action.kind.name,
                                          stamp: id, stampTitle: "\(place): answered", when: when))
                case .media:
                    rules.append(FormRule(id: id, title: "\(place): \(action.media?.title ?? "Watch")",
                                          prompt: "Did you finish this?", stamp: id, stampTitle: "\(place): watched",
                                          when: when, media: action.media))
                case .document:
                    let media = action.documentURL.map { FormMedia(type: .lesson, url: $0, require: .opened, title: "Document") }
                    rules.append(FormRule(id: id, title: "\(place): Review document", prompt: "Did you review the document?",
                                          stamp: id, stampTitle: "\(place): document reviewed", when: when, media: media))
                case .quiz:
                    rules.append(FormRule(id: id, title: "\(place): Quiz", prompt: "Answer the questions to continue.",
                                          stamp: id, stampTitle: "\(place): quiz passed", when: when, quiz: action.quiz))
                case .verify:
                    let what = prompt?.isEmpty == false ? prompt! : "this step"
                    rules.append(FormRule(id: id, title: "\(place): Verify", prompt: "Did you do this: \(what)?",
                                          stamp: id, stampTitle: what, when: when))
                case .arrive:
                    let address = action.arrival?.address ?? "the place"
                    rules.append(FormRule(id: id, title: "\(place): Arrive", prompt: "Did you arrive at \(address)?",
                                          stamp: id, stampTitle: "\(place): arrived", when: when, arrival: action.arrival))
                case .authorize:
                    // Build 24: a decision is a deliverable too. Build 31: it becomes an authority request on
                    // the leg (requested when the flight departs), answered by a human in that role.
                    let what = prompt?.isEmpty == false ? prompt! : "Approve the next step"
                    var rule = FormRule(id: id, title: "\(place): \(action.authorizer ?? "Captain") authorizes",
                                        prompt: what, stamp: id, stampTitle: "\(place): authorized", when: when)
                    rule.authorizer = action.authorizer ?? "Captain"
                    rules.append(rule)
                }
            }
        }
        return rules
    }

    /// Adds the approved flight to `hubId`'s package in the file (the HCS hub in the MVP). Does nothing if the
    /// flight is already there, so it can be re-applied safely.
    /// Interaction I-03: Approve or reject a built flight.
    public static func merge(_ draft: FlightDraft, hubId: String, airportId: String, into file: HubFile) -> HubFile {
        var file = file
        let ids = ids(for: draft)
        // Build 39: a hub that was reorganized keeps the flights approved into it, in its first package and airport.
        guard let p = file.packages.firstIndex(where: { $0.hubId == hubId }) ?? file.packages.indices.first,
              !file.packages[p].flights.contains(where: { $0.id == ids.flight }) else { return file }
        let airlineId = "AL-PILOT-\(slug(draft.author))"
        if !file.packages[p].airlines.contains(where: { $0.id == airlineId }) {
            file.packages[p].airlines.append(Airline(id: airlineId, name: "\(draft.author) (pilot)", type: "Pilot"))
        }
        if let a = file.packages[p].airports.firstIndex(where: { $0.id == airportId }) ?? file.packages[p].airports.indices.first,
           !file.packages[p].airports[a].airlineIds.contains(airlineId) {
            file.packages[p].airports[a].airlineIds.append(airlineId)
        }
        file.packages[p].flights.append(Flight(
            id: ids.flight, airlineId: airlineId, title: draft.title,
            description: "Built by \(draft.author) in the Flight Builder; approved by the Captain.",
            defaultDeliverables: deliverables(for: draft), typicalDurationDays: max(draft.waypoints.count * 2, 2), engineIds: [ids.engine],
            waypoints: waypoints(for: draft)))
        file.packages[p].engines.append(EngineDescriptor(
            id: ids.engine, name: "\(draft.title) Forms", type: .contentBehavior, tier: .package,
            signature: Hashing.sha256(""), passport: PassportRules(forms: formRules(for: draft, flightId: ids.flight)),
            flights: [ids.flight]))
        file.packages[p].journeyTemplates.append(JourneyTemplate(
            id: ids.template, title: draft.title, destinationTitle: "\(draft.title) complete",
            successCriteria: ["Every Form on the flight answered"], steps: [JourneyStep(flight: ids.flight)]))
        return file
    }

    /// Takes an approved flight back out of a hub file: its flight, engine and journey template, and the
    /// builder's pilot airline if it no longer operates any flight there.
    public static func remove(_ draft: FlightDraft, from file: HubFile) -> HubFile {
        var file = file
        let ids = ids(for: draft)
        let airlineId = "AL-PILOT-\(slug(draft.author))"
        for p in file.packages.indices {
            file.packages[p].flights.removeAll { $0.id == ids.flight }
            file.packages[p].engines.removeAll { $0.id == ids.engine }
            file.packages[p].journeyTemplates.removeAll { $0.id == ids.template }
            if !file.packages[p].flights.contains(where: { $0.airlineId == airlineId }) {
                file.packages[p].airlines.removeAll { $0.id == airlineId }
                for a in file.packages[p].airports.indices {
                    file.packages[p].airports[a].airlineIds.removeAll { $0 == airlineId }
                }
            }
        }
        return file
    }
}
