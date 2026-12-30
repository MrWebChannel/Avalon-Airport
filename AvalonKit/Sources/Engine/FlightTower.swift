// Map
// Does: The only place a journey can change. Everyone proposes; a Captain or Co-Captain decides; everything is recorded.
// Domain: FlightTower, Journey, BoardingPass, Proposal, Credential, StorageGrant, Deliverable, Event, EngineDescriptor
// Interactions: I-06, I-07, I-10, I-11, I-12, I-37, I-38, I-39, I-42

import Foundation
import Model
import YAML

/// Everything the FlightTower persists on the controller's device. Never written to a repository
/// and never included whole in a manifest.
public struct TowerState: Codable {
    public var journey: Journey
    public var controllerIds: [String]
    public var activeControllerId: String
    public var credentials: [Credential] = []
    public var storageGrants: [StorageGrant] = []
    public var proposals: [Proposal] = []
    public var findings: [Finding] = []
    public var actionRecords: [ActionRecord] = []
    public var connectors: [Connector] = []
    public var autoApproveRules: [AutoApproveRule] = [.delayRule]
    public var packageEngines: [EngineDescriptor] = []
    public var log = EventLog()
    /// Optional so towers saved before Build 2 still load.
    public var atlas: [AtlasEntry]? = nil
    /// Build 41: which files a provider may still reply to. Optional so older towers still load.
    public var replyKeys: [ReplyKey]? = nil
}

/// Governs one Journey. Only the FlightTower persists changes to Journey state.
/// Humans retain authority; agents and engines provide recommendations.
public final class FlightTower {
    public internal(set) var state: TowerState
    public let runner: EngineRunner
    public let groundCrew: GroundCrew
    /// Build 35: checks that a person confirmed the decisions that need one. Locked until the app sets it.
    public var human = HumanGate()
    public var clock: () -> Date
    /// Forms and Stamps engine scripts asked for since the last `passportRequests()` call. Not saved:
    /// the app moves them into the Passport right after each change.
    public private(set) var passportOutbox: [PassportRequest] = []

    public init(state: TowerState, runner: EngineRunner = EngineRunner(),
                services: GroundServices = .inMemory(), clock: @escaping () -> Date = Date.init) {
        self.state = state
        self.runner = runner
        self.groundCrew = GroundCrew(services: services)
        self.clock = clock
        for engine in state.packageEngines { runner.register(engine) }
    }

    // MARK: Read access

    public var journey: Journey { state.journey }
    public var events: [Event] { state.log.events }
    public var pendingProposals: [Proposal] { state.proposals.filter { $0.status == .pending } }
    /// The time, from a clock tests can set.
    public func now() -> Date { clock() }
    /// Someone's access, by id.
    public func credential(_ id: String) -> Credential? { state.credentials.first { $0.id == id } }
    /// What the Engines noticed on one leg.
    public func findings(for boardingPassId: String) -> [Finding] {
        state.findings.filter { $0.boardingPassId == boardingPassId }
    }
    /// Captains and Co-Captains.
    public var commitMemberIds: [String] { journey.members.filter { $0.role.canCommit }.map(\.id) }
    public var captain: TowerMember? { journey.members.first { $0.role == .captain } }
    public var atlasEntries: [AtlasEntry] { state.atlas ?? [] }
    public var loungeMessages: [LoungeMessage] { journey.lounge?.messages ?? [] }

    // MARK: Creating a journey from a package

