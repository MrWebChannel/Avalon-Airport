// Map
// Does: Payment links and tickets: what makes a link a Stripe payment link, and the code that proves a ticket is yours.
// Domain: FlightTicket, PaymentAccount
// Interactions: none

import Foundation

// Build 49. Every airport brings its own Stripe account; Avalon never holds a Stripe key and never touches the money.
// A ticket starts as a random code on the buyer's device. Only the code's fingerprint goes to Stripe and comes back
// as "paid", so neither Stripe nor Avalon's server holds the code itself, and Avalon's server never learns who paid.

/// Where payments for a flight list are confirmed. Public: it only says which notices belong to this airport.
public struct PaymentAccount: Codable, Hashable, Sendable {
    public var provider: String
    public var id: String
    public init(id: String, provider: String = "stripe") { self.id = id; self.provider = provider }
}

/// Stripe payment links.
public enum StripeLink {
    /// True for Stripe's own payment pages. A link on another address still works as an ordinary booking link.
    public static func isPayment(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https" else { return false }
        return ["buy.stripe.com", "book.stripe.com", "donate.stripe.com"].contains(url.host()?.lowercased() ?? "") && url.path().count > 1
    }
    /// True for a practice link: no money moves.
    public static func isTest(_ url: URL) -> Bool { url.path().hasPrefix("/test_") }

    /// The link with this ticket's fingerprint, which Stripe hands back when it is paid.
    public static func address(_ url: URL, for ticket: FlightTicket) -> URL? {
        guard isPayment(url), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "client_reference_id" } + [URLQueryItem(name: "client_reference_id", value: ticket.mark)]
        return parts.url
    }
}

/// Where a ticket stands.
public enum TicketStatus: String, Codable, Sendable {
    /// The payment page was opened; nothing confirmed yet.
    case started
    case paid, refunded
    /// For people to read.
    public var title: String {
        switch self {
        case .started: return "Not paid yet"
        case .paid: return "Paid"
        case .refunded: return "Refunded"
        }
    }
}

/// A ticket for one public flight. Kept on the buyer's device only.
public struct FlightTicket: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// The secret half. Never sent anywhere.
    public var code: String
    public var offering: FlightOffering
    public var host: String
    public var airline: String?
    public var account: PaymentAccount
    public var startedAt: Date
    public var status: TicketStatus = .started
    /// Paid with a practice link or card: no money moved.
    public var isTest: Bool = false
    public var checkedAt: Date?

    /// A new ticket, before paying. Nil when this flight isn't sold through Stripe.
    public init?(for offering: FlightOffering, in list: FlightList, at now: Date) {
        guard offering.canBook, StripeLink.isPayment(offering.link), let account = list.payments, account.provider == "stripe", UUID(uuidString: account.id) != nil else { return nil }
        var random = SystemRandomNumberGenerator()   // cryptographically secure on Apple devices
        id = UUID().uuidString
        code = (0..<4).map { _ in String(format: "%016llx", UInt64.random(in: .min ... .max, using: &random)) }.joined()
        self.offering = offering; host = list.airport.name; airline = list.airlineName(offering); self.account = account; startedAt = now
        isTest = offering.link.map(StripeLink.isTest) ?? false
    }

    /// What Stripe and the server see instead of the code.
    public var fingerprint: String { Hashing.sha256(code) }
    /// Build 51: the fingerprint and which flight it is for, so the right flight loses a seat when it is paid.
    public var mark: String { "\(fingerprint)_\(offering.id)" }
    /// Where to pay.
    public var paymentPage: URL? { offering.link.flatMap { StripeLink.address($0, for: self) } }

    /// Build 50: takes over a delay, a new date or a cancellation from the airport's list. What was bought stays as it was.
    public mutating func follow(_ latest: FlightOffering) {
        guard latest.id == offering.id else { return }
        offering.start = latest.start; offering.end = latest.end; offering.timeZone = latest.timeZone
        offering.delayedTo = latest.delayedTo; offering.boardingMinutes = latest.boardingMinutes
        offering.status = latest.status; offering.place = latest.place
    }

    /// Takes over the server's answer. No answer means nothing was confirmed, which never undoes a confirmed payment.
    public mutating func update(status answer: String?, test: Bool, at now: Date) {
        checkedAt = now
        guard let answer = answer.flatMap(TicketStatus.init(rawValue:)), answer != .started else { return }
        status = answer; isTest = test
    }
}
