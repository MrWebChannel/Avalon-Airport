// Map
// Does: Checks that a person, not only a role or a program, confirmed a sensitive decision.
// Domain: HumanRequest, HumanProof, HumanGate
// Interactions: I-24

import CryptoKit
import Foundation
import Model

// Build 35, the verified human. Some decisions need a person who is present, not only a role: installing an
// engine, letting someone in, sharing a folder, changing what approves itself. The person drags the item to
// confirm (attention), then Face ID or the device's passcode unlocks a key that signs that exact item
// (security). The tower checks the signature itself, so code or an agent that calls the tower directly,
// without a person, is refused.

/// The decisions that need a verified human.
public enum HumanAction: String, Codable, CaseIterable, Sendable {
    case installEngine, addCrew, shareAccess, changeAutoApprove, importHub, approveFlight
    /// Build 37.
    case inviteToLounge, joinLounge
    /// Build 48.
    case publishFlights
    /// Build 51.
    case decidePublisher
}

/// What the person is asked to confirm. The tower rebuilds this from the real item, so a signature given for
/// one item can't be used for another.
public struct HumanRequest: Hashable, Sendable {
    public var action: HumanAction
    /// Plain words, shown to the person and part of what is signed.
    public var item: String
    /// SHA-256 of the exact item.
    public var digest: String
    public var memberId: String

    public init<T: Encodable>(action: HumanAction, item: String, content: T, memberId: String) {
        self.action = action; self.item = item; self.memberId = memberId
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // Something that can't be encoded can't be matched later, so it is refused.
        let text = (try? encoder.encode(content)).map { String(decoding: $0, as: UTF8.self) } ?? "unreadable \(UUID().uuidString)"
        digest = Hashing.sha256(text)
    }

    /// Everything the signature covers.
    public func statement(proofId: String, signedAtMs: Int64) -> Data {
        let parts = ["avalon-human-v1", action.rawValue, item, digest, memberId, proofId, String(signedAtMs)]
        return (try? JSONEncoder().encode(parts)) ?? Data()
    }
}

/// One person's yes to one HumanRequest. Good once, for two minutes.
public struct HumanProof: Hashable, Sendable {
    public var id: String
    public var signedAtMs: Int64
    /// ECDSA P-256 over the request's statement, DER.
    public var signature: Data

    public init(id: String, signedAtMs: Int64, signature: Data) {
        self.id = id; self.signedAtMs = signedAtMs; self.signature = signature
    }

    /// Makes a proof with whatever holds the key (the Secure Enclave in the app).
    public static func make(for request: HumanRequest, at now: Date = Date(), sign: (Data) throws -> Data) rethrows -> HumanProof {
        let id = UUID().uuidString
        let ms = Int64(now.timeIntervalSince1970 * 1000)
        return HumanProof(id: id, signedAtMs: ms, signature: try sign(request.statement(proofId: id, signedAtMs: ms)))
    }
}

/// Checks proofs. One gate is shared by every tower on the device, so a proof can't be spent twice.
public final class HumanGate {
    /// What the gate accepts.
    public enum Policy: Hashable, Sendable {
        /// No key yet: every decision that needs a human is refused. The default.
        case locked
        /// This device's public key (P-256, x963).
        case key(Data)
        /// Tests and the command-line demo only. The app never uses it.
        case notRequired
    }

    public static let validSeconds: TimeInterval = 120
    public var policy: Policy
    private var spent: Set<String> = []

    public init(_ policy: Policy = .locked) { self.policy = policy }

