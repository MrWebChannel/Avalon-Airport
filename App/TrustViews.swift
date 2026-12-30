// Map
// Does: Provider trust: each airline's tier in each hub, always with its flight count.
// Domain: TrustProfile, TrustTier
// Interactions: I-23

import SwiftUI
import Model
import Engine
import Visuals

// Build 32: Trust Engine results in the app. Tiers only (New blue, Training brown, Fine bronze, Good silver,
// Great gold), always with the flight count, per Hub. Computed on this device from its journeys.

extension TrustTier {
    var color: Color {
        switch self {
        case .new: return Color(red: 0.24, green: 0.55, blue: 0.99)       // blue
        case .training: return Color(red: 0.55, green: 0.38, blue: 0.22)  // brown
        case .fine: return Color(red: 0.80, green: 0.50, blue: 0.20)      // bronze
        case .good: return Color(red: 0.75, green: 0.77, blue: 0.80)      // silver
        case .great: return AvalonPalette.gold                            // gold
        }
    }
}

extension AppModel {
    /// Every provider's standing, per hub, from the journeys and Stamps on this device.
    var trustProfiles: [TrustProfile] {
        TrustEngine.profiles(sources: towers.map(\.trustSource), stamps: passport.stamps)
    }

    /// The standing of the airline operating a leg, in its journey's hub.
    func trust(airlineId: String?, hubId: String?) -> TrustProfile? {
        guard let airlineId else { return nil }
        return trustProfiles.first { $0.subjectId == airlineId && $0.hubId == (hubId ?? "default") }
    }
}

/// "Good · 12 flights", in the tier's colour.
struct TrustBadge: View {
    let profile: TrustProfile
    var compact = false
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "shield.lefthalf.filled")
            Text(compact ? "\(profile.overall.title) · \(profile.flights)" : profile.label)
        }
        .font(.system(size: compact ? 10 : 11, weight: .heavy))
        .foregroundStyle(profile.overall.color)
        .padding(.horizontal, 7).padding(.vertical, 2)
        .overlay(Capsule().stroke(profile.overall.color.opacity(0.7), lineWidth: 1))
        .accessibilityLabel("Trust \(profile.overall.title), \(profile.flights) flights")
    }
}

/// Hub → Provider trust: everyone on this device's journeys, by hub.
struct TrustView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let profiles = model.trustProfiles
        let hubs = Dictionary(grouping: profiles, by: \.hubId)
        List {
            Section {
                Text("Trust = (Credibility + Reliability + Intimacy) ÷ Self-Orientation. Shown as tiers, never numbers, always with the flight count, and per hub.")
                    .font(.callout)
                HStack(spacing: 6) {
                    ForEach(TrustTier.allCases, id: \.self) { tier in
                        Text(tier.title).font(.caption2.bold()).foregroundStyle(tier.color)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .overlay(Capsule().stroke(tier.color.opacity(0.7)))
                    }
                }
            } footer: {
                Text("New means not enough flights yet (\(TrustTier.minimumFlights) completed): neutral, not a judgment. Computed on this device from its journeys; once flight summaries travel through Jet-Stream, it will cover every Captain.")
            }
            if profiles.isEmpty {
                Text("No providers yet. Start a journey from a hub.").foregroundStyle(.secondary)
            }
            ForEach(hubs.keys.sorted(), id: \.self) { hubId in
                Section(hubName(hubId)) {
                    ForEach(hubs[hubId] ?? []) { p in TrustRow(profile: p) }
                }
            }
        }
        .navigationTitle("Provider trust")
    }

    private func hubName(_ id: String) -> String {
        model.hubs.files.flatMap(\.hubs).first { $0.id == id }?.name ?? id
    }
}

/// One airline's tier and its four parts.
struct TrustRow: View {
    let profile: TrustProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                NamePicture(name: profile.subjectName, size: 30, kind: .firm)
                Text(profile.subjectName).font(.headline)
                Spacer()
                TrustBadge(profile: profile)
            }
            HStack(spacing: 6) {
                component("Credibility", profile.credibility)
                component("Reliability", profile.reliability)
                component("Intimacy", profile.intimacy)
                component("Self-orientation", profile.selfOrientation)
            }
            if profile.abandonments > 0 {
                Text("\(profile.abandonments) abandoned flight\(profile.abandonments == 1 ? "" : "s") in the last 12 months")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func component(_ name: String, _ tier: TrustTier) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            Text(tier.title).font(.caption2.bold()).foregroundStyle(tier.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
