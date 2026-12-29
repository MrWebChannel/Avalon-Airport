// Map
// Does: An airline's trust tier in one hub.
// Domain: TrustProfile, TrustTier
// Interactions: I-23

import Foundation

// Build 32: the Trust Engine's results (see "Trust Engine" in spec/domain-model.md).
// Trust = (Credibility + Reliability + Intimacy) / Self-Orientation, after Maister, Green and Galford.
// Shown as tiers, never numbers, always with the flight count, per Hub. The Passport holds results only;
// the Trust Engine (Engine module) computes these from journeys and their event logs.

/// The tiers, from New to Great. Always shown with the number of flights.
public enum TrustTier: String, Codable, CaseIterable, Comparable, Sendable {
    /// Not enough flights yet: neutral, not a judgment.
    case new
    case training, fine, good, great

    public var title: String { rawValue.capitalized }

    /// Colour name (blue, brown, bronze, silver, gold); the app maps it to a colour.
    public var colorName: String {
        switch self {
        case .new: return "blue"
        case .training: return "brown"
        case .fine: return "bronze"
        case .good: return "silver"
        case .great: return "gold"
        }
    }

    private var order: Int { TrustTier.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: TrustTier, b: TrustTier) -> Bool { a.order < b.order }

    /// Minimum completed flights before a member gets a tier other than New.
    public static let minimumFlights = 3

    /// The tier for a 0...1 score (higher is better), once there are enough flights.
    public static func tier(score: Double, flights: Int) -> TrustTier {
        guard flights >= minimumFlights else { return .new }
        switch score {
        case ..<0.45: return .training
        case ..<0.60: return .fine
        case ..<0.75: return .good
        default: return .great
        }
    }
}

/// One member's standing in one Hub (for now, members are the airlines on this device's journeys).
public struct TrustProfile: Identifiable, Hashable, Sendable {
    public var id: String { "\(subjectId)@\(hubId)" }
    public var subjectId: String
    public var subjectName: String
    public var hubId: String
    /// Completed flights in this hub (landed or closed legs they operated).
    public var flights: Int
    public var credibility: TrustTier
    public var reliability: TrustTier
    public var intimacy: TrustTier
    /// Shown the same way (Great = little self-orientation, i.e. their actions serve the outcome).
    public var selfOrientation: TrustTier
    public var overall: TrustTier
    /// Abandonments that count (after the grace rules), over the last 12 months.
    public var abandonments: Int

    /// "Good · 12 flights"
    public var label: String { "\(overall.title) · \(flights) flight\(flights == 1 ? "" : "s")" }

    public init(subjectId: String, subjectName: String, hubId: String, flights: Int, credibility: TrustTier,
                reliability: TrustTier, intimacy: TrustTier, selfOrientation: TrustTier, overall: TrustTier, abandonments: Int) {
        self.subjectId = subjectId; self.subjectName = subjectName; self.hubId = hubId; self.flights = flights
        self.credibility = credibility; self.reliability = reliability; self.intimacy = intimacy
        self.selfOrientation = selfOrientation; self.overall = overall; self.abandonments = abandonments
    }
}