    /// Throws unless `proof` is a fresh, unspent signature for exactly this request. Spends it.
    /// Interaction I-24: Confirm it's you.
    public func check(_ proof: HumanProof?, for request: HumanRequest, now: Date) throws {
        guard policy != .notRequired else { return }
        guard case .key(let publicKey) = policy, let proof else {
            throw TowerError.notAuthorized("A person has to confirm this: \(request.item)")
        }
        let age = now.timeIntervalSince1970 - Double(proof.signedAtMs) / 1000
        guard age > -5, age < Self.validSeconds else {
            throw TowerError.notAuthorized("That confirmation has expired. Confirm again.")
        }
        guard !spent.contains(proof.id) else {
            throw TowerError.notAuthorized("That confirmation was already used. Confirm again.")
        }
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey),
              let signature = try? P256.Signing.ECDSASignature(derRepresentation: proof.signature),
              key.isValidSignature(signature, for: request.statement(proofId: proof.id, signedAtMs: proof.signedAtMs)) else {
            throw TowerError.notAuthorized("That confirmation doesn't match this item.")
        }
        spent.insert(proof.id)
    }
}

// MARK: - The requests, one per decision

public extension HumanRequest {
    /// What is signed when installing an engine.
    private struct EngineItem: Encodable { var journeyId: String; var engine: EngineDescriptor }
    /// What is signed when adding crew.
    private struct CrewItem: Encodable { var journeyId: String; var boardingPassId: String; var crew: CrewMember; var permissions: [Permission] }
    /// What is signed when approving a built flight.
    private struct FlightItem: Encodable { var draft: FlightDraft; var hubId: String; var airportId: String }

    /// Confirm adding a hub file.
    static func importHub(_ file: HubFile, by memberId: String) -> HumanRequest {
        HumanRequest(action: .importHub, item: "Add the hub file \(file.identity.name), version \(file.version)",
                     content: file, memberId: memberId)
    }

    /// Confirm approving a built flight into a hub.
    static func approveFlight(_ draft: FlightDraft, hubId: String, airportId: String, by memberId: String) -> HumanRequest {
        HumanRequest(action: .approveFlight, item: "Approve the flight \(draft.title), built by \(draft.author)",
                     content: FlightItem(draft: draft, hubId: hubId, airportId: airportId), memberId: memberId)
    }

    /// Build 37. `memberId` is the Jet-Stream account confirming.
    static func inviteToLounge(_ personId: String, person: String, role: TowerRole, roomId: String, room: String, by memberId: String,
                               duty: CrewDuty? = nil) -> HumanRequest {
        // Build 47: in Crew Bay the duty is what counts, so it is part of what is signed.
        HumanRequest(action: .inviteToLounge, item: "Invite \(person) to the \(duty == nil ? "Lounge" : "Crew Bay") \(room) as \(duty?.title ?? role.title)",
                     content: [personId, role.rawValue, roomId] + (duty.map { [$0.rawValue] } ?? []), memberId: memberId)
    }

    /// Confirm joining a Lounge. Build 42: covers the exact invitation and role, so neither can change meanwhile.
    static func joinLounge(_ roomId: String, room: String, as role: TowerRole, invitation: String, inviterId: String,
                           inviter: String, by memberId: String, duty: CrewDuty? = nil) -> HumanRequest {
        HumanRequest(action: .joinLounge, item: "Join the \(duty == nil ? "Lounge" : "Crew Bay") \(room) as \(duty?.title ?? role.title), invited by \(inviter)",
                     content: [roomId, inviterId, role.rawValue, invitation] + (duty.map { [$0.rawValue] } ?? []), memberId: memberId)
    }

    /// Confirm making a flight list public (build 48). Covers every word of it, and where it goes.
    static func publishFlights(_ list: FlightList, to address: String, by memberId: String) -> HumanRequest {
        /// What is signed.
        struct Item: Encodable { var list: FlightList; var address: String }
        let count = list.flights.count
        return HumanRequest(action: .publishFlights,
                            item: "Publish \(count) flight\(count == 1 ? "" : "s") from \(list.airport.name) for everyone to see",
                            content: Item(list: list, address: address), memberId: memberId)
    }

