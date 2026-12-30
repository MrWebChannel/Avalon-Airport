// Map
// Does: Works out who has to act next on every leg, using the BTS3 rings.
// Domain: WaitingAction, BTS3Ring
// Interactions: I-19

import Foundation

// Build 14: BTS3 (Backward Triple Spiral) rings for the Orbit view. Each waiting action sits on the ring of
// who has to act next. A journey can have several waiting actions in different rings at once.

/// Who acts next: inner is you, middle is the airlines, outer is everyone else.
public enum BTS3Ring: String, Codable, CaseIterable, Sendable {
    /// Captains, Co-Captains and Passengers.
    case inner
    /// Organizations and their people: crew and pilots of the Airlines.
    case middle
    /// Third-party providers that are not on the manifest or the boarding pass.
    case outer

    public var title: String {
        switch self {
        case .inner: return "Captains & passengers"
        case .middle: return "Orgs: crew & pilots"
        case .outer: return "Outside providers"
        }
    }
}

/// Something a journey is waiting for right now.
public struct WaitingAction: Identifiable, Hashable, Sendable {
    /// Build 28: journey + boarding pass. Boarding pass ids ("BP-2") repeat across journeys, so the id alone
    /// made different journeys' actions collide (duplicate rows and dots on the Orbit).
    public var id: String { authorityId.map { "\(journeyId)/\(boardingPassId)/\($0)" } ?? "\(journeyId)/\(boardingPassId)" }
    public var journeyId: String
    public var boardingPassId: String
    public var code: String
    public var title: String
    /// Who has to act, e.g. "Kole", "HCS Studio · Coaching", "Ocean View venue".
    public var who: String
    public var ring: BTS3Ring
    /// Open legs from this one to landing, counted backward from the destination.
    public var legsToLand: Int
    public var since: Date?
    /// Build 31: set when this wait is an authority request waiting for a human's answer.
    public var authorityId: String?

    public init(journeyId: String, boardingPassId: String, code: String, title: String, who: String,
                ring: BTS3Ring, legsToLand: Int, since: Date?, authorityId: String? = nil) {
        self.journeyId = journeyId; self.boardingPassId = boardingPassId; self.code = code; self.title = title
        self.who = who; self.ring = ring; self.legsToLand = legsToLand; self.since = since; self.authorityId = authorityId
    }
}

public extension Journey {
    /// Waiting actions: open legs that are held by someone (waitingOn), Captain decision steps, and flights
    /// already under way (the airline is acting). Scheduled legs that haven't started are "ahead", not waiting.
    func waitingActions() -> [WaitingAction] {
        let open = boardingPasses.filter { !$0.status.isTerminal }
        let underWay: Set<FlightStatus> = [.boarding, .departed, .inFlight, .holding, .delayed]
        let captainName = members.first { $0.role == .captain }?.displayName ?? "Captain"
        var out: [WaitingAction] = []
        for (k, bp) in open.enumerated() {
            let ring: BTS3Ring
            let who: String
            if let w = bp.waitingOn {
                switch w.kind {
                case .passenger:
                    ring = .inner; who = w.ref.flatMap { member($0)?.displayName } ?? captainName
                case .document:
                    ring = .inner; who = captainName
                case .airline:
                    ring = .middle; who = airline(w.ref ?? bp.airlineId)?.displayName ?? "The airline"
                case .flight:
                    let other = w.ref.flatMap { boardingPass($0) }
                    ring = .middle; who = airline(other?.airlineId)?.displayName ?? "Another flight"
                case .external:
                    ring = .outer; who = w.ref ?? "An outside provider"
                }
                out.append(WaitingAction(journeyId: id, boardingPassId: bp.id, code: bp.code, title: bp.title,
                                         who: who, ring: ring, legsToLand: open.count - k, since: w.since))
            } else if bp.kind == .customs {
                out.append(WaitingAction(journeyId: id, boardingPassId: bp.id, code: bp.code, title: bp.title,
                                         who: captainName, ring: .inner, legsToLand: open.count - k, since: nil))
            } else if underWay.contains(bp.status) {
                out.append(WaitingAction(journeyId: id, boardingPassId: bp.id, code: bp.code, title: bp.title,
                                         who: airline(bp.airlineId)?.displayName ?? "The airline", ring: .middle,
                                         legsToLand: open.count - k, since: bp.departedAt))
            }
            // Build 31: an authority request waiting for a human's answer is the Captain's move (inner ring).
            for request in (bp.authority ?? []) where request.state == .requested {
                let who = request.answerer == "Captain" ? captainName : request.answerer
                out.append(WaitingAction(journeyId: id, boardingPassId: bp.id, code: bp.code,
                                         title: "Authorize: \(request.title)", who: who, ring: .inner,
                                         legsToLand: open.count - k, since: request.requestedAt, authorityId: request.id))
            }
        }
        return out
    }
}
