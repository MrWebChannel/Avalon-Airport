// Map
// Does: A flight while it is being built, and the Captain's reply to it.
// Domain: FlightDraft, DraftWaypoint, DraftAction, QuizSpec, QuizQuestion, FlightReply, RejectionReason
// Interactions: I-01, I-03, I-04

import Foundation

// Build 16: flights built in the Flight Builder. A Brigadier or Pilot builds a draft from Waypoints and
// Form actions (no YAML typing). In the MVP a draft stays on their device until they send it to a Captain;
// the Captain approves it into a Hub (the HCS hub for now).

/// The tiles in the Flight Builder. Each one is something delivered.
public enum DraftActionKind: String, Codable, CaseIterable, Sendable {
    case ask, media, document, answers, quiz, authorize, verify, arrive

    public var name: String {
        switch self {
        case .ask: return "Ask questions"
        case .media: return "Watch media"
        case .document: return "Review document"
        case .answers: return "Collect answers"
        case .quiz: return "Quiz"
        case .authorize: return "Request authorization"
        case .verify: return "Verify (stamp)"
        case .arrive: return "Arrive (location)"
        }
    }
    /// What it leaves behind once done.
    public var deliverableName: String {
        switch self {
        case .ask: return "Questions answered"
        case .media: return "Media watched"
        case .document: return "Document reviewed"
        case .answers: return "Answers collected"
        case .quiz: return "Quiz passed"
        case .authorize: return "Authorization given"
        case .verify: return "Verified"
        case .arrive: return "Arrival verified"
        }
    }
}

/// What a second attempt at a quiz looks like.
public enum QuizRetry: String, Codable, CaseIterable, Sendable {
    /// Draw other questions from the bank; reshuffles when the bank runs out.
    case newQuestions
    /// Ask the same questions in a different order.
    case reshuffle
}

/// One quiz question with its answer. In a published flight the answer key lives in the Engine file,
/// never in what the traveler's Form shows.
public struct QuizQuestion: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var ask: String
    public var choices: [String]
    public var correct: Int

    public init(id: String = UUID().uuidString, ask: String = "", choices: [String] = ["", "", ""], correct: Int = 0) {
        self.id = id; self.ask = ask; self.choices = choices; self.correct = correct
    }
}

/// Quiz rules (decided 2026-12-07): a fail blocks the flight; each retry draws new questions or reshuffles;
/// after `notifyAfterFails` fails the pilot or quiz creator is notified. The pilot may then reset attempts,
/// edit the quiz, or ask the Captain to grant "mark passed".
public struct QuizSpec: Codable, Hashable, Sendable {
    public var bank: [QuizQuestion]
    public var askCount: Int
    public var passCount: Int
    public var retry: QuizRetry
    public var notifyAfterFails: Int

    public init(bank: [QuizQuestion] = [QuizQuestion()], askCount: Int = 1, passCount: Int = 1,
                retry: QuizRetry = .newQuestions, notifyAfterFails: Int = 3) {
        self.bank = bank; self.askCount = askCount; self.passCount = passCount
        self.retry = retry; self.notifyAfterFails = notifyAfterFails
    }
}

/// One tile on a waypoint, with its details.
public struct DraftAction: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: DraftActionKind
    /// Ask questions / Collect answers / Verify: the prompt or stamp title. Request authorization: what is asked.
    public var prompt: String?
    public var media: FormMedia?
    public var documentURL: String?
    public var quiz: QuizSpec?
    /// Request authorization: who must answer (a human role).
    public var authorizer: String?
    /// Arrive (build 26): the place, how close counts, and the time window around the appointment.
    public var arrival: ArrivalSpec?

    public init(id: String = UUID().uuidString, kind: DraftActionKind, prompt: String? = nil, media: FormMedia? = nil,
                documentURL: String? = nil, quiz: QuizSpec? = nil, authorizer: String? = nil) {
        self.id = id; self.kind = kind; self.prompt = prompt; self.media = media
        self.documentURL = documentURL; self.quiz = quiz; self.authorizer = authorizer
    }

    /// A new action with sensible starting values for its kind.
    public static func new(_ kind: DraftActionKind) -> DraftAction {
        switch kind {
        case .media: return DraftAction(kind: kind, media: FormMedia(type: .video, url: "https://", require: .played))
        case .quiz: return DraftAction(kind: kind, quiz: QuizSpec())
        case .authorize: return DraftAction(kind: kind, prompt: "Approve the next step", authorizer: "Captain")
        case .arrive:
            var a = DraftAction(kind: kind)
            a.arrival = ArrivalSpec(address: "")
            return a
        default: return DraftAction(kind: kind)
        }
    }

    /// Something the builder should point out before the flight is sent.
    public var needsDetails: Bool {
        switch kind {
        case .ask, .answers, .verify: return (prompt ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        case .media: return (media?.url ?? "").count < 10
        case .document: return (documentURL ?? "").count < 10
        case .quiz: return quiz?.bank.contains { $0.ask.trimmingCharacters(in: .whitespaces).isEmpty } ?? true
        case .authorize: return false
        case .arrive: return !(arrival?.hasLocation ?? false)
        }
    }
}

