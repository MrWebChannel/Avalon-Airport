// Map
// Does: The parts of a Passport: Forms, Stamps, Badges, Credentials and links.
// Domain: PassportForm, PassportStamp, PassportBadge, PassportCredential, ManifestLink, PassportRequest, StampBasis
// Interactions: I-13, I-14, I-16

import Foundation

// Passport: proof of actions completed in journeys, kept on the person's own device.
//
// Atlas is the history of journeys (timeline and outcomes). Passport verifies the actions inside them,
// including actions that happen outside Avalon and Jet-Stream: "I attended the Zoom call."
//
//   Forms        one-step verification: a question the person answers yes or no
//   Stamps       timed, hash-chained audit trail of finished actions
//   Badges       a collection of completed actions
//   Credentials  levels reached by completing badges
//   Manifest     links to content: personal, privately shared or public
//
// The Passport holds results only. It has no game rules or logic: Engines decide when to ask for a
// Form or award a Badge or Credential level (see PassportRules.swift); only a person creates a Stamp. Nothing in a
// Passport travels through Jet-Stream. Media stays on the device or where the person keeps it; the
// Manifest only links to it.

/// Whether a Form has been answered.
public enum PassportFormStatus: String, Codable, Sendable { case pending, verified, declined }

/// Who placed a Stamp. Since build 9 only `person`: a stamp exists only because a human said "I did this".
/// `engine` remains so passports saved by build 8 still load.
public enum StampSource: String, Codable, Sendable { case person, engine }

/// Build 44: what stands behind a Stamp. Shown with it, so a self-report never looks like more.
public enum StampBasis: String, Codable, Sendable {
    /// The person said so on their own.
    case selfReported
    /// The person said yes when asked.
    case confirmed
    /// The quiz was graded and passed.
    case quizPassed
    /// The phone noticed them arrive, and they confirmed.
    case arrived
    /// A Captain or Co-Captain approved it.
    case authorized

    public var label: String {
        switch self {
        case .selfReported: return "Reported by you"
        case .confirmed: return "Confirmed by you when asked"
        case .quizPassed: return "Quiz passed"
        case .arrived: return "Arrival noticed by your phone, confirmed by you"
        case .authorized: return "Approved by a Captain or Co-Captain"
        }
    }
}

/// Who the person means a link for.
public enum ManifestVisibility: String, Codable, CaseIterable, Sendable {
    case personal, shared, `public`
    public var label: String {
        switch self {
        case .personal: return "Personal"
        case .shared: return "Privately shared"
        case .public: return "Public"
        }
    }
}

/// Where in a journey an action happened. Display text only; no documents or contact details.
public struct PassportRef: Codable, Hashable, Sendable {
    public var journeyId: String
    public var journeyTitle: String
    public var boardingPassId: String?
    public var boardingPassCode: String?
    public var stepTitle: String?
    public init(journeyId: String, journeyTitle: String, boardingPassId: String? = nil,
                boardingPassCode: String? = nil, stepTitle: String? = nil) {
        self.journeyId = journeyId; self.journeyTitle = journeyTitle; self.boardingPassId = boardingPassId
        self.boardingPassCode = boardingPassCode; self.stepTitle = stepTitle
    }

    /// "AH-301 · Anti-Hustle Persuasion Workshop" or the journey title.
    public var label: String {
        if let code = boardingPassCode, let step = stepTitle { return "\(code) · \(step)" }
        return stepTitle ?? journeyTitle
    }
}

/// What an Engine asks of the Passport: show a Form, or (kind stamp) confirm an action the journey shows.
public struct PassportRequest: Hashable, Sendable {
    /// Whether a Form or a Stamp is asked for.
    public enum Kind: String, Codable, Sendable { case form, stamp }
    public var kind: Kind
    public var engineId: String
    /// The Form rule id (kind form) or the Stamp id (kind stamp).
    public var ruleId: String
    public var title: String
    public var prompt: String?
    /// The Stamp placed when the person verifies (kind form), or the Stamp to place (kind stamp).
    public var stampId: String
    public var stampTitle: String
    public var ref: PassportRef?
    public var media: FormMedia?
    public var questions: [FormQuestion]?
    /// Build 26: a place to arrive at.
    public var arrival: ArrivalSpec?
    /// Build 31: an authority request for this human role, not a Form (see FormRule.authorizer).
    public var authorizer: String?
    /// Build 44: this Form is a graded quiz, so only a pass can stamp it.
    public var isQuiz: Bool?

    public init(kind: Kind, engineId: String, ruleId: String, title: String, prompt: String? = nil,
                stampId: String, stampTitle: String, ref: PassportRef?,
                media: FormMedia? = nil, questions: [FormQuestion]? = nil, arrival: ArrivalSpec? = nil) {
        self.kind = kind; self.engineId = engineId; self.ruleId = ruleId; self.title = title; self.prompt = prompt
        self.stampId = stampId; self.stampTitle = stampTitle; self.ref = ref
        self.media = media; self.questions = questions; self.arrival = arrival
    }
}

