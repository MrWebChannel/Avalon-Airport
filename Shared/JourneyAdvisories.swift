// Map
// Does: Plain, rule-based advisories about a journey. Never AI.
// Domain: Advisory, JourneyInstruments
// Interactions: I-19

import Foundation
import Model
import Visuals

// Build 27: flight advisories. Rule-based only, no AI: each rule looks at complexity (flight level) and
// ETA facts the journey already records, and fills fixed wording with the journey's own names and numbers.
// At most three are shown on Altitude, most urgent first; a leg card shows the first one for its leg.

/// One advisory: the rule behind it, the leg, and the text.
struct Advisory: Identifiable, Hashable {
    /// Which rule spoke.
    enum Rule: String, Hashable {
        case complexityDueSoon = "COMPLEXITY × ETA"
        case slipped = "SLIPPED ETA"
        case lowFuel = "LOW FUEL"
        case outsideHolding = "OUTSIDE PARTY HOLDING"
        case arrivalToday = "ARRIVAL TODAY"
        case authorityExpiring = "AUTHORITY EXPIRING"
    }
    var id: String { "\(rule.rawValue)-\(boardingPassId ?? "journey")" }
    var rule: Rule
    var boardingPassId: String?
    var text: String
    /// Lower is more urgent.
    var rank: Int
}

/// Build 30: the advisory thresholds. Defaults as in build 27; the Captain can change them in
/// Tower → Settings → Flight advisories (stored on this device).
struct AdvisoryThresholds: Equatable {
    /// A leg at FL4+ due within this many days.
    var dueSoonDays = 10
    /// An outside party holding a leg longer than this many days.
    var outsideHoldingDays = 5
    /// Fuel needle below this percentage of the planned schedule counts as low.
    var lowFuelPercent = 35

    static let dueSoonKey = "avalon.advisory.dueSoonDays"
    static let outsideHoldingKey = "avalon.advisory.outsideHoldingDays"
    static let lowFuelKey = "avalon.advisory.lowFuelPercent"
    static let dueSoonRange = 3...30
    static let outsideHoldingRange = 1...21
    static let lowFuelRange = 10...60

    /// What this device uses: the Captain's settings, or the defaults.
    static var current: AdvisoryThresholds {
        let d = UserDefaults.standard
        var t = AdvisoryThresholds()
        if d.object(forKey: dueSoonKey) != nil { t.dueSoonDays = d.integer(forKey: dueSoonKey) }
        if d.object(forKey: outsideHoldingKey) != nil { t.outsideHoldingDays = d.integer(forKey: outsideHoldingKey) }
        if d.object(forKey: lowFuelKey) != nil { t.lowFuelPercent = d.integer(forKey: lowFuelKey) }
        return t
    }
}

/// The rules.
enum JourneyAdvisor {

    /// Checks every leg against the rules and returns what is worth saying, most pressing first.
    /// Interaction I-19: See where a journey stands.
    static func advisories(journey: Journey, instruments: JourneyInstruments, forms: [PassportForm],
                           thresholds: AdvisoryThresholds = .current,
                           now: Date = Date(), calendar: Calendar = .current) -> [Advisory] {
        let dueSoonDays = thresholds.dueSoonDays
        let outsideHoldingDays = thresholds.outsideHoldingDays
        let lowFuelFraction = Double(thresholds.lowFuelPercent) / 100
        /// Whole days between two dates.
        func days(_ from: Date, _ to: Date) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        }
        let passes = journey.boardingPasses.filter { $0.status != .cancelled }
        let levels = Dictionary(uniqueKeysWithValues: instruments.legs.map { ($0.id, $0) })
        let waiting = journey.waitingActions()
        var out: [Advisory] = []