    /// Confirm letting an airport publish, or stopping it (build 51). Covers the name it asked under.
    static func decidePublisher(_ id: String, name: String, status: String, by memberId: String) -> HumanRequest {
        HumanRequest(action: .decidePublisher, item: status == "approved" ? "Let \(name) publish flights for everyone to see" : "Don't let \(name) publish flights",
                     content: [id, name, status], memberId: memberId)
    }

    /// Confirm installing an engine on a journey.
    static func installEngine(_ engine: EngineDescriptor, journey: Journey, by memberId: String) -> HumanRequest {
        var engine = engine
        engine.tier = .package   // what installEngine stores
        return HumanRequest(action: .installEngine, item: "Install the engine \(engine.name), version \(engine.version), on \(journey.title)",
                            content: EngineItem(journeyId: journey.id, engine: engine), memberId: memberId)
    }

    /// Confirm letting someone in on a leg.
    static func addCrew(_ crew: CrewMember, to boardingPassId: String, permissions: [Permission] = [.read, .propose],
                        journey: Journey, by memberId: String) -> HumanRequest {
        let who = crew.kind == .agent ? "the AI agent \(crew.displayName)" : crew.displayName
        let leg = journey.boardingPass(boardingPassId)?.code ?? boardingPassId
        return HumanRequest(action: .addCrew, item: "Let \(who) in as \(crew.role.rawValue) on \(leg)",
                            content: CrewItem(journeyId: journey.id, boardingPassId: boardingPassId, crew: crew, permissions: permissions),
                            memberId: memberId)
    }
}

public extension FlightTower {
    /// Actions that open something up. Closing access never waits for a confirmation.
    static let grantingActions: Set<ActionType> = [.shareFolderLink, .issueCredential]

    /// True when approving this proposal needs a verified human.
    func needsHuman(_ proposal: Proposal) -> Bool {
        proposal.actionRequests.contains { Self.grantingActions.contains($0.type) }
    }

    /// The confirmation for sharing a folder or issuing a key, named in plain words.
    func accessRequest(_ requests: [ActionRequest], boardingPassId: String?, by memberId: String) -> HumanRequest {
        /// What is signed when sharing a folder or key.
        struct Item: Encodable { var journeyId: String; var boardingPassId: String?; var requests: [ActionRequest] }
        let lines = requests.filter { Self.grantingActions.contains($0.type) }.map { r -> String in
            let recipientId = r.params["credentialId"].flatMap { credential($0)?.recipientId } ?? r.params["recipientId"]
            let name = recipientId.map { journey.crewMember($0)?.displayName ?? journey.member($0)?.displayName ?? $0 } ?? "someone"
            return r.type == .shareFolderLink ? "Let \(name) read the folder \(r.params["folder"] ?? "/")" : "Give \(name) an access key"
        }
        return HumanRequest(action: .shareAccess, item: lines.joined(separator: "; "),
                            content: Item(journeyId: journey.id, boardingPassId: boardingPassId, requests: requests), memberId: memberId)
    }

    /// Confirm changing what approves itself.
    func autoApproveRequest(_ rules: [AutoApproveRule], by memberId: String) -> HumanRequest {
        /// What is signed for that change.
        struct Item: Encodable { var journeyId: String; var rules: [AutoApproveRule] }
        return HumanRequest(action: .changeAutoApprove, item: "Let Avalon approve these by itself: \(rules.isEmpty ? "nothing" : rules.map(\.rawValue).joined(separator: ", "))",
                            content: Item(journeyId: journey.id, rules: rules), memberId: memberId)
    }

    /// Checks the proof and records it in the event log.
    internal func requireHuman(_ request: HumanRequest, proof: HumanProof?) throws {
        try human.check(proof, for: request, now: clock())
        guard let proof else { return }
        log(.humanVerified, actor: EventActor(kind: .member, id: request.memberId), reportedAt: clock(),
            payload: ["action": request.action.rawValue, "item": request.item, "digest": request.digest,
                      "proofId": proof.id, "signature": proof.signature.base64EncodedString()])
    }
}
