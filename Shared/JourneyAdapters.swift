// Map
// Does: Turns journey data into what the pictures need. Shared by iPhone, iPad and Apple TV.
// Domain: JourneyInstruments, WaitingAction, BoardingPass
// Interactions: I-19

import Foundation
import Model
import Engine
import Visuals

// Build 22: code shared by the iPhone/iPad app and the Apple TV app (this folder is in both targets).
// It turns journeys into what the shared pictures in AvalonKit/Visuals draw: route legs, departure rows,
// Orbit dots and the journey instruments.

// MARK: - Route and departures

extension FlightBoardRow {
    /// This leg, ready to draw on the route.
    func leg(currentId: String?) -> JourneyLeg {
        let state: JourneyLeg.State
        if status.isTerminal {
            state = .flown
        } else if status == .delayed || status == .holding {
            state = .delayed
        } else if id == currentId {
            state = .current
        } else {
            state = .scheduled
        }
        return JourneyLeg(id: id, code: code, title: title, detail: operatedBy, state: state,
                          holdingParty: holdingParty)
    }

    /// This leg as a line on the departures board.
    func departure(journeyTitle: String) -> DepartureRow {
        let tone: DepartureRow.Tone
        let label: String
        switch status {
        case .landed, .closed: tone = .landed; label = "LANDED"
        case .cancelled: tone = .landed; label = "CANCELLED"
        case .delayed, .holding: tone = .delayed; label = status == .holding ? "HOLDING" : "DELAYED"
        case .boarding: tone = .boarding; label = "BOARDING"
        case .departed, .inFlight: tone = .onTime; label = "IN FLIGHT"
        case .proposed, .scheduled: tone = .scheduled; label = "SCHEDULED"
        }
        let time = eta.map { departureTime.string(from: $0).uppercased() } ?? "--"
        return DepartureRow(id: id, time: time, code: code, leg: title, airline: operatedBy,
                            journey: journeyTitle, status: label, tone: tone,
                            bottleneck: tone == .delayed ? holdingParty : nil)
    }
}

let departureTime: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "MMM d"
    return f
}()

// MARK: - Instruments

/// The dials and flight levels of one journey. Computed when shown, never stored.
struct JourneyInstruments {
    var legs: [InstrumentLeg]
    var fuel: DialReading
    var airspeed: DialReading
    var tachometer: DialReading
}

extension JourneyInstruments {
    /// `forms` = the Passport Forms of this journey (empty where there is no Passport, e.g. Apple TV).
    static func make(journey: Journey, forms: [PassportForm], now: Date = Date()) -> JourneyInstruments {
        let captain = journey.members.first { $0.role == .captain }
        let currentId = journey.boardingPasses.first { !$0.status.isTerminal }?.id

        var legs: [InstrumentLeg] = []
        for bp in journey.boardingPasses where bp.status != .cancelled {
            var hands: [String] = []
            if let airline = journey.airline(bp.airlineId) { hands.append(airline.name) }
            for id in bp.crewIds { if let c = journey.crewMember(id) { hands.append(c.displayName) } }
            if let w = bp.waitingOn {
                switch w.kind {
                case .external: hands.append(w.ref ?? "outside provider")
                case .passenger, .document: hands.append("you")
                default: break
                }
            }
            if bp.kind == .customs && !hands.contains("you") { hands.append("you") }
            // Build 31: an authority request waiting on you is one more hand, and counts like a deliverable.
            let pendingAuthority = (bp.authority ?? []).filter { $0.state == .requested }
            if !pendingAuthority.isEmpty && !hands.contains("you") { hands.append("you") }
            let openDeliverables = journey.deliverables.filter { $0.boardingPassId == bp.id && $0.status != .filed }.count
            let level = min(max(hands.count + openDeliverables + pendingAuthority.count, 1), 5)

            var fog: [String] = []
            if let eta = bp.eta, let original = bp.originalEta, eta > original {
                let days = Calendar.current.dateComponents([.day], from: original, to: eta).day ?? 0
                if days > 0 { fog.append("Rescheduled: \(days) day\(days == 1 ? "" : "s") later than planned") }
            }
            if bp.status == .delayed || bp.status == .holding {
                fog.append(bp.status == .holding ? "Holding" : "Delayed")
            }
            if let w = bp.waitingOn, w.kind == .external {
                let since = w.since
                let days = Calendar.current.dateComponents([.day], from: since, to: now).day ?? 0
                if days >= 2 { fog.append("\(w.ref ?? "Outside provider"): no reply in \(days) days") }
            }
            // Build 31: authority that expired unanswered, or will within a day.
            for a in bp.authority ?? [] {
                if a.state == .expired { fog.append("Authority expired unanswered: \(a.title)") }
                else if a.expiresSoon(now: now), let e = a.expiresAt {
                    fog.append("Authority expires \(e.formatted(date: .abbreviated, time: .shortened)): \(a.title)")
                }
            }
            // Build 26: an arrival nobody confirmed before its window closed.
            for f in forms where f.ref?.boardingPassId == bp.id && f.arrivalMissed(legDue: bp.eta, now: now) {
                fog.append("Arrival not confirmed at \(f.arrival?.address ?? "the appointment")")
            }
            for f in forms where f.ref?.boardingPassId == bp.id && (f.quizAttempts ?? 0) > 0 && f.quizPassed != true {
                fog.append(f.quizLocked == true ? "Quiz failed \(f.quizAttempts ?? 0) times: waiting on the pilot"
                                                : "Quiz failed \(f.quizAttempts ?? 0) time\(f.quizAttempts == 1 ? "" : "s")")
            }

            let state: InstrumentLeg.State = bp.status.isTerminal ? .flown : (bp.id == currentId ? .current : .ahead)
            let label = hands.isEmpty ? "no one assigned" : hands.joined(separator: ", ")
            legs.append(InstrumentLeg(id: bp.id, title: bp.title, level: level, hands: label, state: state, fog: fog))
        }

        // Fuel: planned length vs the slip of the projected landing.
        let planned = journey.boardingPasses.compactMap(\.originalEta).max() ?? now
        let projected = journey.boardingPasses.compactMap(\.eta).max() ?? planned
        let plannedDays = max(Calendar.current.dateComponents([.day], from: journey.createdAt, to: planned).day ?? 1, 1)
        let slipDays = max(Calendar.current.dateComponents([.day], from: planned, to: projected).day ?? 0, 0)
        let left = max(plannedDays - slipDays, 0)
        let f = DateFormatter(); f.dateFormat = "MMM d"
        let fuel = DialReading(fraction: Double(left) / Double(plannedDays),
                               value: "\(left) of \(plannedDays) days",
                               detail: slipDays == 0 ? "On schedule: landing \(f.string(from: planned))"
                                                     : "Projected landing \(f.string(from: projected)) (planned \(f.string(from: planned)))")

        // Airspeed: average age of current waits on others.
        let others = journey.waitingActions().filter { $0.ring != .inner }.compactMap(\.since)
        let airspeed = speedReading(ages: others.map { now.timeIntervalSince($0) },
                                    none: "Nobody else is holding anything up", label: "Average wait on airlines, crew and outside providers")

        // Tachometer: the Captain's response time to Forms on this journey.
        var times: [TimeInterval] = forms.compactMap { f in f.answeredAt.map { $0.timeIntervalSince(f.requestedAt) } }
        times += forms.filter { $0.status == .pending }.map { now.timeIntervalSince($0.requestedAt) }
        let tach = speedReading(ages: times, none: "No Forms on this journey yet",
                                label: "\(captain?.displayName ?? "Your") average response: Forms and decisions")

        return JourneyInstruments(legs: legs, fuel: fuel, airspeed: airspeed, tachometer: tach)
    }