        for bp in passes where !bp.status.isTerminal {
            let level = levels[bp.id]?.level ?? 1
            // 1. High complexity and due soon.
            if level >= 4, let eta = bp.eta {
                let left = days(now, eta)
                if left >= 0 && left <= dueSoonDays {
                    let hands = levels[bp.id]?.hands ?? "everyone involved"
                    out.append(Advisory(rule: .complexityDueSoon, boardingPassId: bp.id,
                                        text: "\(bp.code) is at FL\(level) and due \(left == 0 ? "today" : "in \(left) day\(left == 1 ? "" : "s")"): confirm each hand-off (\(hands)) this week.",
                                        rank: 10 + left))
                }
            }
            // 2. Slipped ETA, and what moves with it.
            if let eta = bp.eta, let original = bp.originalEta {
                let slip = days(original, eta)
                if slip >= 1 {
                    let downstream = passes.filter { $0.dependsOn.contains(bp.id) && !$0.status.isTerminal }.map(\.code)
                    let who = journey.airline(bp.airlineId)?.name ?? (bp.kind == .customs ? "you" : "the provider")
                    let moves = downstream.isEmpty ? "" : " \(downstream.joined(separator: " and ")) move\(downstream.count == 1 ? "s" : "") with it;"
                    out.append(Advisory(rule: .slipped, boardingPassId: bp.id,
                                        text: "\(bp.code) slipped \(slip) day\(slip == 1 ? "" : "s").\(moves) ask \(who) for a firm date.",
                                        rank: 20 - min(slip, 15)))
                }
            }
            // 4. Outside party holding.
            if let w = waiting.first(where: { $0.boardingPassId == bp.id && $0.ring == .outer }), let since = w.since {
                let held = days(since, now)
                if held > outsideHoldingDays {
                    out.append(Advisory(rule: .outsideHolding, boardingPassId: bp.id,
                                        text: "\(w.who) has held \(bp.code) for \(held) days: nudge them, or plan around it.",
                                        rank: 30 - min(held, 20)))
                }
            }
            // 6. Build 31: authority waiting on you that expires within a day.
            for a in (bp.authority ?? []) where a.expiresSoon(now: now) {
                out.append(Advisory(rule: .authorityExpiring, boardingPassId: bp.id,
                                    text: "\(bp.code): \(a.requestedBy) is waiting for your answer on \"\(a.title)\". It expires \(a.expiresAt?.formatted(date: .omitted, time: .shortened) ?? "soon"); grant or reject it in the Inbox.",
                                    rank: 3))
            }
            // 5. Arrival today with no appointment time.
            for f in forms where f.ref?.boardingPassId == bp.id && f.status == .pending && f.arrival != nil && f.appointmentAt == nil {
                if let eta = bp.eta, calendar.isDate(eta, inSameDayAs: now) {
                    out.append(Advisory(rule: .arrivalToday, boardingPassId: bp.id,
                                        text: "\(bp.code) is due today: set the appointment time so the arrival check at \(f.arrival?.address ?? "the place") is armed when it matters.",
                                        rank: 5))
                }
            }
        }

        // 3. Low fuel: the projected landing has slipped and little of the planned schedule is left.
        let plannedEnd = passes.compactMap(\.originalEta).max()
        let projectedEnd = passes.compactMap(\.eta).max()
        if let planned = plannedEnd, let projected = projectedEnd, passes.contains(where: { !$0.status.isTerminal }) {
            let slip = days(planned, projected)
            if slip > 0 && instruments.fuel.fraction < lowFuelFraction {
                let date = { (d: Date) in d.formatted(.dateTime.month(.abbreviated).day()) }
                out.append(Advisory(rule: .lowFuel, boardingPassId: nil,
                                    text: "Low fuel (\(instruments.fuel.value) left): the landing is now projected for \(date(projected)), \(slip) day\(slip == 1 ? "" : "s") past the planned \(date(planned)). Protect what's left: no new slips.",
                                    rank: 12))
            }
        }
        return out.sorted { $0.rank < $1.rank }
    }
}
