// Map
// Does: The hub files on this device: install, replace, remove, and add a flight the Captain approved.
// Domain: HubFile, HubIdentity, Flight
// Interactions: I-03, I-05

import Foundation
import Observation
import Model
import YAML
import Engine
import JetStream
import Passport

/// The hub files installed on this device: one per identity. The shipped files (HCS and the fictional
/// demo identities) are installed on first launch; a newer shipped version replaces an older one.
/// Imported files replace any file with the same identity. Removing a file never touches journeys
/// already started (each journey keeps its own copy of its flights and airlines).
@Observable
final class HubLibrary {
    private(set) var files: [HubFile] = []
    /// Identity ids pinned to the top of the Hub screen, in pin order.
    private(set) var pinned: [String] = []
    /// Shipped identities the person removed; they are not reinstalled until "Restore sample hubs".
    private var removedBuiltIns: Set<String> = []
    /// Flights a Captain approved from the Flight Builder (build 19). Kept apart from the hub files and merged
    /// into them, so a newer shipped HCS file never drops them.
    private(set) var approved: [ApprovedFlight] = []

    /// A built flight the Captain approved, and where it belongs.
    struct ApprovedFlight: Codable, Hashable {
        var draft: FlightDraft
        var fileId: String
        var hubId: String
        var airportId: String
        var approvedAt: Date
    }

    private var fileURL: URL { URL.documentsDirectory.appending(path: "avalon-hubs.json") }

    /// What is written to disk.
    private struct Store: Codable {
        var files: [HubFile]
        var pinned: [String]
        var removedBuiltIns: [String]
        var approved: [ApprovedFlight]?
    }

    init() {
        load()
        installBuiltIns()
        applyApproved()
    }

    /// The Captain approves a built flight into a hub (the HCS hub in the MVP).
    /// Build 35: needs the Captain's confirmation, because an approved flight brings its own engine.
    /// Interaction I-03: Approve or reject a built flight.
    func approve(_ draft: FlightDraft, fileId: String, hubId: String, airportId: String,
                 by memberId: String, proof: HumanProof, gate: HumanGate) throws -> String {
        try gate.check(proof, for: .approveFlight(draft, hubId: hubId, airportId: airportId, by: memberId), now: Date())
        approved.removeAll { $0.draft.id == draft.id }
        approved.append(ApprovedFlight(draft: draft, fileId: fileId, hubId: hubId, airportId: airportId, approvedAt: Date()))
        applyApproved()
        save()
        let hub = files.first { $0.id == fileId }?.hubs.first { $0.id == hubId }?.name ?? "the hub"
        return "\(draft.title) approved into \(hub)"
    }

    /// The Captain retires an approved flight: it leaves the hub; journeys already started keep their copy.
    func removeApproved(_ draftId: String) {
        guard let a = approved.first(where: { $0.draft.id == draftId }) else { return }
        approved.removeAll { $0.draft.id == draftId }
        if let i = files.firstIndex(where: { $0.id == a.fileId }) {
            files[i] = FlightPublisher.remove(a.draft, from: files[i])
        }
        save()
    }

    /// Puts the approved flights back into their hubs, after any hub file was replaced.
    private func applyApproved() {
        for a in approved {
            guard let i = files.firstIndex(where: { $0.id == a.fileId }) else { continue }
            files[i] = FlightPublisher.merge(a.draft, hubId: a.hubId, airportId: a.airportId, into: files[i])
        }
    }

    // MARK: Reads

    /// Named identities, pinned first (in pin order), then the rest by name.
    var namedFiles: [HubFile] {
        let named = files.filter { !$0.identity.isShared }
        let pinnedFiles = pinned.compactMap { id in named.first { $0.id == id } }
        let rest = named.filter { !pinned.contains($0.id) }.sorted { $0.identity.name < $1.identity.name }
        return pinnedFiles + rest
    }

    var sharedFiles: [HubFile] { files.filter { $0.identity.isShared } }

    /// True when a provider is pinned to the top of the Hub screen.
    func isPinned(_ identityId: String) -> Bool { pinned.contains(identityId) }

    var allEngines: [EngineDescriptor] { files.flatMap(\.allEngines) }

