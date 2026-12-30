// Map
// Does: Makes the snapshot a provider may see, and takes in their reply.
// Domain: Manifest, ReplyKey, Credential, Proposal
// Interactions: I-08, I-09

import Foundation
import Model

public extension FlightTower {
    /// A snapshot filtered by a Credential that allows reading. Never includes the Lounge, authority requests and
    /// their notes, member contacts, where documents are filed, storage grants or the tower's own settings. It does
    /// carry one key for replying to this file (see ReplyKey), so save the tower after making one.
    /// Interaction I-08: Send a journey snapshot.
    func snapshotManifest(for credentialId: String) throws -> Manifest {
        guard let cred = credential(credentialId), cred.isActive(at: now()) else {
            throw TowerError.notAuthorized("Credential is not active")
        }
        guard cred.permissions.contains(.read) else {
            throw TowerError.notAuthorized("This access doesn't include reading the journey")
        }
        let j = journey
        let inScope = Set(j.boardingPasses.filter { cred.covers($0.id) }.map(\.id))
        let passes = j.boardingPasses.map { inScope.contains($0.id) ? $0.shared : $0.outline }
        let theirAirlines = Set(j.boardingPasses.filter { inScope.contains($0.id) }.compactMap(\.airlineId))
        let crew = j.crew.filter { c in j.boardingPasses.contains { inScope.contains($0.id) && $0.crewIds.contains(c.id) } }
            .map { c -> CrewMember in var x = c; x.contact = nil; return x }
        let snapshot = JourneySnapshot(
            journeyId: j.id, title: j.title, destinationTitle: j.destination.title, status: j.status,
            captainName: captain?.displayName, boardingPasses: passes, airlines: j.airlines.filter { theirAirlines.contains($0.id) }, crew: crew,
            deliverables: j.deliverables.filter { inScope.contains($0.boardingPassId) }.map {
                Deliverable(id: $0.id, boardingPassId: $0.boardingPassId, title: $0.title, status: $0.status,
                            sentVia: $0.sentVia, sentAt: $0.sentAt)
            })
        let recipientName = j.crewMember(cred.recipientId)?.displayName ?? j.member(cred.recipientId)?.displayName
        let key = Ids.keyCode()
        let until = Calendar.current.date(byAdding: .day, value: ReplyKey.validDays, to: now()) ?? now()
        state.replyKeys = (state.replyKeys ?? []).filter { $0.expiresAt > now() }
            + [ReplyKey(credentialId: cred.id, keyHash: Hashing.sha256(key), expiresAt: until)]
        return Manifest(kind: .snapshot, journeyId: j.id,
                        sender: ManifestParty(kind: "tower", id: state.activeControllerId, name: captain?.displayName),
                        recipient: ManifestParty(kind: cred.recipientKind.rawValue, id: cred.recipientId, name: recipientName),
                        sentAt: now(), lastEventHash: state.log.lastHash, credentialId: cred.id, keyCode: key,
                        snapshot: snapshot, proposal: nil)
    }

    /// Receives a provider's reply. Identity comes from the credential, not from what the file claims.
    /// Interaction I-09: Propose an update.
    @discardableResult
    func receive(_ manifest: Manifest) throws -> Proposal {
        guard manifest.kind == .proposal, var proposal = manifest.proposal else {
            throw TowerError.invalid("Not a proposal manifest")
        }
        guard manifest.journeyId == journey.id else { throw TowerError.invalid("Manifest is for another journey") }
        guard let credId = manifest.credentialId, let cred = credential(credId), let key = manifest.keyCode,
              let issued = state.replyKeys?.first(where: { $0.credentialId == credId && $0.keyHash == Hashing.sha256(key) }) else {
            throw TowerError.notAuthorized("This reply doesn't match a file you sent. Send the provider a new file and ask them to reply to that one.")
        }
        guard issued.expiresAt > now() else {
            throw TowerError.notAuthorized("The file this replies to is more than \(ReplyKey.validDays) days old. Send the provider a new one.")
        }
        guard !state.proposals.contains(where: { $0.id == proposal.id }) else {
            throw TowerError.invalid("You already received this reply")
        }
        // Only the tower decides these, whatever the file says.
        proposal.decidedBy = nil; proposal.decidedAt = nil; proposal.decisionNote = nil; proposal.findingIds = []
        proposal.authorId = cred.recipientId
        proposal.authorType = cred.recipientKind == .crew ? .crew : .member
        return submit(proposal, credentialId: cred.id)
    }
}