    /// Approving and appending a HubPackage's JourneyTemplate creates the Journey, its BoardingPasses
    /// (one per step, each depending on the previous) and registers the package's engines.
    /// Interaction I-06: Start a journey.
    public static func create(from template: JourneyTemplate, in package: HubPackage, title: String? = nil,
                              captain: TowerMember, others: [TowerMember] = [], start: Date,
                              runner: EngineRunner = EngineRunner(), services: GroundServices = .inMemory(),
                              clock: @escaping () -> Date = Date.init) -> FlightTower {
        var passes: [BoardingPass] = []
        var cursor = start
        let initials = template.title.split(separator: " ").compactMap(\.first).prefix(2)
        let prefix = initials.count == 2 ? String(initials).uppercased() : "AV"
        for (index, step) in template.steps.enumerated() {
            let flight = step.flightId.flatMap { id in package.flights.first { $0.id == id } }
            let days = flight?.typicalDurationDays ?? step.durationDays ?? 3
            cursor = Calendar.current.date(byAdding: .day, value: days, to: cursor) ?? cursor
            let id = "BP-\(index + 1)"
            passes.append(BoardingPass(
                id: id, code: "\(prefix)-\((index + 1) * 100 + 1)",
                title: flight?.title ?? step.title ?? "Customs",
                kind: step.kind, flightId: flight?.id, airlineId: flight?.airlineId,
                status: .scheduled, originalEta: cursor, eta: cursor,
                departedAt: nil, landedAt: nil, lastContactAt: nil,
                dependsOn: passes.last.map { [$0.id] } ?? [],
                crewIds: [], waypoints: Self.waypoints(of: flight, boardingPassId: id), waitingOn: nil, deliverableIds: [],
                engineIds: flight?.engineIds ?? [],
                expectedDeliverables: flight?.defaultDeliverables ?? step.deliverables ?? []))
        }
        let members = [captain] + others
        let usedAirlines = Set(passes.compactMap(\.airlineId))
        let journey = Journey(
            id: Ids.make("J"), title: title ?? template.title, description: package.summary, status: .active,
            destination: Destination(id: Ids.make("D"), title: template.destinationTitle,
                                     successCriteria: template.successCriteria, status: .active, achievedAt: nil),
            hubId: package.hubId, templateId: template.id, members: members,
            airlines: package.airlines.filter { usedAirlines.contains($0.id) }, crew: [],
            boardingPasses: passes, deliverables: [], repositories: [],
            lounge: Lounge(memberIds: members.map(\.id), conciergeAccess: false, messages: []),
            createdAt: start, updatedAt: start)
        let controllers = members.filter { $0.role.canCommit }.map(\.id)
        var state = TowerState(journey: journey, controllerIds: controllers, activeControllerId: captain.id)
        state.packageEngines = package.engines
        let tower = FlightTower(state: state, runner: runner, services: services, clock: clock)
        tower.log(.journeyCreated, actor: EventActor(kind: .member, id: captain.id), reportedAt: start,
                  payload: ["title": journey.title, "package": package.id, "template": template.id])
        for bp in passes {
            tower.log(.boardingPassCreated, actor: .tower, boardingPassId: bp.id, reportedAt: start,
                      payload: ["code": bp.code, "title": bp.title, "kind": bp.kind.rawValue])
        }
        return tower
    }

    /// Build 25: a Flight's planned waypoints as the boarding pass's Waypoints. No due dates (the overdue
    /// check stays quiet until someone sets them).
    static func waypoints(of flight: Flight?, boardingPassId: String) -> [Waypoint] {
        (flight?.waypoints ?? []).enumerated().map { n, w in
            Waypoint(id: "\(boardingPassId)-W\(n + 1)", title: w.title, deliverables: w.deliverables)
        }
    }

    /// Build 24: fills in what each waypoint delivers for journeys started before the deliverables were
    /// copied onto the boarding passes. Only fills gaps; never changes a recorded list. Not logged: it
    /// restores template data, it is not a change to the journey.
    public func backfillExpectedDeliverables(from packages: [HubPackage]) {
        let templateId = journey.templateId
        let template: (HubPackage, JourneyTemplate)? = packages.compactMap { p in
            p.journeyTemplates.first { $0.id == templateId }.map { (p, $0) }
        }.first
        // Build 27: provider addresses for the Stops map.
        let allAirlines = packages.flatMap { $0.airlines }
        for i in state.journey.airlines.indices where state.journey.airlines[i].address == nil {
            // Build 28: a stored older copy of a hub may list the airline without an address; use any that has one.
            if let found = allAirlines.first(where: { $0.id == state.journey.airlines[i].id && $0.address != nil }), let address = found.address {
                state.journey.airlines[i].address = address
            }
        }
        for i in state.journey.boardingPasses.indices where state.journey.boardingPasses[i].expectedDeliverables == nil {
            let bp = state.journey.boardingPasses[i]
            if let id = bp.flightId, let flight = packages.flatMap(\.flights).first(where: { $0.id == id }) {
                state.journey.boardingPasses[i].expectedDeliverables = flight.defaultDeliverables
                if bp.waypoints.isEmpty {
                    state.journey.boardingPasses[i].waypoints = Self.waypoints(of: flight, boardingPassId: bp.id)
                }
            } else if let found = template, found.1.steps.indices.contains(i) {
                state.journey.boardingPasses[i].expectedDeliverables = found.1.steps[i].expectedDeliverables(in: found.0)
            }
        }
    }

    // MARK: Crew, credentials, connectors (Captain only)

    /// Refuses anyone who isn't a Captain or Co-Captain.
    func requireCommitter(_ memberId: String) throws -> TowerMember {
        guard let m = journey.member(memberId) else { throw TowerError.notFound("Unknown member \(memberId)") }
        guard m.role.canCommit else { throw TowerError.notAuthorized("Only a Captain or Co-Captain can do this") }
        return m
    }

    /// Adds a Pilot, Co-Pilot or Crew member to a boarding pass and issues their scoped credential.
    /// Interaction I-07: Add crew to a leg.
    @discardableResult
    public func addCrew(_ crew: CrewMember, to boardingPassId: String, by memberId: String,
                        permissions: [Permission] = [.read, .propose], proof: HumanProof? = nil) throws -> Credential {
        _ = try requireCommitter(memberId)
        guard let i = state.journey.boardingPasses.firstIndex(where: { $0.id == boardingPassId }) else {
            throw TowerError.notFound("No boarding pass \(boardingPassId)")
        }
        guard state.journey.boardingPasses[i].airlineId == crew.airlineId else {
            throw TowerError.invalid("\(crew.displayName) does not work for the airline operating this flight")
        }
        guard state.journey.airlines.contains(where: { $0.id == crew.airlineId }) else {
            throw TowerError.invalid("Airline \(crew.airlineId) is not on this journey")
        }
        try requireHuman(.addCrew(crew, to: boardingPassId, permissions: permissions, journey: journey, by: memberId), proof: proof)
        if journey.crewMember(crew.id) == nil { state.journey.crew.append(crew) }
        if !state.journey.boardingPasses[i].crewIds.contains(crew.id) {
            state.journey.boardingPasses[i].crewIds.append(crew.id)
        }
        let now = clock()
        return makeCredential(recipientId: crew.id, kind: .crew, permissions: permissions,
                              scope: [boardingPassId], issuedBy: memberId, now: now)
    }

