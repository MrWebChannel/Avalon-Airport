// Map
// Does: The build number badge, and colors every app shares.
// Domain: none
// Interactions: none

#if canImport(SwiftUI)
import SwiftUI
import Model

// Shared SwiftUI pieces for every Avalon app (iPhone, iPad, Apple TV, Apple Watch, widgets).
// Kept minimal for now; the designed components from the Miro mockups move here in later builds.

/// The colors of the splash screen, shared so every device looks like the same airport.
public enum AvalonColors {
    public static let night = Color(red: 0.05, green: 0.14, blue: 0.32)
}

/// "Build 10" plus core and schema, so the owner can see which build runs on every device.
public struct BuildBadge: View {
    public var compact: Bool

    public init(compact: Bool = false) { self.compact = compact }

    public var body: some View {
        VStack(spacing: 4) {
            Text("Build \(AvalonVersion.build)")
                .font(compact ? .headline.monospacedDigit() : .title.bold().monospacedDigit())
            if !compact {
                Text("Core \(AvalonVersion.core) · Schema \(AvalonVersion.schema)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// One row of shared data: a title and a short detail line.
public struct SummaryRow: View {
    public var title: String
    public var detail: String
    public var systemImage: String

    public init(_ title: String, detail: String, systemImage: String) {
        self.title = title; self.detail = detail; self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}
#endif