/// One stage of a flight being built.
public struct DraftWaypoint: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var actions: [DraftAction]

    public init(id: String = UUID().uuidString, title: String = "", actions: [DraftAction] = []) {
        self.id = id; self.title = title; self.actions = actions
    }
}

/// Where a built flight is with the Captain.
public enum FlightDraftStatus: String, Codable, Sendable { case draft, sent, approved, rejected }

/// Why a Captain turned something down. Used for built flights (build 30 replies) and, from build 31,
/// authority requests. Each reason counts differently toward the Trust Engine (see the spec).
public enum RejectionReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case noInterest = "No interest"
    case resourceConflict = "Resource conflict"
    case unclearPurpose = "Unclear purpose"
    public var id: String { rawValue }

    /// What the reason tells the builder, in plain words.
    public var meaning: String {
        switch self {
        case .noInterest: return "This flight doesn't serve what the Captain needs right now."
        case .resourceConflict: return "The Captain doesn't have the time, money or capacity for it now. Nothing against the flight itself."
        case .unclearPurpose: return "The Captain couldn't tell what this flight is for or what it delivers."
        }
    }
}

/// Build 30: the Captain's answer to a flight a Pilot or Brigadier sent, sent back as a small YAML file
/// (`*.avreply.yaml`) the same way the flight came. Opening it on the builder's device marks the draft.
public struct FlightReply: Codable, Hashable, Sendable {
    /// The Captain's answer.
    public enum Decision: String, Codable, Sendable { case approved, rejected }
    public var schemaVersion: String = AvalonVersion.schema
    public var kind: String = "flightReply"
    public var draftId: String
    public var flightTitle: String
    public var decision: Decision
    public var reason: RejectionReason?
    public var note: String?
    public var answeredBy: String
    public var answeredAt: Date

    public init(draftId: String, flightTitle: String, decision: Decision, reason: RejectionReason? = nil,
                note: String? = nil, answeredBy: String, answeredAt: Date) {
        self.draftId = draftId; self.flightTitle = flightTitle; self.decision = decision; self.reason = reason
        self.note = note; self.answeredBy = answeredBy; self.answeredAt = answeredAt
    }
}

/// A flight someone is building. It becomes a Flight only when a Captain approves it.
public struct FlightDraft: Codable, Hashable, Identifiable, Sendable {
    public var schemaVersion: String = AvalonVersion.schema
    public var id: String
    public var title: String
    public var author: String
    public var airline: String?
    public var waypoints: [DraftWaypoint]
    public var status: FlightDraftStatus
    /// Build 30: the Captain's latest answer, once the reply file is opened here.
    public var reply: FlightReply?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, title: String = "New flight", author: String, airline: String? = nil,
                waypoints: [DraftWaypoint] = [], status: FlightDraftStatus = .draft, createdAt: Date, updatedAt: Date) {
        self.id = id; self.title = title; self.author = author; self.airline = airline; self.waypoints = waypoints
        self.status = status; self.createdAt = createdAt; self.updatedAt = updatedAt
    }

    public var actionCount: Int { waypoints.reduce(0) { $0 + $1.actions.count } }
    /// Build 24: a waypoint marks something delivered, not time passing, so each needs at least one
    /// action (every action kind is a deliverable). Empty waypoints block sending to a Captain.
    public var emptyWaypoints: [DraftWaypoint] { waypoints.filter { $0.actions.isEmpty } }
    public var openDetails: Int { waypoints.reduce(0) { $0 + $1.actions.filter(\.needsDetails).count } }
}
