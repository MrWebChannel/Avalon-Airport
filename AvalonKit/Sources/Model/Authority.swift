// Map
// Does: Requests for a human's permission, and what they unlock.
// Domain: AuthorityRequest, AuthorityState
// Interactions: I-20, I-21

import Foundation

// Build 31: the authority track (see "Authority and Trust" in spec/domain-model.md).
// An authority request asks a human for permission for a move on a leg. Anyone verified, a person or an
// agent, may start one; only a human (a Captain or Co-Captain) grants or rejects it; an Engine rule expires
// it when its deadline passes. Every change is an Event in the leg's journey log.

/// The life of an authority request.
public enum AuthorityState: String, Codable, CaseIterable, Sendable {
    /// Started (by a person or an agent) but not yet sent to the human who answers.
    case initiated
    /// Sent; waiting for the human who answers.
    case requested
    /// The human said yes.
    case granted
    /// The human said no, with a reason.
    case rejected
    /// Nobody answered before the deadline.
    case expired

    public var title: String { rawValue.capitalized }
    /// Still waiting on someone: the requester (initiated) or the answerer (requested).
    public var isOpen: Bool { self == .initiated || self == .requested }
}

/// The steps a flight moves through (the motion track). Authority requests name the move they unlock.
/// The motion track itself is still planned; for now it only labels what a request unlocks.
public enum MotionState: String, Codable, CaseIterable, Sendable {
    case initialize, recommend, authorize, execute, verify, close
    public var title: String { rawValue.capitalized }
}

/// One request for permission on a leg: what is asked, by whom, until when, and the answer.
public struct AuthorityRequest: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    /// What is being asked, e.g. "Kickoff: approve the filing fee".
    public var title: String
    public var prompt: String?
    /// The move it unlocks (from one motion state to the next), when known.
    public var unlocksFrom: MotionState?
    public var unlocksTo: MotionState?
    /// Who asked: a name, and whether a person or an agent.
    public var requestedBy: String
    public var requestedByAgent: Bool
    /// Who may answer: a human role ("Captain") until someone does.
    public var answerer: String
    public var state: AuthorityState
    public var reason: RejectionReason?
    public var note: String?
    /// The member who answered (granted or rejected).
    public var answeredBy: String?
    public var initiatedAt: Date
    public var requestedAt: Date?
    public var answeredAt: Date?
    public var expiresAt: Date?
    /// The Engine rule it came from (a built flight's Request authorization tile), so it's raised once.
    public var ruleId: String?

    public init(id: String, title: String, prompt: String? = nil, unlocksFrom: MotionState? = nil,
                unlocksTo: MotionState? = nil, requestedBy: String, requestedByAgent: Bool = false,
                answerer: String = "Captain", state: AuthorityState = .initiated, initiatedAt: Date,
                expiresAt: Date? = nil, ruleId: String? = nil) {
        self.id = id; self.title = title; self.prompt = prompt; self.unlocksFrom = unlocksFrom; self.unlocksTo = unlocksTo
        self.requestedBy = requestedBy; self.requestedByAgent = requestedByAgent; self.answerer = answerer
        self.state = state; self.initiatedAt = initiatedAt; self.expiresAt = expiresAt; self.ruleId = ruleId
    }

    /// Who may answer, in words. Build 41: a Captain and a Co-Captain can both answer, so the label says so.
    public var answererLabel: String { Self.label(for: answerer) }

    /// The words for a role that answers.
    public static func label(for answerer: String) -> String {
        ["captain", "co-captain"].contains(answerer.lowercased()) ? "Captain or Co-Captain"
            : "\(answerer), recorded by the Captain or Co-Captain"
    }

    /// "Authorize → Execute"
    public var unlocksLine: String? {
        guard let from = unlocksFrom, let to = unlocksTo else { return nil }
        return "\(from.title) → \(to.title)"
    }

    /// Requested and its deadline is within `hours` (or already passed but not yet expired by the Engine).
    public func expiresSoon(within hours: Double = 24, now: Date = Date()) -> Bool {
        guard state == .requested, let e = expiresAt else { return false }
        return e.timeIntervalSince(now) < hours * 3600
    }

    /// Default time to answer before a request expires.
    public static let defaultDaysToAnswer = 3
}

public extension Journey {
    /// Every authority request on every leg, with its leg.
    var authorityRequests: [(boardingPass: BoardingPass, request: AuthorityRequest)] {
        boardingPasses.flatMap { bp in (bp.authority ?? []).map { (bp, $0) } }
    }
}
