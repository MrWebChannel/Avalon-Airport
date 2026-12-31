// Map
// Does: The public list of an Airport's upcoming flights, as websites and the web widget read it, with its checks.
// Domain: FlightList, FlightOffering, PaymentAccount
// Interactions: none

import Foundation

// Build 48. A Flight in a hub file is the service. An offering is one public occasion of it: a date, a place, a
// price, a video, a booking link. The list is public by nature, so it never holds passengers, contacts, journeys or
// anything from Jet-Stream. The format is the one the web widget reads (web/flight-widget), `avalon-flights/1`.

/// Whether people can still book.
public enum OfferingStatus: String, Codable, CaseIterable, Sendable {
    case open, full, cancelled
    /// For people to read.
    public var title: String { rawValue.capitalized }
}

/// One public occasion of a flight.
public struct FlightOffering: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var airlineId: String?
    public var title: String
    public var description: String?
    /// Nil: people can start any time.
    public var start: Date?
    public var end: Date?
    /// The clock on the wall where it happens.
    public var timeZone: String?
    /// What the public may know. A private address is written as "address after booking".
    public var place: String?
    public var price: String?
    public var seatsLeft: Int?
    public var status: OfferingStatus?
    public var image: String?
    public var imageAlt: String?
    public var video: String?
    /// Where people book or pay.
    public var url: String?
    public var button: String?

    public init(id: String = UUID().uuidString, airlineId: String? = nil, title: String, description: String? = nil, start: Date? = nil,
                end: Date? = nil, timeZone: String? = nil, place: String? = nil, price: String? = nil, seatsLeft: Int? = nil,
                status: OfferingStatus? = .open, image: String? = nil, imageAlt: String? = nil, video: String? = nil, url: String? = nil,
                button: String? = nil) {
        self.id = id; self.airlineId = airlineId; self.title = title; self.description = description; self.start = start; self.end = end
        self.timeZone = timeZone; self.place = place; self.price = price; self.seatsLeft = seatsLeft; self.status = status
        self.image = image; self.imageAlt = imageAlt; self.video = video; self.url = url; self.button = button
    }

    /// True once it is over.
    public func isOver(at now: Date) -> Bool { start.map { (end ?? $0) <= now } ?? false }
    public var canBook: Bool { (status ?? .open) == .open && seatsLeft != 0 && link != nil }
    /// The booking link, only when it is a safe web address.
    public var link: URL? { FlightList.webAddress(url) }

    /// Trimmed, with empty fields left out.
    public func cleaned() -> FlightOffering {
        /// Trims one field and drops it when nothing is left.
        func clean(_ text: String?, _ max: Int = 200) -> String? {
            guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return String(t.prefix(max))
        }
        var o = self
        o.title = clean(title, 140) ?? ""; o.description = clean(description, 2_000); o.place = clean(place); o.price = clean(price, 60)
        o.image = clean(image, 2_000); o.imageAlt = clean(imageAlt); o.video = clean(video, 2_000); o.url = clean(url, 2_000); o.button = clean(button, 40)
        o.seatsLeft = seatsLeft.map { max($0, 0) }
        if start == nil { o.end = nil; o.timeZone = nil }
        return o
    }

    /// What has to be fixed before it can be published.
    public func problems() -> [String] {
        let name = title.trimmingCharacters(in: .whitespaces).isEmpty ? "A flight without a name" : title
        var out: [String] = []
        if title.trimmingCharacters(in: .whitespaces).isEmpty { out.append("A flight needs a name") }
        if let start, let end, end <= start { out.append("\(name): it ends before it starts") }
        for (what, link) in [("booking link", url), ("picture", image), ("video", video)] where !(link ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            if FlightList.webAddress(link) == nil { out.append("\(name): the \(what) must start with https://") }
        }
        if let video, let address = FlightList.webAddress(video), !FlightList.isVideo(address) {
            out.append("\(name): the video must be on YouTube or Vimeo, or an .mp4, .m4v, .mov or .webm file")
        }
        return out
    }
}

