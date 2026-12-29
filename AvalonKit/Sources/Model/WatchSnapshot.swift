// Map
// Does: A small summary of journeys for the watch and the widgets.
// Domain: WatchSnapshot, WatchSignature
// Interactions: I-34, I-35

import Foundation

// Build 23: what the Apple Watch shows. The watch never runs Engines or holds the Tower, so the iPhone
// sends it this small, read-mostly snapshot (Watch Connectivity, once the watch app is paired with the
// iPhone app). Signing on the watch adds a WatchSignature that goes back to the iPhone, which records the
// Stamp in the Passport. Until pairing exists the watch shows `WatchSnapshot.sample`.

/// Everything the watch and widgets may show.
public struct WatchSnapshot: Codable, Sendable {
    public var captainName: String
    public var updatedAt: Date
    public var journeys: [WatchJourney]
    /// Forms waiting for the Captain's yes (pending only).
    public var forms: [PassportForm]

    public init(captainName: String, updatedAt: Date, journeys: [WatchJourney], forms: [PassportForm]) {
        self.captainName = captainName; self.updatedAt = updatedAt; self.journeys = journeys; self.forms = forms
    }

    /// Every waiting action across journeys, with the journey letter (A, B, C...) for the Orbit glance.
    public var allWaiting: [(letter: String, journeyIndex: Int, item: WatchWaiting)] {
        journeys.enumerated().flatMap { index, journey in
            journey.waiting.map { (letter: WatchSnapshot.letter(index), journeyIndex: index, item: $0) }
        }
    }

    /// A, B, C… for each journey.
    public static func letter(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return String(letters[index % letters.count])
    }
}

/// One journey, in brief.
public struct WatchJourney: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var destination: String
    public var completion: Double
    public var legsLeft: Int
    public var nextLeg: WatchLeg?
    public var waiting: [WatchWaiting]

    public init(id: String, title: String, destination: String, completion: Double, legsLeft: Int,
                nextLeg: WatchLeg?, waiting: [WatchWaiting]) {
        self.id = id; self.title = title; self.destination = destination; self.completion = completion
        self.legsLeft = legsLeft; self.nextLeg = nextLeg; self.waiting = waiting
    }
}

/// The next leg.
public struct WatchLeg: Codable, Hashable, Sendable {
    public var id: String
    public var code: String
    public var title: String
    public var operatedBy: String
    public var status: FlightStatus
    public var eta: Date?
    /// "Waiting on County recorder's office", when something holds it.
    public var holdingParty: String?

    public init(id: String, code: String, title: String, operatedBy: String, status: FlightStatus,
                eta: Date?, holdingParty: String? = nil) {
        self.id = id; self.code = code; self.title = title; self.operatedBy = operatedBy
        self.status = status; self.eta = eta; self.holdingParty = holdingParty
    }
}

/// One waiting action.
public struct WatchWaiting: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var code: String
    public var title: String
    public var who: String
    public var ring: BTS3Ring
    public var legsToLand: Int
    public var since: Date?

    public init(id: String, code: String, title: String, who: String, ring: BTS3Ring, legsToLand: Int, since: Date?) {
        self.id = id; self.code = code; self.title = title; self.who = who
        self.ring = ring; self.legsToLand = legsToLand; self.since = since
    }
}

/// A yes given on the watch, sent back to the iPhone to become a Stamp.
public struct WatchSignature: Codable, Hashable, Sendable {
    public var formId: String
    public var answers: [String: String]
    public var mediaPlayed: Bool
    public var signedAt: Date

    public init(formId: String, answers: [String: String], mediaPlayed: Bool, signedAt: Date) {
        self.formId = formId; self.answers = answers; self.mediaPlayed = mediaPlayed; self.signedAt = signedAt
    }
}

// MARK: - Building it on the iPhone

public extension WatchSnapshot {
    /// Builds the summary. No contacts, answers or budgets go in.
    static func make(captainName: String, journeys: [Journey], forms: [PassportForm], now: Date = Date()) -> WatchSnapshot {
        let items = journeys.map { journey -> WatchJourney in
            let waiting = journey.waitingActions()
            let open = journey.boardingPasses.filter { !$0.status.isTerminal }
            let next = open.first.map { bp in
                WatchLeg(id: bp.id, code: bp.code, title: bp.title,
                         operatedBy: bp.kind == .customs ? captainName : (journey.airline(bp.airlineId)?.displayName ?? "Unassigned"),
                         status: bp.status, eta: bp.eta,
                         holdingParty: waiting.first { $0.boardingPassId == bp.id }.map { "Waiting on \($0.who)" })
            }
            return WatchJourney(
                id: journey.id, title: journey.title, destination: journey.destination.title,
                completion: journey.completion, legsLeft: open.count, nextLeg: next,
                waiting: waiting.map { WatchWaiting(id: $0.id, code: $0.code, title: $0.title, who: $0.who,
                                                    ring: $0.ring, legsToLand: $0.legsToLand, since: $0.since) })
        }
        return WatchSnapshot(captainName: captainName, updatedAt: now, journeys: items,
                             forms: forms.filter { $0.status == .pending })
    }
}

// MARK: - Sample (until the watch is paired with the iPhone app)

