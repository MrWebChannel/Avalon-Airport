// Map
// Does: Keeps the public flight lists prepared on this device, where each is published, and the lists being followed.
// Domain: FlightList, FlightOffering, Airport
// Interactions: I-50

import CryptoKit
import Foundation
import Observation
import Model
import Engine
import JetStream

/// Build 48. One draft per airport. Nothing leaves the device until the person publishes it.
@Observable
final class FlightListStore {
    /// The list prepared for one airport.
    struct Draft: Codable, Hashable {
        /// Random, and the last part of the public address.
        var listId = UUID().uuidString.lowercased()
        var offerings: [FlightOffering] = []
        var publishedAt: Date?
        /// Fingerprint of what was published last, to tell when there are changes.
        var publishedDigest: String?
        /// Build 49: this airport's number for Stripe's notices, made when payments are set up.
        var paymentId: String?
        /// The server confirmed that a signing secret is stored.
        var paymentsOn: Bool?
        var payments: PaymentAccount? { paymentsOn == true ? paymentId.map { PaymentAccount(id: $0) } : nil }
    }

    private(set) var drafts: [String: Draft] = [:]
    /// Addresses people typed in for airports whose hub file has none.
    private(set) var followed: [String: String] = [:]
    var errorMessage: String?

    /// What is written to disk.
    private struct Store: Codable { var drafts: [String: Draft]; var followed: [String: String] }
    private var fileURL: URL { URL.documentsDirectory.appending(path: "avalon-flight-lists.json") }

    init() {
        guard let store = SavedFile.loadJSON(Store.self, from: fileURL) else { return }
        drafts = store.drafts; followed = store.followed
    }

    /// Two hub files may use the same airport id, so both are part of the key.
    static func key(_ fileId: String, _ airport: Airport) -> String { "\(fileId)/\(airport.id)" }

    /// The draft for an airport, or an empty one.
    func draft(_ key: String) -> Draft { drafts[key] ?? Draft() }

    /// Changes a draft and saves it.
    func edit(_ key: String, _ change: (inout Draft) -> Void) {
        var draft = draft(key)
        change(&draft)
        drafts[key] = draft
        save()
    }

    /// Fingerprint of a list as it would be published.
    static func digest(_ list: FlightList) -> String {
        ((try? list.json()).map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }) ?? ""
    }

    /// Where to read an airport's list: its hub file, an address typed in, or the one published from this device.
    func address(for airport: Airport) -> URL? {
        FlightList.webAddress(airport.flightList) ?? FlightList.webAddress(followed[airport.id])
            ?? drafts.first { $0.key.hasSuffix("/\(airport.id)") && $0.value.publishedAt != nil }.map { JetStream.flightListAddress($0.value.listId) }
    }

    /// Follows a list by its address. Empty stops following.
    func follow(_ text: String, for airport: Airport) {
        followed[airport.id] = FlightList.webAddress(text)?.absoluteString
        save()
    }

    /// Reads a public list. No account and no key are sent.
    /// Interaction I-50: Read an airport's upcoming flights.
    func read(_ address: URL) async throws -> FlightList {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw TowerError.notFound("There is no flight list at that address") }
        guard data.count <= 1_000_000 else { throw TowerError.invalid("That flight list is too large") }
        return try FlightList.fromJSON(data)
    }

    private func save() {
        do { try SavedFile.writeJSON(Store(drafts: drafts, followed: followed), to: fileURL) }
        catch { errorMessage = "Your flight list couldn't be saved. \(error.localizedDescription)" }
    }
}
