import SwiftUI
import Model
import Engine
import Visuals

// Build 20: computing the journey instruments from data the journey already records (no status reports).
// MVP measures, kept simple and explainable:
//  Altitude  = distinct parties on the leg (airline, assigned crew, an outside provider, you) + open deliverables.
//  Fog       = ETA slipped (rescheduled), delayed or holding, a failed or locked quiz on the leg.
//  Fuel      = planned journey length minus the slip of the projected landing ("4 of 16 days").
//  Airspeed  = how long the current waits on others (Middle and Outer rings) have been waiting, on average.
//  Tachometer= the Captain's average response to Passport Forms on this journey (answered, plus any still open).

struct JourneyInstruments {
    var legs: [InstrumentLeg]
    var fuel: DialReading
    var airspeed: DialReading
    var tachometer: DialReading
}

extension AppModel {
    func instruments(for journeyId: String, now: Date = Date()) -> JourneyInstruments? {
        guard let journey = journeys.first(where: { $0.id == journeyId }) else { return nil }
        let captain = journey.members.first { $0.role == .captain }
        let currentId = journey.boardingPasses.first { !$0.status.isTerminal }?.id
        let forms = passport.forms.filter { $0.ref?.journeyId == journeyId }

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
            let openDeliverables = journey.deliverables.filter { $0.boardingPassId == bp.id && $0.status != .filed }.count
            let level = min(max(hands.count + openDeliverables, 1), 5)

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
    private func speedReading(ages: [TimeInterval], none: String, label: String) -> DialReading {
        guard !ages.isEmpty else { return DialReading(fraction: 1, value: "No waits", detail: none) }
        let days = ages.reduce(0, +) / Double(ages.count) / 86_400
        let text = days < 1 ? String(format: "%.1f days", days) : String(format: "%.1f days", days)
        return DialReading(fraction: 1 - min(days / 5, 1), value: text, detail: label)
    }
}

/// The Altitude view: complexity chart with fog, and the three dials.
struct AltitudePanelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let journeyId: String
    let destination: String

    var body: some View {
        if let inst = model.instruments(for: journeyId) {
            VStack(spacing: 16) {
                ComplexityChartView(legs: inst.legs, destination: destination)
                    .frame(minHeight: 360)
                    .padding(12)
                    .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 20))
                    .foregroundStyle(.white)
                if sizeClass == .regular {
                    HStack(spacing: 14) { dials(inst) }
                } else {
                    VStack(spacing: 10) { dials(inst) }
                }
                Text("Altitude: how many hands are on each leg. Fog: what's going wrong (tap it). Fuel: schedule buffer left. Airspeed: everyone else's pace. Tachometer: yours.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func dials(_ inst: JourneyInstruments) -> some View {
        DialView(kind: .fuel, reading: inst.fuel)
        DialView(kind: .airspeed, reading: inst.airspeed)
        DialView(kind: .tachometer, reading: inst.tachometer)
    }
}