public extension WatchSnapshot {
    /// Mirrors the iPhone demo journeys. All firms, people and places are fictional.
    static func sample(now: Date = Date()) -> WatchSnapshot {
        /// A date some days from now, for the sample.
        func day(_ d: Int) -> Date { Calendar.current.date(byAdding: .day, value: d, to: now) ?? now }
        let journeys = [
            WatchJourney(id: "J-PE", title: "Protected Estate", destination: "Estate plan signed and filed",
                         completion: 0.4, legsLeft: 3,
                         nextLeg: WatchLeg(id: "BP-PE-2", code: "PE-2", title: "Record the trust deed",
                                           operatedBy: "Harbor Estate Law", status: .delayed, eta: day(5),
                                           holdingParty: "Waiting on County recorder's office"),
                         waiting: [WatchWaiting(id: "BP-PE-2", code: "PE-2", title: "Record the trust deed",
                                                who: "County recorder's office", ring: .outer, legsToLand: 3, since: day(-6))]),
            WatchJourney(id: "J-EXP", title: "Explore SoCal", destination: "Three days on the coast",
                         completion: 0.33, legsLeft: 2,
                         nextLeg: WatchLeg(id: "BP-EXP-2", code: "EX-2", title: "Coastal walking tour",
                                           operatedBy: "Pacific Trails", status: .inFlight, eta: day(1)),
                         waiting: [WatchWaiting(id: "BP-EXP-2", code: "EX-2", title: "Coastal walking tour",
                                                who: "Pacific Trails", ring: .middle, legsToLand: 2, since: day(-1)),
                                   WatchWaiting(id: "BP-EXP-3", code: "EX-3", title: "Kayak the harbor",
                                                who: "Harbor kayak rental", ring: .outer, legsToLand: 1, since: day(-2))]),
            WatchJourney(id: "J-HHC", title: "Heart Health Check", destination: "Results reviewed with your doctor",
                         completion: 0.25, legsLeft: 3,
                         nextLeg: WatchLeg(id: "BP-HHC-2", code: "HH-2", title: "Insurance pre-approval",
                                           operatedBy: "Westside Cardiology", status: .holding, eta: day(4),
                                           holdingParty: "Waiting on Insurance pre-approval"),
                         waiting: [WatchWaiting(id: "BP-HHC-2", code: "HH-2", title: "Insurance pre-approval",
                                                who: "Insurance pre-approval", ring: .outer, legsToLand: 3, since: day(-4)),
                                   WatchWaiting(id: "BP-HHC-4", code: "HH-4", title: "Book the follow-up",
                                                who: "Captain", ring: .inner, legsToLand: 1, since: day(-1))]),
            WatchJourney(id: "J-BAS", title: "Business Acceleration Sprint", destination: "Growth plan agreed",
                         completion: 0.25, legsLeft: 3,
                         nextLeg: WatchLeg(id: "BP-BAS-2", code: "BA-2", title: "Choose the focus market",
                                           operatedBy: "Captain", status: .scheduled, eta: day(2),
                                           holdingParty: "Waiting on Captain"),
                         waiting: [WatchWaiting(id: "BP-BAS-2", code: "BA-2", title: "Choose the focus market",
                                                who: "Captain", ring: .inner, legsToLand: 3, since: day(-2))]),
            WatchJourney(id: "J-AHL", title: "Learn Anti-Hustle", destination: "Course complete",
                         completion: 0.0, legsLeft: 4,
                         nextLeg: WatchLeg(id: "BP-AHL-1", code: "AH-1", title: "Session 1: Pragmatic persuasion",
                                           operatedBy: "HCS Studio · Coaching", status: .inFlight, eta: day(3),
                                           holdingParty: "Waiting on HCS Studio · Coaching"),
                         waiting: [WatchWaiting(id: "BP-AHL-1", code: "AH-1", title: "Session 1: Pragmatic persuasion",
                                                who: "HCS Studio · Coaching", ring: .middle, legsToLand: 4, since: day(-1))])
        ]
        let forms = [
            PassportForm(id: "PF-W-1", ruleId: "hcs.ah-session", engineId: "hcs-accelerator-passport",
                         title: "Session 1 done?", prompt: "Watch the short intro, answer one question, then confirm you finished Session 1.",
                         stampId: "hcs.ah-session", stampTitle: "Anti-Hustle session",
                         ref: PassportRef(journeyId: "J-AHL", journeyTitle: "Learn Anti-Hustle",
                                          boardingPassId: "BP-AHL-1", boardingPassCode: "AH-1"),
                         requestedAt: day(-1), status: .pending,
                         media: FormMedia(type: .preroll,
                                          url: "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/bipbop_4x3_variant.m3u8",
                                          require: .played, title: "Session 1 intro"),
                         questions: [FormQuestion(id: "q1", ask: "What comes first in pragmatic persuasion?",
                                                  choices: ["Listening", "Closing", "Discounting"])]),
            PassportForm(id: "PF-W-2", ruleId: "estate.review", engineId: "estate-passport",
                         title: "Reviewed the trust draft?", prompt: "Confirm you read the trust draft your attorney sent.",
                         stampId: "estate.review", stampTitle: "Trust draft reviewed",
                         ref: PassportRef(journeyId: "J-PE", journeyTitle: "Protected Estate",
                                          boardingPassId: "BP-PE-2", boardingPassCode: "PE-2"),
                         requestedAt: day(-3), status: .pending,
                         media: FormMedia(type: .lesson, url: "https://example.com/trust-draft", require: .opened,
                                          title: "Trust draft")),
            PassportForm(id: "PF-W-3", ruleId: "health.booked", engineId: "health-passport",
                         title: "Follow-up booked?", prompt: "Confirm you booked the follow-up visit.",
                         stampId: "health.booked", stampTitle: "Follow-up booked",
                         ref: PassportRef(journeyId: "J-HHC", journeyTitle: "Heart Health Check",
                                          boardingPassId: "BP-HHC-4", boardingPassCode: "HH-4"),
                         requestedAt: day(-1), status: .pending)
        ]
        return WatchSnapshot(captainName: "Captain", updatedAt: now, journeys: journeys, forms: forms)
    }
}
