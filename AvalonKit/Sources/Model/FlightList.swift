// Map
// Does: The public list of an Airport's upcoming flights, as websites and the web widget read it, with its checks.
// Domain: FlightList, FlightOffering, BoardState, PaymentAccount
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

/// Build 51: who may see a flight. Private ones never leave the device; the server refuses anything not marked public.
public enum OfferingVisibility: String, Codable, Sendable {
    case isPrivate = "private"
    case isPublic = "public"
}

/// Build 50: what the board says about a flight right now. Worked out from its times, so it is never out of date.
public enum BoardState: String, Codable, CaseIterable, Sendable {
    case anyTime, onTime, delayed, boarding, underWay, cancelled
    /// For people to read.
    public var title: String {
        switch self {
        case .anyTime: return "Any time"
        case .onTime: return "On time"
        case .delayed: return "Delayed"
        case .boarding: return "Boarding"
        case .underWay: return "Under way"
        case .cancelled: return "Cancelled"
        }
    }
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
    /// Build 50: the new starting time, when it is delayed. `start` stays the planned one.
    public var delayedTo: Date?
    /// Build 50: how long before the start people can come in.
    public var boardingMinutes: Int?
    /// Build 50: how many seats there are, so the board can show them running out.
    public var seats: Int?
    /// Build 51: nil in lists from before; everything on those was meant to be public.
    public var visibility: OfferingVisibility?

    public init(id: String = UUID().uuidString, airlineId: String? = nil, title: String, description: String? = nil, start: Date? = nil,
                end: Date? = nil, timeZone: String? = nil, place: String? = nil, price: String? = nil, seatsLeft: Int? = nil,
                status: OfferingStatus? = .open, image: String? = nil, imageAlt: String? = nil, video: String? = nil, url: String? = nil,
                button: String? = nil, delayedTo: Date? = nil, boardingMinutes: Int? = nil, seats: Int? = nil,
                visibility: OfferingVisibility? = nil) {
        self.visibility = visibility
        self.seats = seats; self.delayedTo = delayedTo; self.boardingMinutes = boardingMinutes
        self.id = id; self.airlineId = airlineId; self.title = title; self.description = description; self.start = start; self.end = end
        self.timeZone = timeZone; self.place = place; self.price = price; self.seatsLeft = seatsLeft; self.status = status
        self.image = image; self.imageAlt = imageAlt; self.video = video; self.url = url; self.button = button
    }

    /// When it really starts: the new time if it is delayed.
    public var startsAt: Date? { delayedTo ?? start }
    /// When it really ends. A delay moves the end by as much as the start.
    public var endsAt: Date? {
        guard let start, let end, let delayedTo else { return end }
        return end.addingTimeInterval(delayedTo.timeIntervalSince(start))
    }
    /// When boarding opens.
    public var boardsAt: Date? { startsAt?.addingTimeInterval(-60 * Double(boardingMinutes ?? 0)) }

    /// True once it is over.
    public func isOver(at now: Date) -> Bool { startsAt.map { (endsAt ?? $0) <= now } ?? false }

    public var isPrivate: Bool { visibility == .isPrivate }

    /// What the board says at this moment.
    public func board(at now: Date) -> BoardState {
        if status == .cancelled { return .cancelled }
        guard let startsAt, let boardsAt else { return .anyTime }
        if now >= startsAt { return .underWay }
        if now >= boardsAt { return .boarding }
        return delayedTo == nil ? .onTime : .delayed
    }

    /// "Boards in 3 days 4 hours". Nil when there is nothing to wait for.
    public func countdown(at now: Date) -> String? {
        guard [.onTime, .delayed].contains(board(at: now)), let boardsAt else { return nil }
        return "\((boardingMinutes ?? 0) > 0 ? "Boards" : "Starts") in \(Self.length(boardsAt.timeIntervalSince(now)))"
    }

    /// "3 days 4 hours", "5 hours 10 min" or "12 min".
    static func length(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60), days = minutes / 1_440, hours = minutes / 60 % 24
        /// "1 day", "2 days".
        func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        if days > 0 { return count(days, "day") + (hours > 0 ? " " + count(hours, "hour") : "") }
        if hours > 0 { return count(hours, "hour") + (minutes % 60 > 0 ? " \(minutes % 60) min" : "") }
        return minutes > 0 ? "\(minutes) min" : "less than a minute"
    }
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
        o.seats = seats.flatMap { $0 > 0 ? $0 : nil }
        o.seatsLeft = (seatsLeft ?? o.seats).map { max($0, 0) }   // all of them, until someone says otherwise
        if start == nil { o.end = nil; o.timeZone = nil; o.delayedTo = nil; o.boardingMinutes = nil }
        o.boardingMinutes = o.boardingMinutes.map { min(max($0, 0), 1_440) }
        return o
    }

    /// As it goes out: cleaned, and saying that it is public.
    func asPublic() -> FlightOffering {
        var copy = cleaned()
        copy.visibility = .isPublic
        return copy
    }

    /// What has to be fixed before it can be published.
    public func problems() -> [String] {
        let name = title.trimmingCharacters(in: .whitespaces).isEmpty ? "A flight without a name" : title
        var out: [String] = []
        if title.trimmingCharacters(in: .whitespaces).isEmpty { out.append("A flight needs a name") }
        if let start, let end, end <= start { out.append("\(name): it ends before it starts") }
        if let start, let delayedTo, delayedTo <= start { out.append("\(name): the new time must be later than the planned one") }
        if let seats, let seatsLeft, seatsLeft > seats { out.append("\(name): more seats left than there are") }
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

    /// The list to publish: cleaned, without what is private or over, and with only the airlines that fly.
    public init(airport: Airport, airlines: [Airline], offerings: [FlightOffering], payments: PaymentAccount? = nil, at now: Date) {
        // Private flights stay here. The rest say that they are public, which the server insists on.
        let open: [FlightOffering] = offerings.filter { !$0.isPrivate && !$0.isOver(at: now) }.map { $0.asPublic() }
        let flights = open.sorted(by: Self.sooner)
        format = Self.currentFormat
        self.airport = Host(id: airport.id, name: airport.name, summary: airport.summary)
        self.airlines = airlines.filter { a in flights.contains { $0.airlineId == a.id } }.map { Carrier(id: $0.id, name: $0.displayName) }
        self.flights = flights
        self.payments = payments
    }

    /// Soonest first; flights without a date last.
    private static func sooner(_ a: FlightOffering, _ b: FlightOffering) -> Bool {
        let first = a.startsAt ?? Date.distantFuture, second = b.startsAt ?? Date.distantFuture
        return first == second ? a.title < b.title : first < second
    }

    /// What has to be fixed before it can be published.
    public func problems() -> [String] {
        (flights.count > Self.maxFlights ? ["A list holds up to \(Self.maxFlights) flights"] : [])
            + (Set(flights.map(\.id)).count < flights.count ? ["Two flights share an id"] : []) + flights.flatMap { $0.problems() }
    }

    /// What is still ahead, soonest first; flights without a date come last.
    public func upcoming(at now: Date) -> [FlightOffering] {
        flights.filter { !$0.isOver(at: now) }.sorted(by: Self.sooner)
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
