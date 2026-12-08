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

    private var fileURL: URL { URL.documentsDirectory.appending(path: "avalon-hubs.json") }

    private struct Store: Codable {
        var files: [HubFile]
        var pinned: [String]
        var removedBuiltIns: [String]
    }

    init() {
        load()
        installBuiltIns()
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

    func isPinned(_ identityId: String) -> Bool { pinned.contains(identityId) }

    var allEngines: [EngineDescriptor] { files.flatMap(\.allEngines) }

    // MARK: Changes

    func togglePin(_ identityId: String) {
        if let i = pinned.firstIndex(of: identityId) { pinned.remove(at: i) } else { pinned.insert(identityId, at: 0) }
        save()
    }

    /// Reads a hub file and installs it. Returns a message for the person, or throws with the problems found.
    func importFile(at url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try HubFile.fromYAML(String(contentsOf: url, encoding: .utf8))
        let problems = file.problems()
        guard problems.isEmpty else {
            throw TowerError.invalid("This hub file can't be used:\n" + problems.prefix(5).joined(separator: "\n"))
        }
        let previous = files.first { $0.id == file.id }
        files.removeAll { $0.id == file.id }
        files.append(file)
        removedBuiltIns.remove(file.id)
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

    func remove(_ identityId: String) {
        files.removeAll { $0.id == identityId }
        pinned.removeAll { $0 == identityId }
        if SampleCatalog.hubFiles.contains(where: { $0.id == identityId }) { removedBuiltIns.insert(identityId) }
        save()
    }

    func restoreSamples() {
        removedBuiltIns = []
        for file in SampleCatalog.hubFiles where !files.contains(where: { $0.id == file.id }) { files.append(file) }
        save()
    }

    // MARK: Shipped files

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

    private func save() {
        let store = Store(files: files, pinned: pinned, removedBuiltIns: Array(removedBuiltIns))
        if let data = try? JSONEncoder().encode(store) { try? data.write(to: fileURL, options: .atomic) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL), let store = try? JSONDecoder().decode(Store.self, from: data) else { return }
        files = store.files
        pinned = store.pinned
        removedBuiltIns = Set(store.removedBuiltIns)
    }
}
