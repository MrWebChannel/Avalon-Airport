// Map
// Does: The .avj file sent between a Captain and a provider.
// Domain: Manifest
// Interactions: I-08, I-09

import Foundation

// The Manifest (.avj) is the file traded between devices by Messages, email or AirDrop.
// Renamed from JourneyPackage in v0.3 so "Package" only means the sellable HubPackage.
// A snapshot goes from the FlightTower to someone holding a Credential, filtered to what that
// Credential may see. A proposal goes back to the FlightTower.

/// A snapshot goes out; a proposal comes back.
public enum ManifestKind: String, Codable, Sendable { case snapshot, proposal }

/// Who sends or receives the file.
public struct ManifestParty: Codable, Hashable, Sendable {
    public var kind: String
    public var id: String
    public var name: String?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(kind: String, id: String, name: String? = nil) {
        self.kind = kind; self.id = id; self.name = name
    }
}

/// What a recipient may see of the journey. Other airlines' flights are reduced to code, status and ETA
/// so bottlenecks stay visible without revealing titles (a flight title alone can be sensitive).
public struct JourneySnapshot: Codable, Hashable, Sendable {
    public var journeyId: String
    public var title: String
    public var destinationTitle: String
    public var status: JourneyStatus
    public var captainName: String?
    public var boardingPasses: [BoardingPass]
    public var airlines: [Airline]
    public var crew: [CrewMember]
    public var deliverables: [Deliverable]

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(journeyId: String, title: String, destinationTitle: String, status: JourneyStatus, captainName: String? = nil, boardingPasses: [BoardingPass], airlines: [Airline], crew: [CrewMember], deliverables: [Deliverable]) {
        self.journeyId = journeyId; self.title = title; self.destinationTitle = destinationTitle; self.status = status; self.captainName = captainName; self.boardingPasses = boardingPasses; self.airlines = airlines; self.crew = crew; self.deliverables = deliverables
    }
}

/// The file itself.
public struct Manifest: Codable, Hashable, Sendable {
    public var schemaVersion: String = AvalonVersion.schema
    public var kind: ManifestKind
    public var journeyId: String
    public var sender: ManifestParty
    public var recipient: ManifestParty
    public var sentAt: Date
    public var lastEventHash: String?
    /// Lets the holder of a credential reply; the tower re-checks both on receipt.
    public var credentialId: String?
    public var keyCode: String?
    public var snapshot: JourneySnapshot?
    public var proposal: Proposal?

    /// Builds the reply a provider sends back to the FlightTower.
    public func reply(with proposal: Proposal, sentAt: Date) -> Manifest {
        Manifest(kind: .proposal, journeyId: journeyId, sender: recipient, recipient: sender, sentAt: sentAt,
                 lastEventHash: lastEventHash, credentialId: credentialId, keyCode: keyCode,
                 snapshot: nil, proposal: proposal)
    }

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(schemaVersion: String = AvalonVersion.schema, kind: ManifestKind, journeyId: String, sender: ManifestParty, recipient: ManifestParty, sentAt: Date, lastEventHash: String? = nil, credentialId: String? = nil, keyCode: String? = nil, snapshot: JourneySnapshot? = nil, proposal: Proposal? = nil) {
        self.schemaVersion = schemaVersion; self.kind = kind; self.journeyId = journeyId; self.sender = sender; self.recipient = recipient; self.sentAt = sentAt; self.lastEventHash = lastEventHash; self.credentialId = credentialId; self.keyCode = keyCode; self.snapshot = snapshot; self.proposal = proposal
    }
}