    /// Adds someone on the client's side.
    public func addMember(_ member: TowerMember, by memberId: String) throws {
        _ = try requireCommitter(memberId)
        state.journey.members.append(member)
        state.journey.lounge?.memberIds.append(member.id)
        if member.role.canCommit { state.controllerIds.append(member.id) }
    }

    /// Issues access and records it.
    func makeCredential(recipientId: String, kind: RecipientKind, permissions: [Permission], scope: [String]?,
                        issuedBy: String, now: Date, expiresAt: Date? = nil) -> Credential {
        let cred = Credential(id: Ids.make("CR"), issuedBy: issuedBy, recipientId: recipientId, recipientKind: kind,
                              permissions: permissions, scopeBoardingPassIds: scope, keyCode: "",
                              expiresAt: expiresAt, status: .active)
        state.credentials.append(cred)
        log(.credentialIssued, actor: EventActor(kind: .member, id: issuedBy), reportedAt: now,
            payload: ["credentialId": cred.id, "recipient": recipientId,
                      "permissions": permissions.map(\.rawValue).joined(separator: ","),
                      "scope": scope?.joined(separator: ",") ?? "journey"])
        return cred
    }

    /// Takes someone's access away. Never waits for a confirmation.
    /// Interaction I-38: Take access away.
    public func revokeCredential(_ id: String, by memberId: String) throws {
        _ = try requireCommitter(memberId)
        guard revokeCredentialInternal(id, now: clock()) else { throw TowerError.notFound("No active credential \(id)") }
    }

    /// Ends access and every folder shared under it.
    func revokeCredentialInternal(_ id: String, now: Date) -> Bool {
        guard let i = state.credentials.firstIndex(where: { $0.id == id && $0.status == .active }) else { return false }
        state.credentials[i].status = .revoked
        log(.credentialRevoked, actor: .tower, reportedAt: now, payload: ["credentialId": id])
        for g in state.storageGrants where g.credentialId == id && g.status == .active {
            _ = revokeGrant(g.id, reason: "credential revoked", now: now)
        }
        state.replyKeys?.removeAll { $0.credentialId == id }
        // Build 41: what they sent before losing access can't be approved any more.
        for i in state.proposals.indices where state.proposals[i].status == .pending && state.proposals[i].credentialId == id {
            state.proposals[i].status = .blocked
            state.proposals[i].decidedBy = "tower"
            state.proposals[i].decidedAt = now
            state.proposals[i].decisionNote = "Their access was taken away before you decided"
            log(.proposalBlocked, actor: .tower, boardingPassId: state.proposals[i].boardingPassId, reportedAt: now,
                payload: ["proposalId": state.proposals[i].id, "reason": "access taken away"])
        }
        return true
    }

    /// Ends one shared folder. When the storage app can't be told to close it, the grant says so until the Captain
    /// confirms they removed it there (`confirmShareRemoved`).
    func revokeGrant(_ grantId: String, reason: String, now: Date, newStatus: CredentialStatus = .revoked) -> Bool {
        guard let i = state.storageGrants.firstIndex(where: { $0.id == grantId && $0.status == .active }) else { return false }
        let g = state.storageGrants[i]
        let repo = journey.repositories.first { $0.id == g.repositoryId }
        let closed = repo.map { (try? groundCrew.services.storage.revokeFolder(repository: $0, folder: g.folderPath, link: g.link)) ?? false } ?? false
        state.storageGrants[i].status = newStatus
        state.storageGrants[i].outsideShareOpen = !closed
        log(.storageRevoked, actor: .tower, boardingPassId: g.expiresOnLandingOf, reportedAt: now,
            payload: ["grantId": g.id, "reason": reason, "storageApp": closed ? "closed" : "Captain must remove the share"])
        return true
    }

    /// Ended grants whose folder may still be shared in the storage app.
    public var sharesToRemove: [StorageGrant] { state.storageGrants.filter(\.needsOutsideRemoval) }

    /// The Captain says they removed the share in their own storage app.
    /// Interaction I-39: Confirm a share is gone.
    public func confirmShareRemoved(_ grantId: String, by memberId: String) throws {
        _ = try requireCommitter(memberId)
        guard let i = state.storageGrants.firstIndex(where: { $0.id == grantId && $0.needsOutsideRemoval }) else {
            throw TowerError.notFound("No open share \(grantId)")
        }
        state.storageGrants[i].outsideShareOpen = false
        log(.storageRevoked, actor: EventActor(kind: .member, id: memberId), boardingPassId: state.storageGrants[i].expiresOnLandingOf,
            reportedAt: clock(), payload: ["grantId": grantId, "reason": "removed in the storage app"])
    }

