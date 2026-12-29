// Map
// Does: Makes the snapshot a provider may see, and takes in their reply.
// Domain: Manifest, Credential, Proposal
// Interactions: I-08, I-09

import Foundation
import Model

public extension FlightTower {
    /// A snapshot filtered by a Credential. Never includes the Lounge, member contacts, credentials,
    /// storage grants or the tower's own settings.
    /// Interaction I-08: Send a journey snapshot.
    func snapshotManifest(for credentialId: String) throws -> Manifest {
        guard let cred = credential(credentialId), cred.isActive(at: now()) else {
            throw TowerError.notAuthorized("Credential is not active")
        }
        let j = journey
        let inScope = Set(j.boardingPasses.filter { cred.covers($0.id) }.map(\.id))
        let passes: [BoardingPass] = j.boardingPasses.map { bp in
            if inScope.contains(bp.id) { return bp }
            var r = bp
            r.title = bp.code
            r.crewIds = []; r.waypoints = []; r.deliverableIds = []; r.engineIds = []; r.waitingOn = nil
            return r
        }
        let crew = j.crew.filter { c in j.boardingPasses.contains { inScope.contains($0.id) && $0.crewIds.contains(c.id) } }
            .map { c -> CrewMember in var x = c; x.contact = nil; return x }
        let snapshot = JourneySnapshot(
            journeyId: j.id, title: j.title, destinationTitle: j.destination.title, status: j.status,
            captainName: captain?.displayName, boardingPasses: passes, airlines: j.airlines, crew: crew,
            deliverables: j.deliverables.filter { inScope.contains($0.boardingPassId) })
        let recipientName = j.crewMember(cred.recipientId)?.displayName ?? j.member(cred.recipientId)?.displayName
        return Manifest(kind: .snapshot, journeyId: j.id,
                        sender: ManifestParty(kind: "tower", id: state.activeControllerId, name: captain?.displayName),
                        recipient: ManifestParty(kind: cred.recipientKind.rawValue, id: cred.recipientId, name: recipientName),
                        sentAt: now(), lastEventHash: state.log.lastHash, credentialId: cred.id, keyCode: cred.keyCode,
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
        guard let credId = manifest.credentialId, let cred = credential(credId), cred.keyCode == manifest.keyCode else {
            throw TowerError.notAuthorized("Unknown credential or wrong key code")
        }
        proposal.authorId = cred.recipientId
        proposal.authorType = cred.recipientKind == .crew ? .crew : .member
        return submit(proposal, credentialId: cred.id)
    }
}
