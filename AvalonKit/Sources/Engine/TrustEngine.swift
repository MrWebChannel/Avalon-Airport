// Map
// Does: Scores each airline in each hub from what this device recorded.
// Domain: TrustProfile, TrustTier
// Interactions: I-23

import Foundation
import Model

// Build 32: the Trust Engine. Computes each provider's standing per Hub from what this device knows: its
// journeys, their event logs and the Passport's Stamps. Tiers only, always with the flight count.
// Later the same scoring reads the co-signed flight summaries that arrive through Jet-Stream (planned), so
// a member's record covers every Captain, not just this one.
//
// Signals per component (spec: Trust Engine):
//  Credibility      completed legs, outcomes verified by a Stamp, experience; "unclear purpose" rejections count against
//  Reliability      on-time landings, legs completed vs abandoned, authority granted vs rejected
//                   (build 44: a Captain's cancellation, a leg still ahead or under way, and a "resource conflict"
//                   rejection count toward nothing)
//  Intimacy         distinct journeys and Captains served
//  Self-Orientation "no interest" rejections, abandonment (pilot cancellations, after the grace rules); lower is better
// Overall = (Credibility + Reliability + Intimacy) / 3, reduced by Self-Orientation above its neutral start.

/// The scoring rules.
public enum TrustEngine {
    /// One journey as the engine sees it.
    public struct Source {
        public var journey: Journey
        public var events: [Event]
        public init(journey: Journey, events: [Event]) { self.journey = journey; self.events = events }
    }

    /// Abandonment grace: in a member's first 90 days, 5 pilot cancellations a month don't count (no pool);
    /// counted over a rolling 12 months.
    public static let graceDays = 90
    public static let gracePerMonth = 5
    public static let windowMonths = 12