    /// Links the Captain's storage or calendar.
    public func linkConnector(_ connector: Connector, by memberId: String) throws {
        _ = try requireCommitter(memberId)
        state.connectors.append(connector)
        log(.connectorLinked, actor: EventActor(kind: .member, id: memberId), reportedAt: clock(),
            payload: ["connector": connector.id, "type": connector.type.rawValue, "provider": connector.provider])
    }

    /// Names a folder in the linked storage for this journey.
    @discardableResult
    public func addRepository(connectorId: String, path: String, by memberId: String) throws -> Repository {
        _ = try requireCommitter(memberId)
        guard state.connectors.contains(where: { $0.id == connectorId && $0.type == .storage }) else {
            throw TowerError.notFound("No storage connector \(connectorId)")
        }
        let repo = Repository(id: Ids.make("R"), connectorId: connectorId, path: path, ownerMemberId: memberId)
        state.journey.repositories.append(repo)
        return repo
    }

    /// Sets what approves itself. A person has to confirm it.
    public func setAutoApprove(_ rules: [AutoApproveRule], by memberId: String, proof: HumanProof? = nil) throws {
        _ = try requireCommitter(memberId)
        try requireHuman(autoApproveRequest(rules, by: memberId), proof: proof)
        state.autoApproveRules = rules
    }

    // MARK: Proposals

    /// Every change enters here. Engines evaluate it; a block stops it. A Captain's own proposal
    /// commits at once; auto-approve rules may commit routine status changes; everything else waits
    /// for a Captain or Co-Captain, who is notified. Build 35: a Captain's own proposal that opens access
    /// waits in the Inbox too, unless it came through `requestAction` with a person's confirmation.
    /// Interaction I-10: Decide a proposal.
    @discardableResult
    public func submit(_ proposal: Proposal, credentialId: String? = nil) -> Proposal {
        submit(proposal, credentialId: credentialId, humanVerified: human.policy == .notRequired)
    }

    /// The shared path for every proposal: check access, run the Engines, then commit or wait in the Inbox.
    private func submit(_ proposal: Proposal, credentialId: String?, humanVerified: Bool) -> Proposal {
        var p = proposal
        p.status = .pending
        p.credentialId = credentialId
        let now = clock()
        let actor = EventActor(kind: p.authorType, id: p.authorId)
        log(.proposalSubmitted, actor: actor, boardingPassId: p.boardingPassId, reportedAt: p.reportedAt,
            payload: ["proposalId": p.id, "message": p.message])

        let bp = p.boardingPassId.flatMap { journey.boardingPass($0) }
        let context = EngineContext(trigger: .onProposal, now: now, journey: journey, boardingPass: bp,
                                    proposal: p, credential: credentialId.flatMap(credential))
        let result = runner.run(context)
        state.findings.append(contentsOf: result.findings)
        passportOutbox.append(contentsOf: result.passportRequests)
        p.findingIds.append(contentsOf: result.findings.map(\.id))

        if result.blocked {
            p.status = .blocked
            p.decisionNote = result.blockMessages.joined(separator: "; ")
            p.decidedBy = "tower"
            p.decidedAt = now
            state.proposals.append(p)
            log(.proposalBlocked, actor: .tower, boardingPassId: p.boardingPassId, reportedAt: now,
                payload: ["proposalId": p.id, "reason": p.decisionNote ?? ""])
            return p
        }

        // The tower records contact, but only from someone allowed to write in (build 41).
        if p.authorType == .crew, let bpId = bp?.id, let i = index(of: bpId) {
            state.journey.boardingPasses[i].lastContactAt = now
        }

        if p.authorType == .member, let m = journey.member(p.authorId), m.role.canCommit, humanVerified || !needsHuman(p) {
            p = commit(p, status: .approved, decidedBy: m.id)
        } else if isAutoApprovable(p) {
            p = commit(p, status: .autoApproved, decidedBy: "tower")
        } else {
            state.proposals.append(p)
            let where_ = bp.map { "\($0.code) " } ?? ""
            for id in commitMemberIds {
                groundCrew.services.notifier.notify(recipientId: id, title: "Proposal to review",
                                                    body: "\(where_)\(p.message)")
            }
        }
        for raised in result.raisedProposals where p.authorType != .engine { submit(raised) }
        return p
    }

