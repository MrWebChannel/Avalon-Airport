import Foundation
import Observation
import Model
import YAML

/// Flight drafts on this device (build 16). In the MVP they never leave the device until the Pilot or
/// Brigadier sends one to a Captain.
@Observable
final class DraftStore {
    private(set) var drafts: [FlightDraft] = []
    private var url: URL { URL.documentsDirectory.appending(path: "avalon-flight-drafts.json") }

    init() {
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([FlightDraft].self, from: data) {
            drafts = saved.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    func draft(_ id: String) -> FlightDraft? { drafts.first { $0.id == id } }

    @discardableResult
    func create(author: String) -> FlightDraft {
        let now = Date()
        let d = FlightDraft(author: author, waypoints: [DraftWaypoint(title: "Waypoint 1")], createdAt: now, updatedAt: now)
        drafts.insert(d, at: 0)
        save()
        return d
    }

    func update(_ d: FlightDraft) {
        guard let i = drafts.firstIndex(where: { $0.id == d.id }), drafts[i] != d else { return }
        var copy = d
        copy.updatedAt = Date()
        drafts[i] = copy
        save()
    }

    func delete(_ id: String) {
        drafts.removeAll { $0.id == id }
        save()
    }

    /// Writes the flight to a YAML file for the share sheet and marks it sent.
    func exportForCaptain(_ id: String) throws -> URL {
        guard var d = draft(id) else { throw TowerError.notFound("No draft") }
        guard d.emptyWaypoints.isEmpty else {
            throw TowerError.invalid("Every waypoint needs a deliverable. Add a tile to the red waypoint, or delete it.")
        }
        let safe = d.title.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
        let file = URL.temporaryDirectory.appending(path: "\(safe.isEmpty ? "flight" : safe).avflight.yaml")
        try d.yaml().write(to: file, atomically: true, encoding: .utf8)
        d.status = .sent
        update(d)
        return file
    }

    private func save() {
        if let data = try? JSONEncoder().encode(drafts) { try? data.write(to: url, options: .atomic) }
    }
}
