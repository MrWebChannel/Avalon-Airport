// Map
// Does: A hub file: who stands behind it, its hubs, airports, airlines and flights, and the checks before it is used.
// Domain: HubFile, HubIdentity
// Interactions: I-05

import Foundation

// A hub file is one YAML file per identity: who stands behind the hubs, the hubs (content with domains
// of expertise), and the packages that hold each hub's Airports (domains), Airlines (service providers,
// each with its own business card), Flights (services), journey templates and engines.
//
// Adding a hub to the app means importing its file; removing it means deleting the file. No app build.

/// Who stands behind a set of hubs. `shared` means an open hub with many independent providers;
/// any other id is a named identity (HCS, a firm) that curates its hubs.
public struct HubIdentity: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var summary: String?
    /// https only.
    public var logoURL: String?
    public var contact: BusinessContact?

    public static let sharedId = "shared"
    public var isShared: Bool { id == Self.sharedId }

    public init(id: String, name: String, summary: String? = nil, logoURL: String? = nil, contact: BusinessContact? = nil) {
        self.id = id; self.name = name; self.summary = summary; self.logoURL = logoURL; self.contact = contact
    }
}

/// One provider's file.
public struct HubFile: Codable, Identifiable, Hashable, Sendable {
    public var schemaVersion: String? = AvalonVersion.schema
    public var identity: HubIdentity
    /// Raise it with every change, so an import can tell a newer file from an older one.
    public var version: String
    public var hubs: [Hub]
    public var packages: [HubPackage]
    /// Stand-in for real signing: the file's fingerprint, written by the identity's owner. A named
    /// identity with a matching signature shows the gold wings (verified).
    public var signature: String?

    public var id: String { identity.id }

    public init(identity: HubIdentity, version: String = "1.0", hubs: [Hub], packages: [HubPackage], signature: String? = nil) {
        self.identity = identity; self.version = version; self.hubs = hubs; self.packages = packages; self.signature = signature
    }

    // MARK: Reading the hierarchy: Hub → Airport → Airline → Flight

    /// The packages in one hub.
    public func packages(in hubId: String) -> [HubPackage] { packages.filter { $0.hubId == hubId } }

    /// The airports in one hub.
    public func airports(in hubId: String) -> [Airport] {
        var seen = Set<String>()
        return packages(in: hubId).flatMap(\.airports).filter { seen.insert($0.id).inserted }
    }

    /// The airlines at one airport.
    public func airlines(in airport: Airport) -> [Airline] {
        let all = packages.flatMap(\.airlines)
        return airport.airlineIds.compactMap { id in all.first { $0.id == id } }
    }

    /// The flights one airline offers.
    public func flights(of airlineId: String) -> [Flight] {
        packages.flatMap(\.flights).filter { $0.airlineId == airlineId }
    }

    public var allEngines: [EngineDescriptor] { packages.flatMap(\.engines) }

    // MARK: Verification (stand-in)

    /// A fingerprint of what the file says: identity, version, and every hub, airport, airline, flight,
    /// template and engine (with its signature). Any change to these changes the fingerprint.
    public var fingerprint: String {
        var parts = ["identity=\(identity.id)|\(identity.name)", "version=\(version)"]
        parts += hubs.map { "hub=\($0.id)|\($0.name)" }.sorted()
        for p in packages.sorted(by: { $0.id < $1.id }) {
            parts.append("package=\(p.id)|\(p.hubId)|\(p.version)")
            parts += p.airports.map { "airport=\($0.id)|\($0.name)|\($0.airlineIds.joined(separator: ","))" + ($0.brigadier.map { "|brigadier=\($0)" } ?? "") + ($0.flightList.map { "|flights=\($0)" } ?? "") }.sorted()
            parts += p.airlines.map { "airline=\($0.id)|\($0.name)" + ($0.firm.map { "|firm=\($0)" } ?? "") }.sorted()
            parts += p.flights.map { "flight=\($0.id)|\($0.airlineId)|\($0.title)|\($0.url ?? "")" }.sorted()
            parts += p.journeyTemplates.map { "template=\($0.id)|\($0.steps.count)" }.sorted()
            parts += p.engines.map { "engine=\($0.id)|\($0.version)|\($0.signature ?? "")" }.sorted()
        }
        return Hashing.sha256(parts.joined(separator: "\n"))
    }

    /// Gold wings: a named identity whose signature matches the file.
    public var isVerified: Bool {
        !identity.isShared && signature == fingerprint
    }

    /// Returns the file signed with its fingerprint (what the identity's owner does before publishing).
    public func signed() -> HubFile {
        var copy = self
        copy.signature = fingerprint
        return copy
    }

    // MARK: Checks

    /// Problems that stop a file from being used. Empty means the file is usable.
    public func problems() -> [String] {
        var out: [String] = []
        if identity.id.trimmingCharacters(in: .whitespaces).isEmpty { out.append("The identity needs an id") }
        if hubs.isEmpty { out.append("The file has no hubs") }
        let hubIds = Set(hubs.map(\.id))
        if hubIds.count != hubs.count { out.append("Two hubs share an id") }
        for p in packages {
            if !hubIds.contains(p.hubId) { out.append("Package \(p.id) points to unknown hub \(p.hubId)") }
            let airlineIds = Set(p.airlines.map(\.id))
            let flightIds = Set(p.flights.map(\.id))
            for a in p.airports {
                for id in a.airlineIds where !airlineIds.contains(id) {
                    out.append("Airport \(a.name) lists unknown airline \(id)")
                }
            }
            for a in p.airports where a.flightList != nil && FlightList.webAddress(a.flightList) == nil {
                out.append("Airport \(a.name): its flight list must start with https://")
            }
            for f in p.flights where !airlineIds.contains(f.airlineId) {
                out.append("Flight \(f.title) belongs to unknown airline \(f.airlineId)")
            }
            for f in p.flights {
                if let url = f.url, !url.lowercased().hasPrefix("https://") {
                    out.append("Flight \(f.title): links must start with https://")
                }
                for w in f.waypoints ?? [] where w.deliverables.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    out.append("Flight \(f.title): waypoint \(w.title) has no deliverable")
                }
            }
            for t in p.journeyTemplates {
                for step in t.steps where step.kind == .flight {
                    if let id = step.flightId, !flightIds.contains(id) {
                        out.append("Journey \(t.title) uses unknown flight \(id)")
                    }
                }
                // Build 24: every leg delivers something (build 25: every waypoint of its Flight too).
                for step in t.steps where step.expectedDeliverables(in: p).isEmpty {
                    let name = step.flightId.flatMap { id in p.flights.first { $0.id == id }?.title } ?? step.title ?? "a step"
                    out.append("Journey \(t.title): leg \(name) has no deliverable")
                }
            }
        }
        return out
    }
}

public extension JourneyStep {
    /// What this waypoint delivers: its Flight's deliverables, or the customs step's own.
    func expectedDeliverables(in package: HubPackage) -> [String] {
        if let id = flightId, let flight = package.flights.first(where: { $0.id == id }) {
            return flight.defaultDeliverables.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        return (deliverables ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