    /// Runs the checks again just before a waiting proposal is approved: access may have ended and the journey may
    /// have moved since it arrived. Throws with the reason, and leaves the proposal waiting.
    private func recheck(_ p: Proposal) throws {
        // Proposals saved before build 41 don't say which access they came with; use their author's current one.
        let access = p.credentialId.flatMap(credential) ?? (p.authorType != .crew ? nil : state.credentials.last {
            $0.recipientId == p.authorId && $0.isActive(at: clock()) && (p.boardingPassId.map($0.covers) ?? true)
        })
        let result = runner.run(EngineContext(trigger: .onProposal, now: clock(), journey: journey,
                                              boardingPass: p.boardingPassId.flatMap { journey.boardingPass($0) },
                                              proposal: p, credential: access))
        guard !result.blocked else {
            throw TowerError.invalid("This can't be approved now: " + result.blockMessages.joined(separator: "; "))
        }
    }

    /// A Captain says yes. The checks run again first (build 41). Opening access also needs a person's confirmation.
    /// Interaction I-10: Decide a proposal.
    @discardableResult
    public func approve(_ proposalId: String, by memberId: String, note: String? = nil, proof: HumanProof? = nil) throws -> Proposal {
        let member = try requireCommitter(memberId)
        guard let i = state.proposals.firstIndex(where: { $0.id == proposalId }) else {
            throw TowerError.notFound("No proposal \(proposalId)")
        }
        guard state.proposals[i].status == .pending else { throw TowerError.invalid("Proposal is not pending") }
        try recheck(state.proposals[i])
        if needsHuman(state.proposals[i]) {
            try requireHuman(accessRequest(state.proposals[i].actionRequests, boardingPassId: state.proposals[i].boardingPassId, by: memberId),
                             proof: proof)
        }
        var p = state.proposals.remove(at: i)
        p.decisionNote = note
        return commit(p, status: .approved, decidedBy: member.id)
    }

    /// A Captain says no, with a note.
    /// Interaction I-10: Decide a proposal.
    @discardableResult
    public func reject(_ proposalId: String, by memberId: String, note: String) throws -> Proposal {
        let member = try requireCommitter(memberId)
        guard let i = state.proposals.firstIndex(where: { $0.id == proposalId && $0.status == .pending }) else {
            throw TowerError.notFound("No pending proposal \(proposalId)")
        }
        let now = clock()
        state.proposals[i].status = .rejected
        state.proposals[i].decidedBy = member.id
        state.proposals[i].decidedAt = now
        state.proposals[i].decisionNote = note
        log(.proposalRejected, actor: EventActor(kind: .member, id: member.id),
            boardingPassId: state.proposals[i].boardingPassId, reportedAt: now,
            payload: ["proposalId": proposalId, "note": note])
        return state.proposals[i]
    }

    /// A Captain asks Ground Crew to do something (share a folder, post to the calendar, issue a credential).
    /// It still goes through a Proposal so it is checked and logged like everything else.
    @discardableResult
    public func requestAction(_ request: ActionRequest, boardingPassId: String? = nil, by memberId: String,
                              message: String, proof: HumanProof? = nil) throws -> Proposal {
        _ = try requireCommitter(memberId)
        if Self.grantingActions.contains(request.type) {
            try requireHuman(accessRequest([request], boardingPassId: boardingPassId, by: memberId), proof: proof)
        }
        let p = Proposal(boardingPassId: boardingPassId, authorId: memberId, authorType: .member,
                         reportedAt: clock(), message: message, actionRequests: [request])
        return submit(p, credentialId: nil, humanVerified: true)
    }

    /// True when the Captain's own rules let this proposal through.
    func isAutoApprovable(_ p: Proposal) -> Bool {
        guard p.isStatusOnly, let sc = p.statusChange else { return false }
        if state.autoApproveRules.contains(.delayRule), p.authorType == .engine,
           p.authorId == DelayEngine.engineId, sc.status == .delayed, sc.eta == nil {
            return true
        }
        if state.autoApproveRules.contains(.etaWithinGraceWindow), p.authorType == .crew, sc.status == nil,
           let newEta = sc.eta, let bp = p.boardingPassId.flatMap({ journey.boardingPass($0) }),
           bp.status != .delayed, let oldEta = bp.eta {
            let grace = (Double(runner.setting(engineId: DelayEngine.engineId, key: "graceHours") ?? "0") ?? 0) * 3600
            return grace > 0 && abs(newEta.timeIntervalSince(oldEta)) <= grace
        }
        return false
    }