    /// Fast (right) under a day, middle third 1 to 3 days, slow (left) beyond; needle tops out at 5 days.
    private static func speedReading(ages: [TimeInterval], none: String, label: String) -> DialReading {
        guard !ages.isEmpty else { return DialReading(fraction: 1, value: "No waits", detail: none) }
        let days = ages.reduce(0, +) / Double(ages.count) / 86_400
        let text = days < 1 ? String(format: "%.1f days", days) : String(format: "%.1f days", days)
        return DialReading(fraction: 1 - min(days / 5, 1), value: text, detail: label)
    }
}

// MARK: - Orbit

/// One waiting action and its dot.
struct OrbitEntry: Identifiable {
    var id: String { action.id }
    var action: WaitingAction
    var dot: OrbitDot
    var journeyTitle: String

    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    /// The letter that names a journey on the Orbit (A, B, C...), by its position in the list.
    static func letter(_ index: Int) -> String { String(letters[index % letters.count]) }

    /// Every waiting action of the visible journeys, as Orbit dots ("B2" = journey B, flight 2).
    static func make(journeys: [Journey], visible: Set<String>) -> [OrbitEntry] {
        var out: [OrbitEntry] = []
        for (index, journey) in journeys.enumerated() where visible.contains(journey.id) {
            for action in journey.waitingActions() {
                let flightNumber = (journey.boardingPasses.firstIndex { $0.id == action.boardingPassId } ?? 0) + 1
                let waited = action.since.map { max(Date().timeIntervalSince($0) / 86_400, 0) } ?? 0
                let dot = OrbitDot(id: action.id, label: "\(letter(index))\(flightNumber)", ring: action.ring,
                                   legsToLand: action.legsToLand, journeyIndex: index, waitingDays: waited)
                out.append(OrbitEntry(action: action, dot: dot, journeyTitle: journey.title))
            }
        }
        return out
    }
}

extension BTS3Ring {
    /// What it means when this ring holds most of the waiting.
    var callout: String {
        switch self {
        case .outer: return "Most of the waiting is outside: providers you can't direct in Avalon. Nudge them or plan around them."
        case .middle: return "Most of the waiting is with organizations: their crew and pilots have the next move."
        case .inner: return "Most of the waiting is on you and your travelers: the next moves are yours."
        }
    }
}

extension WaitingAction {
    /// "Waiting 3 days · 2 legs to land"
    var waitingLine: String {
        var parts: [String] = []
        if let since {
            let days = max(Calendar.current.dateComponents([.day], from: since, to: Date()).day ?? 0, 0)
            parts.append(days == 0 ? "Waiting since today" : "Waiting \(days) day\(days == 1 ? "" : "s")")
        }
        parts.append("\(legsToLand) leg\(legsToLand == 1 ? "" : "s") to land")
        return parts.joined(separator: " · ")
    }
}
