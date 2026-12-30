// Map
// Does: The rules an Engine carries for Forms, Stamps, Badges and Credentials.
// Domain: PassportRules, FormRule, StampRule, BadgeRule, CredentialRule
// Interactions: I-13, I-16

import Foundation

// Passport rules belong to Engines, never to the Passport. An Engine reads the journey's YAML and its
// own rules, then asks the Passport for a Form (one-step verification), and awards Badges and Credential
// levels from the Stamps the Passport holds. Since build 9 an Engine never places a Stamp: a `stamps`
// rule or a script's stamp request becomes a pre-filled Form, and only the person's yes creates the Stamp.
//
// Rules are YAML, so enterprise customers can update them without a new app build:
//
//   passport:
//     forms:
//       - id: hcs.ah-session
//         title: Anti-Hustle workshop session
//         prompt: Did you attend the live workshop session on Zoom?
//         stamp: hcs.ah-session
//         when: { event: flightDeparted, flight: FL-AH }
//     stamps:
//       - id: hcs.focus-chosen
//         title: Focus area chosen
//         when: { event: flightLanded, step: Choose focus area }
//     badges:
//       - id: hcs.anti-hustle-practitioner
//         title: Anti-Hustle Practitioner
//         requires: [hcs.ah-session, hcs.ah-practice]
//     credentials:
//       - id: hcs.business-accelerator
//         title: Business Accelerator
//         levels:
//           - { level: 1, title: Bronze, badges: 1 }
//           - { level: 2, title: Silver, badges: 2 }
//
// A script can also ask for a Form (or ask the person to confirm a stamp) by returning `{ passport: { form: "<form id>" } }`
// or `{ passport: { stamp: "<stamp id>", title: "<stamp title>" } }`.

/// What happened in the journey. Engines check the journey as it is now, so a rule fires on the first
/// check after it becomes true; the Passport ignores repeats.
public enum PassportEvent: String, Codable, CaseIterable, Sendable {
    case flightDeparted, flightLanded, deliverableFiled, journeyArrived
}

/// When a rule applies: which event, on which flight or step.
public struct PassportWhen: Codable, Hashable, Sendable {
    public var event: PassportEvent
    /// Only boarding passes of this flight id (e.g. FL-AH).
    public var flight: String?
    /// Only boarding passes with this title (for Customs steps, which have no flight id).
    public var step: String?
    public init(event: PassportEvent, flight: String? = nil, step: String? = nil) {
        self.event = event; self.flight = flight; self.step = step
    }
}

/// When to ask for a Form, and what it contains.
public struct FormRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var prompt: String?
    /// The Stamp placed when the person verifies.
    public var stamp: String
    public var stampTitle: String?
    /// nil: only a script asks for this Form.
    public var when: PassportWhen?
    /// Media to open or play before answering (build 14).
    public var media: FormMedia?
    /// Quiz questions; the Engine holds the answer key (build 14).
    public var questions: [FormQuestion]?
    /// A graded quiz (build 19): bank with answers, ask count, pass mark, retry style. Lives only in the
    /// Engine's rules; the Form shows drawn questions without answers.
    public var quiz: QuizSpec?
    /// Build 26: ask the person to confirm they arrived here (geofence).
    public var arrival: ArrivalSpec?
    /// Build 31: not a Form but an authority request this human role answers (a built flight's
    /// Request authorization tile). The app raises it on the leg instead of asking the Passport.
    public var authorizer: String?
    public init(id: String, title: String, prompt: String? = nil, stamp: String, stampTitle: String? = nil,
                when: PassportWhen? = nil, media: FormMedia? = nil, questions: [FormQuestion]? = nil,
                quiz: QuizSpec? = nil, arrival: ArrivalSpec? = nil) {
        self.id = id; self.title = title; self.prompt = prompt; self.stamp = stamp
        self.stampTitle = stampTitle; self.when = when; self.media = media; self.questions = questions
        self.quiz = quiz; self.arrival = arrival
    }
}

/// An action the journey itself shows happened. The Passport asks the person to confirm it (pre-filled
/// Form); the Stamp exists only after their yes.
public struct StampRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var when: PassportWhen
    public init(id: String, title: String, when: PassportWhen) { self.id = id; self.title = title; self.when = when }
}

/// Which Stamps earn a Badge.
public struct BadgeRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String?
    /// Stamp ids that must all be in the Passport.
    public var requires: [String]
    public init(id: String, title: String, summary: String? = nil, requires: [String]) {
        self.id = id; self.title = title; self.summary = summary; self.requires = requires
    }
}

/// How many Badges reach a level.
public struct CredentialLevel: Codable, Hashable, Sendable {
    public var level: Int
    public var title: String
    /// Badges needed to reach this level.
    public var badges: Int
    public init(level: Int, title: String, badges: Int) { self.level = level; self.title = title; self.badges = badges }
}

/// A Credential and its levels.
public struct CredentialRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// Badge ids that count. nil: every badge this Engine defines.
    public var badges: [String]?
    public var levels: [CredentialLevel]
    public init(id: String, title: String, badges: [String]? = nil, levels: [CredentialLevel]) {
        self.id = id; self.title = title; self.badges = badges; self.levels = levels
    }
}

/// All of one Engine's Passport rules.
public struct PassportRules: Codable, Hashable, Sendable {
    public var forms: [FormRule]?
    public var stamps: [StampRule]?
    public var badges: [BadgeRule]?
    public var credentials: [CredentialRule]?
    public init(forms: [FormRule]? = nil, stamps: [StampRule]? = nil, badges: [BadgeRule]? = nil,
                credentials: [CredentialRule]? = nil) {
        self.forms = forms; self.stamps = stamps; self.badges = badges; self.credentials = credentials
    }
    /// A Form rule, by id.
    public func form(_ id: String) -> FormRule? { forms?.first { $0.id == id } }
}