    /// Applies an approved proposal to Journey state, writes Events, then hands its actions to Ground Crew.
    /// Interaction I-10: Decide a proposal.
    private func commit(_ proposal: Proposal, status: ProposalStatus, decidedBy: String) -> Proposal {
        var p = proposal
        let now = clock()
        p.status = status
        p.decidedBy = decidedBy
        p.decidedAt = now
        state.proposals.append(p)
        let deciderActor = decidedBy == "tower" ? EventActor.tower : EventActor(kind: .member, id: decidedBy)
        log(status == .autoApproved ? .proposalAutoApproved : .proposalApproved, actor: deciderActor,
            boardingPassId: p.boardingPassId, reportedAt: now, payload: ["proposalId": p.id])

        let changeActor = p.authorType == .engine ? EventActor.tower : EventActor(kind: p.authorType, id: p.authorId)
        if let bpId = p.boardingPassId, let i = index(of: bpId) {
            if let sc = p.statusChange { apply(sc, to: i, actor: changeActor, reportedAt: p.reportedAt, now: now) }
            if let notice = p.deliverableNotice { recordDeliverable(notice, on: i, actor: changeActor, now: now) }
            if let wpId = p.waypointReached,
               let w = state.journey.boardingPasses[i].waypoints.firstIndex(where: { $0.id == wpId }) {
                state.journey.boardingPasses[i].waypoints[w].reachedAt = now
                log(.waypointReached, actor: changeActor, boardingPassId: bpId, reportedAt: p.reportedAt,
                    payload: ["waypoint": state.journey.boardingPasses[i].waypoints[w].title])
            }
            if p.authorType == .crew { state.journey.boardingPasses[i].lastContactAt = now }
        }
        state.journey.updatedAt = now

        for request in p.actionRequests { _ = groundCrew.execute(request, for: p, in: self) }

        if let bp = p.boardingPassId.flatMap({ journey.boardingPass($0) }) {
            let result = runner.run(EngineContext(trigger: .onEvent, now: now, journey: journey, boardingPass: bp))
            state.findings.append(contentsOf: result.findings)
            passportOutbox.append(contentsOf: result.passportRequests)
        }
        checkArrival(now: now)
        return p
    }

    /// Changes a leg, records it, and closes shared folders when it lands.
    private func apply(_ sc: StatusChange, to i: Int, actor: EventActor, reportedAt: Date, now: Date) {
        let bp = state.journey.boardingPasses[i]
        var payload: [String: String] = [:]
        if let r = sc.reason { payload["reason"] = r }
        if let c = sc.cause { payload["cause"] = c.rawValue }

        if let eta = sc.eta, eta != bp.eta {
            state.journey.boardingPasses[i].eta = eta
            var etaPayload = payload
            etaPayload["previousEta"] = bp.eta.map(Self.iso.string(from:)) ?? ""
            etaPayload["newEta"] = Self.iso.string(from: eta)
            log(.etaChanged, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: etaPayload)
        }
        if let newStatus = sc.status, newStatus != bp.status {
            state.journey.boardingPasses[i].status = newStatus
            var statusPayload = payload
            statusPayload["from"] = bp.status.rawValue
            statusPayload["to"] = newStatus.rawValue
            switch newStatus {
            case .departed:
                state.journey.boardingPasses[i].departedAt = now
                log(.flightDeparted, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: statusPayload)
            case .landed:
                state.journey.boardingPasses[i].landedAt = now
                state.journey.boardingPasses[i].waitingOn = nil
                log(.flightLanded, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: statusPayload)
                for g in state.storageGrants where g.expiresOnLandingOf == bp.id && g.status == .active {
                    _ = revokeGrant(g.id, reason: "expired at landing", now: now, newStatus: .expired)
                }
            case .delayed:
                log(.flightDelayed, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: statusPayload)
            default:
                log(.statusChanged, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: statusPayload)
            }
        }
        if sc.clearWaitingOn == true {
            state.journey.boardingPasses[i].waitingOn = nil
            log(.waitingOnChanged, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt, payload: ["waitingOn": "none"])
        } else if let w = sc.waitingOn {
            state.journey.boardingPasses[i].waitingOn = w
            log(.waitingOnChanged, actor: actor, boardingPassId: bp.id, reportedAt: reportedAt,
                payload: ["waitingOn": w.kind.rawValue, "ref": w.ref ?? ""])
        }
    }

    /// A provider sent a deliverable through its own channel. Avalon records the notice only.
    /// Flights that depend on this one now wait on the Captain's review.
    /// Interaction I-37: Track a document.
    private func recordDeliverable(_ notice: DeliverableNotice, on i: Int, actor: EventActor, now: Date) {
        let bp = state.journey.boardingPasses[i]
        let d = Deliverable(id: Ids.make("DL"), boardingPassId: bp.id, title: notice.title, status: .sent,
                            sentVia: notice.sentVia, sentAt: now, reviewedBy: nil, filedPath: nil)
        state.journey.deliverables.append(d)
        state.journey.boardingPasses[i].deliverableIds.append(d.id)
        log(.deliverableSent, actor: actor, boardingPassId: bp.id, reportedAt: now,
            payload: ["deliverableId": d.id, "title": d.title, "sentVia": notice.sentVia])
        for j in state.journey.boardingPasses.indices where state.journey.boardingPasses[j].dependsOn.contains(bp.id)
            && !state.journey.boardingPasses[j].status.isTerminal {
            state.journey.boardingPasses[j].waitingOn = WaitingOn(kind: .passenger, ref: captain?.id, since: now)
        }
        for id in commitMemberIds {
            groundCrew.services.notifier.notify(recipientId: id, title: "Deliverable to review",
                                                body: "\(bp.code): \(d.title) was sent via \(notice.sentVia)")
        }
    }