/// A question waiting for the person's yes.
public struct PassportForm: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var engineId: String
    public var title: String
    public var prompt: String
    public var stampId: String
    public var stampTitle: String
    public var ref: PassportRef?
    public var requestedAt: Date
    public var status: PassportFormStatus
    public var answeredAt: Date?
    public var note: String?
    /// Build 14: media to open or play first, quiz questions, and the person's answers (question id → choice).
    public var media: FormMedia?
    public var questions: [FormQuestion]?
    public var answers: [String: String]?
    /// Build 19, graded quizzes: attempts used, question ids already asked, locked after too many fails
    /// (waiting on the pilot), and passed (by score, or "mark passed" granted by the Captain).
    public var quizAttempts: Int?
    public var quizUsedIds: [String]?
    public var quizLocked: Bool?
    public var quizPassed: Bool?
    /// Build 44: this Form needs a passed quiz; and whether the Captain granted the pass without a score.
    public var needsQuiz: Bool?
    public var quizGranted: Bool?
    /// Build 26, arrival Forms: the place, the appointment time the person set (the check is armed around
    /// it), and when the phone noticed them arrive (they still confirm; that yes is the Stamp).
    public var arrival: ArrivalSpec?
    public var appointmentAt: Date?
    public var arrivedAt: Date?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, ruleId: String, engineId: String, title: String, prompt: String, stampId: String, stampTitle: String, ref: PassportRef? = nil, requestedAt: Date, status: PassportFormStatus, answeredAt: Date? = nil, note: String? = nil, media: FormMedia? = nil, questions: [FormQuestion]? = nil, answers: [String: String]? = nil) {
        self.id = id; self.ruleId = ruleId; self.engineId = engineId; self.title = title; self.prompt = prompt; self.stampId = stampId; self.stampTitle = stampTitle; self.ref = ref; self.requestedAt = requestedAt; self.status = status; self.answeredAt = answeredAt; self.note = note
        self.media = media; self.questions = questions; self.answers = answers
    }
}

/// One finished action, with its time. Stamps are hash-chained like the tower's event log, so an edited
/// or missing stamp shows up in `Passport.verifyStamps()`.
public struct PassportStamp: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    /// The Stamp id from the Engine's rules, e.g. "hcs.ah-session".
    public var ruleId: String
    public var title: String
    public var engineId: String
    public var source: StampSource
    public var formId: String?
    public var ref: PassportRef?
    public var at: Date
    public var note: String?
    public var previousHash: String?
    public var hash: String
    /// Build 44: what stands behind it. Stamps from before have none.
    public var basis: StampBasis?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, ruleId: String, title: String, engineId: String, source: StampSource, formId: String? = nil, ref: PassportRef? = nil, at: Date, note: String? = nil, previousHash: String? = nil, hash: String) {
        self.id = id; self.ruleId = ruleId; self.title = title; self.engineId = engineId; self.source = source; self.formId = formId; self.ref = ref; self.at = at; self.note = note; self.previousHash = previousHash; self.hash = hash
    }
}

/// Earned when a set of Stamps is complete.
public struct PassportBadge: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var title: String
    public var summary: String?
    public var engineId: String
    /// The Stamps (record ids) that completed this badge.
    public var stampIds: [String]
    public var awardedAt: Date

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, ruleId: String, title: String, summary: String? = nil, engineId: String, stampIds: [String], awardedAt: Date) {
        self.id = id; self.ruleId = ruleId; self.title = title; self.summary = summary; self.engineId = engineId; self.stampIds = stampIds; self.awardedAt = awardedAt
    }
}

/// A level reached by completing badges. One record per credential; it moves up as levels are reached.
/// (Not the journey access `Credential` a Captain issues to crew.)
public struct PassportCredential: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var title: String
    public var engineId: String
    public var level: Int
    public var levelTitle: String
    public var maxLevel: Int
    public var badgeIds: [String]
    public var firstAwardedAt: Date
    public var awardedAt: Date

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, ruleId: String, title: String, engineId: String, level: Int, levelTitle: String, maxLevel: Int, badgeIds: [String], firstAwardedAt: Date, awardedAt: Date) {
        self.id = id; self.ruleId = ruleId; self.title = title; self.engineId = engineId; self.level = level; self.levelTitle = levelTitle; self.maxLevel = maxLevel; self.badgeIds = badgeIds; self.firstAwardedAt = firstAwardedAt; self.awardedAt = awardedAt
    }
}

/// A link to content: a web address, or a file kept on this device ("local:" + file name).
public struct ManifestLink: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var location: String
    public var visibility: ManifestVisibility
    /// A Stamp, Badge or Credential id this content belongs to (optional).
    public var attachedTo: String?
    public var addedAt: Date
    public var note: String?

    public var isLocalFile: Bool { location.hasPrefix(Self.localPrefix) }
    public var localFileName: String? { isLocalFile ? String(location.dropFirst(Self.localPrefix.count)) : nil }
    public static let localPrefix = "local:"

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, title: String, location: String, visibility: ManifestVisibility, attachedTo: String? = nil, addedAt: Date, note: String? = nil) {
        self.id = id; self.title = title; self.location = location; self.visibility = visibility; self.attachedTo = attachedTo; self.addedAt = addedAt; self.note = note
    }
}

/// Badges and credential levels an Engine awards. The Passport records them.
public struct PassportAwards: Hashable, Sendable {
    public var badges: [PassportBadge] = []
    public var credentials: [PassportCredential] = []
    public var isEmpty: Bool { badges.isEmpty && credentials.isEmpty }
    public init(badges: [PassportBadge] = [], credentials: [PassportCredential] = []) {
        self.badges = badges; self.credentials = credentials
    }
}
