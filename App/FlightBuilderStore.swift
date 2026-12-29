// Map
// Does: Keeps the flights someone is building, sends one to a Captain, and records the reply.
// Domain: FlightDraft, FlightReply
// Interactions: I-01, I-02, I-04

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

    /// One flight being built, by id.
    func draft(_ id: String) -> FlightDraft? { drafts.first { $0.id == id } }

    /// Starts a new flight with one empty waypoint.
    @discardableResult
    func create(author: String) -> FlightDraft {
        let now = Date()
        let d = FlightDraft(author: author, waypoints: [DraftWaypoint(title: "Waypoint 1")], createdAt: now, updatedAt: now)
        drafts.insert(d, at: 0)
        save()
        return d
    }

    /// Saves an edit to a flight being built.
    /// Interaction I-01: Build a flight.
    func update(_ d: FlightDraft) {
        guard let i = drafts.firstIndex(where: { $0.id == d.id }), drafts[i] != d else { return }
        var copy = d
        copy.updatedAt = Date()
        drafts[i] = copy
        save()
    }

    /// Deletes a flight being built.
    func delete(_ id: String) {
        drafts.removeAll { $0.id == id }
        save()
    }

    /// Writes the flight to a YAML file for the share sheet and marks it sent.
    /// Interaction I-02: Send a built flight to a Captain.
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

    /// Build 30: the Captain's reply file was opened here. Marks the draft and says what happened.
    /// Interaction I-04: Read the Captain's reply.
    func apply(_ reply: FlightReply) -> String {
        guard var d = draft(reply.draftId) else {
            return "A reply about \(reply.flightTitle), but that flight isn't on this device."
        }
        d.reply = reply
        d.status = reply.decision == .approved ? .approved : .rejected
        update(d)
        switch reply.decision {
        case .approved: return "\(reply.answeredBy) approved \(reply.flightTitle)."
        case .rejected: return "\(reply.answeredBy) rejected \(reply.flightTitle): \(reply.reason?.rawValue.lowercased() ?? "no reason given"). Open it to see the note, fix it and send it again."
        }
    }

    /// Writes the drafts to disk.
    private func save() {
        if let data = try? JSONEncoder().encode(drafts) { try? data.write(to: url, options: .atomic) }
    }
}