    /// The Captain moves a deliverable through received, reviewed and filed. Only humans do this.
    /// Interaction I-37: Track a document.
    public func markDeliverable(_ deliverableId: String, as status: DeliverableStatus, filedPath: String? = nil,
                                by memberId: String) throws {
        let member = try requireCommitter(memberId)
        guard let i = state.journey.deliverables.firstIndex(where: { $0.id == deliverableId }) else {
            throw TowerError.notFound("No deliverable \(deliverableId)")
        }
        if status == .filed && (filedPath ?? "").isEmpty { throw TowerError.invalid("Filing needs the path where you saved it") }
        let now = clock()
        state.journey.deliverables[i].status = status
        if status == .reviewed || status == .filed { state.journey.deliverables[i].reviewedBy = member.id }
        if let filedPath { state.journey.deliverables[i].filedPath = filedPath }
        let d = state.journey.deliverables[i]
        let type: EventType
        switch status {
        case .sent: type = .deliverableSent
        case .received: type = .deliverableReceived
        case .reviewed: type = .deliverableReviewed
        case .filed: type = .deliverableFiled
        }
        log(type, actor: EventActor(kind: .member, id: member.id), boardingPassId: d.boardingPassId, reportedAt: now,
            payload: ["deliverableId": d.id, "title": d.title, "path": d.filedPath ?? ""])

        if status == .filed {
            let stillOpen = journey.deliverables.contains { $0.boardingPassId == d.boardingPassId && $0.status != .filed }
            if !stillOpen {
                for j in state.journey.boardingPasses.indices
                where state.journey.boardingPasses[j].dependsOn.contains(d.boardingPassId)
                    && state.journey.boardingPasses[j].waitingOn?.kind == .passenger {
                    state.journey.boardingPasses[j].waitingOn = nil
                }
            }
        }
        state.journey.updatedAt = now
        if status == .filed { checkArrival(now: now) }
    }

    // MARK: Promised items without a document (build 44)

    /// The Captain says a promised item is done, or waives it with a reason. Only for items the leg promised.
    /// Interaction I-42: Settle a promised item.
    public func settle(_ title: String, on boardingPassId: String, as outcome: SettledItem.Outcome, reason: String? = nil, by memberId: String) throws {
        let member = try requireCommitter(memberId)
        guard let i = index(of: boardingPassId) else { throw TowerError.notFound("No boarding pass \(boardingPassId)") }
        guard let promised = journey.outstanding(on: state.journey.boardingPasses[i]).first(where: { $0.caseInsensitiveCompare(title) == .orderedSame }) else {
            throw TowerError.invalid("\(title) isn't waiting on this leg")
        }
        let why = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard outcome == .done || !why.isEmpty else { throw TowerError.invalid("Say why it isn't needed") }
        let now = clock()
        state.journey.boardingPasses[i].settled = (state.journey.boardingPasses[i].settled ?? [])
            + [SettledItem(title: promised, outcome: outcome, reason: why.isEmpty ? nil : why, by: member.displayName, at: now)]
        log(.deliverableSettled, actor: EventActor(kind: .member, id: member.id), boardingPassId: boardingPassId, reportedAt: now,
            payload: ["title": promised, "outcome": outcome.rawValue, "reason": why])
        state.journey.updatedAt = now
        checkArrival(now: now)
    }

    /// A tile of a built flight was stamped, passed or approved, so what it promised is done. `ruleId` is the
    /// tile's rule ("FL-B-1234-2-1": waypoint 2, tile 1). Does nothing for other rules.
    public func settleTile(_ ruleId: String, on boardingPassId: String, by memberId: String) {
        guard let bp = journey.boardingPass(boardingPassId), let flightId = bp.flightId, ruleId.hasPrefix(flightId + "-") else { return }
        let place = ruleId.dropFirst(flightId.count + 1).split(separator: "-").compactMap { Int($0) }
        guard place.count == 2, bp.waypoints.indices.contains(place[0] - 1) else { return }
        let waypoint = bp.waypoints[place[0] - 1]
        guard let tiles = waypoint.deliverables, tiles.indices.contains(place[1] - 1) else { return }
        try? settle("\(waypoint.title): \(tiles[place[1] - 1])", on: boardingPassId, as: .done, by: memberId)
    }

    // MARK: Lounge (tower members only; airlines never see it)

    /// Adds a note to the journey's own on-device notes.
    public func postToLounge(_ text: String, by memberId: String) throws {
        guard let lounge = journey.lounge, lounge.memberIds.contains(memberId) else {
            throw TowerError.notAuthorized("Only Lounge members can post here")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TowerError.invalid("Message is empty") }
        state.journey.lounge?.messages.append(LoungeMessage(authorId: memberId, text: trimmed, at: clock()))
    }

    // MARK: Scheduled checks

