// Map
// Does: Builds the five demo journeys, each stuck in a different way.
// Domain: Journey, BoardingPass
// Interactions: I-36

import Foundation
import Model

// Build 15: demo journeys so every view has something to show: legs flown, under way, delayed, and waiting
// on the Captain, on an airline, or on an outside provider (all three BTS3 rings). Built from the shipped
// sample hubs; all firms, people and places are fictional.

/// Makes the demo journeys.
public enum DemoJourneys {
    /// One change to a boarding pass, `daysFromStart` relative to when the journey began.
    struct Leg {
        var index: Int
        var status: FlightStatus
        var waiting: (WaitingCause, String?)? = nil
        var etaSlipDays: Int = 0
        /// Build 31: an authority request on this leg: what's asked, who asked, its state, and days to answer.
        var authority: (title: String, by: String, state: AuthorityState, days: Int)? = nil
    }

    /// What one demo journey looks like.
    struct Plan {
        var templateId: String
        var title: String
        var startedDaysAgo: Int
        var legs: [Leg]
    }

    static let plans: [Plan] = [
        // Outside provider holds it up (outer ring), then the Captain's decision is next.
        Plan(templateId: "JT-PE", title: "Protected Estate", startedDaysAgo: 24, legs: [
            Leg(index: 0, status: .landed),
            Leg(index: 1, status: .delayed, waiting: (.external, "County recorder's office"), etaSlipDays: 6,
                authority: ("Pay the county recording fee", "Estate Law Firm", .requested, 1))
        ]),
        // A flight under way (middle ring) and the next one waiting on an outside rental (outer ring).
        Plan(templateId: "JT-EXP", title: "Explore SoCal", startedDaysAgo: 10, legs: [
            Leg(index: 0, status: .landed),
            Leg(index: 1, status: .inFlight),
            Leg(index: 2, status: .scheduled, waiting: (.external, "Harbor kayak rental"))
        ]),
        // Waiting on the insurer (outer) and on the passenger to book (inner).
        Plan(templateId: "JT-HHC", title: "Heart Health Check", startedDaysAgo: 18, legs: [
            Leg(index: 0, status: .landed, authority: ("Share last year's lab results", "Seabright Primary Care", .granted, 3)),
            Leg(index: 1, status: .holding, waiting: (.external, "Insurance pre-approval"), etaSlipDays: 4),
            Leg(index: 3, status: .scheduled, waiting: (.passenger, nil))
        ]),
        // The Captain's decision step is open (inner ring).
        Plan(templateId: "JT-BAS", title: "Business Transformation Sprint", startedDaysAgo: 12, legs: [
            Leg(index: 0, status: .landed)
        ]),
        // A course under way, waiting on the airline to grade (middle ring).
        Plan(templateId: "JT-AHL", title: "Learn Anti-Hustle", startedDaysAgo: 6, legs: [
            Leg(index: 0, status: .inFlight, waiting: (.airline, nil))
        ])
    ]

    /// Builds the demo journeys. Templates missing from `packages` are skipped.
    public static func make(captainName: String, packages: [HubPackage] = SampleCatalog.packages,
                            services: GroundServices = .inMemory(), now: Date = Date()) -> [FlightTower] {
        var towers: [FlightTower] = []
        for plan in plans {
            guard let package = packages.first(where: { $0.journeyTemplates.contains { $0.id == plan.templateId } }),
                  let template = package.journeyTemplates.first(where: { $0.id == plan.templateId }) else { continue }
            let start = Calendar.current.date(byAdding: .day, value: -plan.startedDaysAgo, to: now) ?? now
            let captain = TowerMember(id: "M-CAP", displayName: captainName, role: .captain)
            let tower = FlightTower.create(from: template, in: package, title: plan.title, captain: captain,
                                           start: start, services: services)
            apply(plan, to: tower, start: start, now: now)
            towers.append(tower)
        }
        return towers
    }

    /// Moves a new journey to the state its plan describes.
    static func apply(_ plan: Plan, to tower: FlightTower, start: Date, now: Date) {
        var journey = tower.state.journey
        var cursor = start
        for leg in plan.legs where journey.boardingPasses.indices.contains(leg.index) {
            var bp = journey.boardingPasses[leg.index]
            let planned = bp.originalEta ?? now
            switch leg.status {
            case .landed, .closed:
                bp.departedAt = cursor
                bp.landedAt = min(planned, now)
                bp.lastContactAt = bp.landedAt
                cursor = bp.landedAt ?? cursor
            case .inFlight, .departed, .boarding, .holding, .delayed:
                bp.departedAt = min(cursor, now)
                bp.lastContactAt = now.addingTimeInterval(-86_400)
            default:
                break
            }
            bp.status = leg.status
            if leg.etaSlipDays > 0 {
                bp.eta = Calendar.current.date(byAdding: .day, value: leg.etaSlipDays, to: planned)
            }
            if let waiting = leg.waiting {
                let cause = waiting.0
                let since = Calendar.current.date(byAdding: .day, value: -2, to: now) ?? now
                var who: String? = waiting.1
                if who == nil && cause == .passenger { who = "M-CAP" }
                if who == nil && cause == .airline { who = bp.airlineId }
                bp.waitingOn = WaitingOn(kind: cause, ref: who, since: since)
            }
            if let a = leg.authority {
                let asked = Calendar.current.date(byAdding: .hour, value: -4, to: now) ?? now
                var request = AuthorityRequest(id: "AR-DEMO-\(plan.templateId)-\(leg.index)", title: a.title,
                                               unlocksFrom: .authorize, unlocksTo: .execute, requestedBy: a.by,
                                               state: a.state, initiatedAt: asked,
                                               expiresAt: Calendar.current.date(byAdding: .day, value: a.days, to: asked))
                request.requestedAt = asked
                if a.state == .granted {
                    request.answeredBy = tower.captain?.displayName
                    request.answeredAt = Calendar.current.date(byAdding: .hour, value: 2, to: asked)
                }
                bp.authority = [request]
            }
            journey.boardingPasses[leg.index] = bp
        }
        journey.updatedAt = now
        tower.state.journey = journey
    }
}