    // MARK: Changes

    /// Pins or unpins a provider.
    func togglePin(_ identityId: String) {
        if let i = pinned.firstIndex(of: identityId) { pinned.remove(at: i) } else { pinned.insert(identityId, at: 0) }
        save()
    }

    /// Reads and checks a hub file without installing it. Throws with the problems found.
    func readFile(at url: URL) throws -> HubFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try HubFile.fromYAML(String(contentsOf: url, encoding: .utf8))
        let problems = file.problems()
        guard problems.isEmpty else {
            throw TowerError.invalid("This hub file can't be used:\n" + problems.prefix(5).joined(separator: "\n"))
        }
        // Build 34: a hub file can carry engines, so the engine lock applies here too.
        let refusals = file.allEngines.compactMap { EngineTrust.shipped.refusal(for: $0) }
        guard refusals.isEmpty else {
            throw TowerError.invalid("This hub file can't be used:\n" + refusals.prefix(5).joined(separator: "\n"))
        }
        return file
    }

    /// Installs a hub file the person confirmed (build 35). Returns a message for them.
    /// Interaction I-05: Add or replace a hub file.
    func install(_ file: HubFile, by memberId: String, proof: HumanProof, gate: HumanGate) throws -> String {
        try gate.check(proof, for: .importHub(file, by: memberId), now: Date())
        let previous = files.first { $0.id == file.id }
        files.removeAll { $0.id == file.id }
        files.append(file)
        removedBuiltIns.remove(file.id)
        applyApproved()
        save()
        let wings = file.isVerified ? " (verified)" : ""
        if let previous { return "\(file.identity.name)\(wings) replaced: version \(previous.version) to \(file.version)" }
        return "\(file.identity.name)\(wings) added"
    }

    /// Writes the file as YAML to share or edit elsewhere.
    func exportFile(_ file: HubFile) throws -> URL {
        let safe = file.identity.id.replacingOccurrences(of: "[^A-Za-z0-9-]", with: "-", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appending(path: "\(safe)-hub.yaml")
        try file.yaml().write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Removes a hub file. Journeys already started keep their own copy.
    func remove(_ identityId: String) {
        files.removeAll { $0.id == identityId }
        pinned.removeAll { $0 == identityId }
        if SampleCatalog.hubFiles.contains(where: { $0.id == identityId }) { removedBuiltIns.insert(identityId) }
        save()
    }

    /// Puts back the hub files that ship with the app.
    func restoreSamples() {
        removedBuiltIns = []
        for file in SampleCatalog.hubFiles where !files.contains(where: { $0.id == file.id }) { files.append(file) }
        applyApproved()
        save()
    }

    // MARK: Shipped files

    /// Adds the shipped hub files, or updates them when this build has a newer version.
    private func installBuiltIns() {
        var changed = false
        for shipped in SampleCatalog.hubFiles where !removedBuiltIns.contains(shipped.id) {
            if let i = files.firstIndex(where: { $0.id == shipped.id }) {
                // A newer shipped version replaces the installed one.
                if shipped.version.compare(files[i].version, options: .numeric) == .orderedDescending {
                    files[i] = shipped
                    changed = true
                }
            } else {
                files.append(shipped)
                changed = true
            }
        }
        if pinned.isEmpty && !files.isEmpty && !FileManager.default.fileExists(atPath: fileURL.path) {
            pinned = [SampleCatalog.hcsIdentity.id]   // HCS is the default identity
            changed = true
        }
        if changed { save() }
    }

    // MARK: Persistence

    /// Writes the hub files, pins and approved flights to disk.
    private func save() {
        let store = Store(files: files, pinned: pinned, removedBuiltIns: Array(removedBuiltIns), approved: approved)
        if let data = try? JSONEncoder().encode(store) { try? data.write(to: fileURL, options: .atomic) }
    }

    /// Reads them back at launch.
    private func load() {
        guard let data = try? Data(contentsOf: fileURL), let store = try? JSONDecoder().decode(Store.self, from: data) else { return }
        files = store.files
        pinned = store.pinned
        removedBuiltIns = Set(store.removedBuiltIns)
        approved = store.approved ?? []
    }
}