    /// Runs engines for every open boarding pass (delay rules, flight checks, package engines).
    /// Analytics recommendations become Proposals; the delayRule auto-approves overdue flights.
    /// Interaction I-11: Run the Engines.
    @discardableResult
    public func tick(trigger: EngineTrigger = .onSchedule) -> [Finding] {
        let now = clock()
        var all: [Finding] = []
        // Build 31: unanswered authority requests expire at their deadline.
        expireAuthority(now: now)
        for bp in journey.boardingPasses where !bp.status.isTerminal {
            let current = journey.boardingPass(bp.id) ?? bp
            let result = runner.run(EngineContext(trigger: trigger, now: now, journey: journey, boardingPass: current))
            state.findings.append(contentsOf: result.findings)
            passportOutbox.append(contentsOf: result.passportRequests)
            all.append(contentsOf: result.findings)
            for raised in result.raisedProposals { submit(raised) }
        }
        return all
    }

    // MARK: Passport (the engines ask; the person's Passport records)

    /// Forms and Stamps the engines call for now: what scripts asked for since the last call, plus what the
    /// engines' Passport rules find in the journey. The Passport ignores anything it already has.
    public func passportRequests() -> [PassportRequest] {
        let out = passportOutbox + runner.passportRequests(for: journey)
        passportOutbox = []
        return out
    }

    /// The package engines installed on this tower (each one's latest version).
    public var installedEngines: [EngineDescriptor] { runner.packageEngines.values.sorted { $0.id < $1.id } }

    // MARK: Engine files (enterprise updates)

    /// Installs or updates a package engine from an engine file (YAML + JavaScript). Captain or Co-Captain
    /// only. The signature must match. If the file names flights, the engine rides on those flights.
    /// Build 35: and a person has to confirm it, so no agent can install an engine.
    /// Interaction I-12: Install an engine.
    public func installEngine(_ descriptor: EngineDescriptor, by memberId: String, proof: HumanProof? = nil) throws {
        let member = try requireCommitter(memberId)
        var engine = descriptor
        engine.tier = .package
        if let refusal = runner.trust.refusal(for: engine) { throw TowerError.invalid(refusal) }
        try requireHuman(.installEngine(engine, journey: journey, by: memberId), proof: proof)
        guard runner.register(engine) else {
            throw TowerError.invalid(runner.rejection(engine.id) ?? "Engine was rejected")
        }
        let previous = state.packageEngines.first { $0.id == engine.id }?.version
        state.packageEngines.removeAll { $0.id == engine.id }
        state.packageEngines.append(engine)
        var attached: [String] = []
        for i in state.journey.boardingPasses.indices {
            guard let flightId = state.journey.boardingPasses[i].flightId, engine.flights?.contains(flightId) == true,
                  !state.journey.boardingPasses[i].engineIds.contains(engine.id) else { continue }
            state.journey.boardingPasses[i].engineIds.append(engine.id)
            attached.append(state.journey.boardingPasses[i].code)
        }
        log(.engineInstalled, actor: EventActor(kind: .member, id: member.id), reportedAt: clock(),
            payload: ["engine": engine.id, "version": engine.version, "previousVersion": previous ?? "",
                      "flights": attached.joined(separator: ",")])
    }

    /// Marks the journey arrived once every leg has landed, everything promised is filed, done or waived, and no
    /// approval is still open; then writes the Atlas entry.
    func checkArrival(now: Date) {
        guard journey.status == .active else { return }
        let counted = journey.boardingPasses.filter { $0.status != .cancelled }
        guard journey.allLegsLanded, journey.leftToArrive.isEmpty else { return }
        state.journey.status = .arrived
        state.journey.destination.status = .achieved
        state.journey.destination.achievedAt = now
        log(.destinationAchieved, actor: .tower, reportedAt: now, payload: ["destination": journey.destination.title])
        let entry = AtlasEntry(id: Ids.make("AE"), journeyId: journey.id, title: journey.title,
                               destinationTitle: journey.destination.title, startedAt: journey.createdAt, completedAt: now,
                               summary: "\(counted.count) flights, \(journey.deliverables.count) documents filed")
        state.atlas = (state.atlas ?? []) + [entry]
    }

    // MARK: Helpers

    /// Where a leg sits in the journey.
    func index(of boardingPassId: String) -> Int? {
        state.journey.boardingPasses.firstIndex { $0.id == boardingPassId }
    }

    /// Adds an entry to the permanent record.
    @discardableResult
    func log(_ type: EventType, actor: EventActor, boardingPassId: String? = nil, reportedAt: Date,
             payload: [String: String] = [:]) -> Event {
        state.log.append(type, actor: actor, boardingPassId: boardingPassId, reportedAt: reportedAt,
                         receivedAt: clock(), payload: payload)
    }

    static let iso: ISO8601DateFormatter = ISO8601DateFormatter()

    // MARK: Persistence (device only)

    /// The whole tower as data for its file.
    public func save() throws -> Data {
        // Dates keep full precision (default strategy) so event hashes still verify after reloading.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(state)
    }

    /// Rebuilds a tower from its file. Its Engines go through the engine lock again.
    public static func load(_ data: Data, services: GroundServices = .inMemory(),
                            clock: @escaping () -> Date = Date.init) throws -> FlightTower {
        // Also reads towers saved before build 8 (when engines were called plugins).
        let state = try LegacyKeys.jsonDecoder().decode(TowerState.self, from: data)
        return FlightTower(state: state, services: services, clock: clock)
    }
}