    /// Every airline's tier in every hub, with its flight count.
    /// Interaction I-23: Score an airline's trust.
    public static func profiles(sources: [Source], stamps: [PassportStamp] = [], now: Date = Date(),
                                calendar: Calendar = .current) -> [TrustProfile] {
        /// The counts behind one airline's score.
        struct Tally {
            var name = ""
            var completed = 0, onTime = 0, verified = 0
            var granted = 0, rejected = 0, unclear = 0, noInterest = 0
            var journeys = Set<String>(), captains = Set<String>()
            var abandonDates: [Date] = []
            var firstFlight: Date?
        }
        var tallies: [String: Tally] = [:]   // key: airlineId@hubId
        let stampedLegs = Set(stamps.compactMap { s in s.ref.flatMap { r in r.boardingPassId.map { "\(r.journeyId)/\($0)" } } })

        for source in sources {
            let j = source.journey
            let hub = j.hubId ?? "default"
            let captain = j.members.first { $0.role == .captain }?.displayName ?? "Captain"
            for bp in j.boardingPasses where bp.kind == .flight {
                guard let airlineId = bp.airlineId, let airline = j.airline(airlineId) else { continue }
                let key = "\(airlineId)@\(hub)"
                var t = tallies[key] ?? Tally()
                t.name = airline.displayName
                t.journeys.insert(j.id)
                t.captains.insert(captain)
                if let d = bp.departedAt { t.firstFlight = min(t.firstFlight ?? d, d) }
                if bp.status == .landed || bp.status == .closed {
                    t.completed += 1
                    if let landed = bp.landedAt, let planned = bp.originalEta, landed <= planned.addingTimeInterval(86_400) { t.onTime += 1 }
                    if stampedLegs.contains("\(j.id)/\(bp.id)") { t.verified += 1 }
                }
                for a in bp.authority ?? [] where a.requestedBy == airline.displayName || a.requestedByAgent {
                    switch a.state {
                    case .granted: t.granted += 1
                    case .rejected where a.reason == .resourceConflict:
                        break   // no time or money: nothing against the provider
                    case .rejected:
                        t.rejected += 1
                        if a.reason == .unclearPurpose { t.unclear += 1 }
                        if a.reason == .noInterest { t.noInterest += 1 }
                    default: break
                    }
                }
                // Abandonment: the leg was cancelled by its crew (not the Captain).
                if bp.status == .cancelled,
                   let e = source.events.last(where: { $0.boardingPassId == bp.id && $0.payload["to"] == FlightStatus.cancelled.rawValue }),
                   e.actor.kind == .crew {
                    t.abandonDates.append(e.reportedAt)
                }
                tallies[key] = t
            }
        }

        return tallies.map { key, t in
            let hub = String(key.split(separator: "@", maxSplits: 1).last ?? "")
            let airlineId = String(key.split(separator: "@", maxSplits: 1).first ?? "")
            let abandoned = countedAbandonments(t.abandonDates, firstFlight: t.firstFlight, now: now, calendar: calendar)
            /// A share between 0 and 1, or a neutral value when there is nothing to count.
            func ratio(_ a: Int, _ b: Int, neutral: Double = 0.5) -> Double { b == 0 ? neutral : Double(a) / Double(b) }
            let completion = ratio(t.completed, t.completed + abandoned)
            let credibility = clamp(0.5 * completion + 0.3 * ratio(t.verified, t.completed, neutral: 0.3)
                                    + 0.2 * min(Double(t.completed) / 20, 1) - 0.15 * Double(t.unclear))
            let reliability = clamp(0.5 * ratio(t.onTime, t.completed) + 0.3 * completion
                                    + 0.2 * ratio(t.granted, t.granted + t.rejected))
            let intimacy = clamp(0.6 * min(Double(t.journeys.count) / 5, 1) + 0.4 * min(Double(t.captains.count) / 3, 1))
            // Lower is better; starts neutral so a new member's score can't explode.
            let selfOrientation = clamp(0.2 + 0.2 * Double(t.noInterest) + 0.25 * Double(abandoned))
            let overall = clamp((credibility + reliability + intimacy) / 3 - 0.5 * max(selfOrientation - 0.2, 0))
            let flights = t.completed
            return TrustProfile(subjectId: airlineId, subjectName: t.name, hubId: hub, flights: flights,
                                credibility: .tier(score: credibility, flights: flights),
                                reliability: .tier(score: reliability, flights: flights),
                                intimacy: .tier(score: intimacy, flights: flights),
                                selfOrientation: .tier(score: 1 - selfOrientation, flights: flights),
                                overall: .tier(score: overall, flights: flights),
                                abandonments: abandoned)
        }
        .sorted { ($0.hubId, $0.subjectName) < ($1.hubId, $1.subjectName) }
    }

    /// Applies the grace rules: within the last 12 months; during the first 90 days the first 5 in each
    /// calendar month are free (no pool: unused allowance doesn't carry over).
    public static func countedAbandonments(_ dates: [Date], firstFlight: Date?, now: Date, calendar: Calendar = .current) -> Int {
        guard let windowStart = calendar.date(byAdding: .month, value: -windowMonths, to: now) else { return 0 }
        let graceEnd = firstFlight.flatMap { calendar.date(byAdding: .day, value: graceDays, to: $0) } ?? .distantPast
        var perMonth: [String: Int] = [:]
        var counted = 0
        for d in dates.sorted() where d >= windowStart && d <= now {
            if d < graceEnd {
                let c = calendar.dateComponents([.year, .month], from: d)
                let k = "\(c.year ?? 0)-\(c.month ?? 0)"
                perMonth[k, default: 0] += 1
                if perMonth[k]! > gracePerMonth { counted += 1 }
            } else {
                counted += 1
            }
        }
        return counted
    }

    private static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
}

public extension FlightTower {
    /// This journey as a Trust Engine source.
    var trustSource: TrustEngine.Source { TrustEngine.Source(journey: journey, events: state.log.events) }
}
