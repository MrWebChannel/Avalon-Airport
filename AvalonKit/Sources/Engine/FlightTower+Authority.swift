// Map
// Does: Asking for permission on a leg, and answering. Only a human answers.
// Domain: FlightTower, AuthorityRequest
// Interactions: I-20, I-21

import Foundation
import Model

// Build 31: the authority track on the FlightTower. Requests live on the leg they unlock
// (`BoardingPass.authority`). Initiated → Requested → Granted | Rejected | Expired.
// Any verified entity may start and send one; only a human committer (Captain or Co-Captain) answers;
// the tower expires unanswered requests on its schedule. Every step is an Event.

public extension FlightTower {
    /// Starts a request on a leg (state Initiated). Anyone may: a member, a crew member, or an agent.
    /// Interaction I-20: Ask a human for permission.
    @discardableResult
    func initiateAuthority(on boardingPassId: String, title: String, prompt: String? = nil,
                           unlocks: (MotionState, MotionState)? = nil, requestedBy: String, byAgent: Bool = false,
                           answerer: String = "Captain", ruleId: String? = nil) throws -> AuthorityRequest {
        guard let i = index(of: boardingPassId) else { throw TowerError.notFound("No boarding pass \(boardingPassId)") }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TowerError.invalid("Say what the request is for") }
        let now = clock()
        var request = AuthorityRequest(id: Ids.make("AR"), title: trimmed, prompt: prompt, unlocksFrom: unlocks?.0,
                                       unlocksTo: unlocks?.1, requestedBy: requestedBy, requestedByAgent: byAgent,
                                       answerer: answerer, initiatedAt: now, ruleId: ruleId)
        request.state = .initiated
        state.journey.boardingPasses[i].authority = (state.journey.boardingPasses[i].authority ?? []) + [request]
        log(.authorityInitiated, actor: EventActor(kind: byAgent ? .crew : .member, id: requestedBy),
            boardingPassId: boardingPassId, reportedAt: now,
            payload: ["authorityId": request.id, "title": trimmed, "answerer": answerer])
        return request
    }

    /// Sends an initiated request to the human who answers (state Requested), with a deadline.
    /// Interaction I-20: Ask a human for permission.
    func sendAuthority(_ id: String, expiresInDays days: Int = AuthorityRequest.defaultDaysToAnswer) throws {
        let (b, r) = try locateAuthority(id)
        guard state.journey.boardingPasses[b].authority?[r].state == .initiated else {
            throw TowerError.invalid("Only a request that hasn't been sent can be sent")
        }
        let now = clock()
        state.journey.boardingPasses[b].authority?[r].state = .requested
        state.journey.boardingPasses[b].authority?[r].requestedAt = now
        state.journey.boardingPasses[b].authority?[r].expiresAt = Calendar.current.date(byAdding: .day, value: max(days, 1), to: now)
        let request = state.journey.boardingPasses[b].authority![r]
        log(.authorityRequested, actor: EventActor(kind: request.requestedByAgent ? .crew : .member, id: request.requestedBy),
            boardingPassId: state.journey.boardingPasses[b].id, reportedAt: now,
            payload: ["authorityId": id, "expiresAt": request.expiresAt.map { Self.iso.string(from: $0) } ?? ""])
    }

    /// A human says yes. Only a Captain or Co-Captain.
    /// Interaction I-21: Answer a permission request.
    func grantAuthority(_ id: String, by memberId: String, note: String? = nil) throws {
        let member = try requireCommitter(memberId)
        let (b, r) = try locateAuthority(id)
        guard state.journey.boardingPasses[b].authority?[r].state == .requested else {
            throw TowerError.invalid("Only a request that is waiting for an answer can be granted")
        }
        try requireInTime(b, r)
        let now = clock()
        state.journey.boardingPasses[b].authority?[r].state = .granted
        state.journey.boardingPasses[b].authority?[r].answeredBy = member.displayName
        state.journey.boardingPasses[b].authority?[r].answeredAt = now
        state.journey.boardingPasses[b].authority?[r].note = note
        log(.authorityGranted, actor: EventActor(kind: .member, id: memberId),
            boardingPassId: state.journey.boardingPasses[b].id, reportedAt: now, payload: ["authorityId": id])
        checkArrival(now: now)
    }

    /// A human says no, with one of the three reasons. Only a Captain or Co-Captain.
    /// Interaction I-21: Answer a permission request.
    func rejectAuthority(_ id: String, reason: RejectionReason, note: String? = nil, by memberId: String) throws {
        let member = try requireCommitter(memberId)
        let (b, r) = try locateAuthority(id)
        guard state.journey.boardingPasses[b].authority?[r].state == .requested else {
            throw TowerError.invalid("Only a request that is waiting for an answer can be rejected")
        }
        try requireInTime(b, r)
        let now = clock()
        state.journey.boardingPasses[b].authority?[r].state = .rejected
        state.journey.boardingPasses[b].authority?[r].reason = reason
        state.journey.boardingPasses[b].authority?[r].note = note
        state.journey.boardingPasses[b].authority?[r].answeredBy = member.displayName
        state.journey.boardingPasses[b].authority?[r].answeredAt = now
        log(.authorityRejected, actor: EventActor(kind: .member, id: memberId),
            boardingPassId: state.journey.boardingPasses[b].id, reportedAt: now,
            payload: ["authorityId": id, "reason": reason.rawValue])
        checkArrival(now: now)
    }

    /// Refuses an answer after the deadline, and marks the request expired. The schedule does that too, but it may
    /// not have run since the deadline passed (build 41).
    private func requireInTime(_ b: Int, _ r: Int) throws {
        guard let deadline = state.journey.boardingPasses[b].authority?[r].expiresAt, deadline <= clock() else { return }
        expireAuthority()
        throw TowerError.invalid("The deadline has passed, so this request expired. Ask again if it's still needed.")
    }

    /// Drops a request that was never sent (Initiated). Sent requests stay in the record.
    func discardAuthority(_ id: String) throws {
        let (b, r) = try locateAuthority(id)
        guard state.journey.boardingPasses[b].authority?[r].state == .initiated else {
            throw TowerError.invalid("Only a request that hasn't been sent can be discarded")
        }
        state.journey.boardingPasses[b].authority?.remove(at: r)
        checkArrival(now: clock())
    }

    /// The Engine's rule: requests nobody answered by their deadline expire. Returns how many.
    /// Interaction I-21: Answer a permission request.
    @discardableResult
    func expireAuthority(now: Date? = nil) -> Int {
        let now = now ?? clock()
        var count = 0
        for b in state.journey.boardingPasses.indices {
            for r in (state.journey.boardingPasses[b].authority ?? []).indices {
                guard let req = state.journey.boardingPasses[b].authority?[r], req.state == .requested,
                      let deadline = req.expiresAt, deadline <= now else { continue }
                state.journey.boardingPasses[b].authority?[r].state = .expired
                log(.authorityExpired, actor: .tower, boardingPassId: state.journey.boardingPasses[b].id,
                    reportedAt: now, payload: ["authorityId": req.id])
                count += 1
            }
        }
        if count > 0 { checkArrival(now: now) }
        return count
    }

    /// Raises a built flight's Request authorization tile on its leg, once (initiated and sent at once,
    /// since the pilot set it up in the Flight Builder).
    @discardableResult
    func raiseAuthority(from request: PassportRequest) -> AuthorityRequest? {
        guard let answerer = request.authorizer, let bpId = request.ref?.boardingPassId, let i = index(of: bpId) else { return nil }
        if (state.journey.boardingPasses[i].authority ?? []).contains(where: { $0.ruleId == request.ruleId }) { return nil }
        let pilot = journey.airline(state.journey.boardingPasses[i].airlineId)?.displayName ?? "The pilot"
        guard let created = try? initiateAuthority(on: bpId, title: request.title, prompt: request.prompt,
                                                   unlocks: (.authorize, .execute), requestedBy: pilot,
                                                   answerer: answerer, ruleId: request.ruleId) else { return nil }
        try? sendAuthority(created.id)
        return journey.boardingPass(bpId)?.authority?.first { $0.id == created.id }
    }

    private func locateAuthority(_ id: String) throws -> (Int, Int) {
        for b in state.journey.boardingPasses.indices {
            if let r = state.journey.boardingPasses[b].authority?.firstIndex(where: { $0.id == id }) { return (b, r) }
        }
        throw TowerError.notFound("No authority request \(id)")
    }
}