/// The whole list, as it is published.
public struct FlightList: Codable, Hashable, Sendable {
    /// Whose flights these are.
    public struct Host: Codable, Hashable, Sendable { public var id: String; public var name: String; public var summary: String? }
    /// An airline's public name.
    public struct Carrier: Codable, Hashable, Sendable { public var id: String; public var name: String }

    public static let currentFormat = "avalon-flights/1"
    public static let maxFlights = 200

    public var format: String
    public var airport: Host
    public var airlines: [Carrier]
    public var flights: [FlightOffering]
    /// Build 49: set when this airport confirms payments through its own Stripe.
    public var payments: PaymentAccount?

    /// The list to publish: cleaned, without what is over, and with only the airlines that fly.
    public init(airport: Airport, airlines: [Airline], offerings: [FlightOffering], payments: PaymentAccount? = nil, at now: Date) {
        let flights = offerings.map { $0.cleaned() }.filter { !$0.isOver(at: now) }
            .sorted { ($0.start ?? .distantFuture, $0.title) < ($1.start ?? .distantFuture, $1.title) }
        format = Self.currentFormat
        self.airport = Host(id: airport.id, name: airport.name, summary: airport.summary)
        self.airlines = airlines.filter { a in flights.contains { $0.airlineId == a.id } }.map { Carrier(id: $0.id, name: $0.displayName) }
        self.flights = flights
        self.payments = payments
    }

    /// What has to be fixed before it can be published.
    public func problems() -> [String] {
        (flights.count > Self.maxFlights ? ["A list holds up to \(Self.maxFlights) flights"] : [])
            + (Set(flights.map(\.id)).count < flights.count ? ["Two flights share an id"] : []) + flights.flatMap { $0.problems() }
    }

    /// What is still ahead, soonest first; flights without a date come last.
    public func upcoming(at now: Date) -> [FlightOffering] {
        flights.filter { !$0.isOver(at: now) }.sorted { ($0.start ?? .distantFuture, $0.title) < ($1.start ?? .distantFuture, $1.title) }
    }

    /// The airline's name for one offering.
    public func airlineName(_ offering: FlightOffering) -> String? { airlines.first { $0.id == offering.airlineId }?.name }

    // MARK: The file

    /// Exactly what is published. The same list always gives the same text.
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Reads a published list. Refuses anything that isn't one.
    public static func fromJSON(_ data: Data) throws -> FlightList {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { d in
            let text = try d.singleValueContainer().decode(String.self)
            let full = ISO8601DateFormatter(), exact = ISO8601DateFormatter(), day = ISO8601DateFormatter()
            exact.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            day.formatOptions = [.withFullDate]; day.timeZone = .current
            guard let date = full.date(from: text) ?? exact.date(from: text) ?? day.date(from: text) else { throw TowerError.invalid("A date in the list can't be read") }
            return date
        }
        guard let list = try? decoder.decode(FlightList.self, from: data), list.format == currentFormat else {
            throw TowerError.invalid("That address doesn't hold an Avalon flight list")
        }
        return list
    }

    // MARK: Links

    /// An https web address, or nil for anything else.
    public static func webAddress(_ text: String?) -> URL? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), let url = URL(string: text),
              url.scheme?.lowercased() == "https", let host = url.host(), host.contains(".") else { return nil }
        return url
    }

    /// True for the videos the widget can play.
    public static func isVideo(_ url: URL) -> Bool {
        var host = (url.host() ?? "").lowercased()
        for prefix in ["www.", "m."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count) }
        return ["youtube.com", "youtu.be", "youtube-nocookie.com", "vimeo.com", "player.vimeo.com"].contains(host)
            || ["mp4", "m4v", "mov", "webm"].contains(url.pathExtension.lowercased())
    }

    /// The code to paste into a website. The widget reads the list from its address, so the website updates by itself.
    public static func widgetCode(for address: URL) -> String {
        """
        <avalon-flights src="\(address.absoluteString)"></avalon-flights>
        <script async src="https://cdn.jsdelivr.net/gh/MrWebChannel/Avalon-Airport@main/web/flight-widget/avalon-flights.js"></script>
        """
    }
}
