// Map
// Does: Home Screen widgets: the next leg, and your moves.
// Domain: WatchSnapshot
// Interactions: I-35

import WidgetKit
import SwiftUI
import Model
import Visuals

// Build 33: Home Screen and Lock Screen widgets (iPhone and iPad; Lock Screen widgets also appear in the
// Smart Stack). Glanceable, read-only: next leg, what's waiting on you, Forms to sign. They read the same
// WatchSnapshot the Apple Watch uses, which the app writes to the shared App Group container after every
// change. Until the App Group is turned on (it needs the Apple developer account), the widgets show the
// sample journeys. The Tank budget is never included.

/// Reads the summary the app wrote, or a sample.
enum WidgetData {
    static let appGroup = "group.studio.hcs.avalon"
    static let fileName = "widget-snapshot.json"

    /// The app's latest snapshot, or the sample when there is none (or no App Group yet).
    static func load() -> (snapshot: WatchSnapshot, live: Bool) {
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup),
           let data = try? Data(contentsOf: dir.appending(path: fileName)) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let snapshot = try? decoder.decode(WatchSnapshot.self, from: data) { return (snapshot, true) }
        }
        return (.sample(), false)
    }
}

/// The widgets on offer.
@main
struct AvalonWidgets: WidgetBundle {
    var body: some Widget {
        NextLegWidget()
        YourMovesWidget()
    }
}

/// What a widget shows at one moment.
struct AvalonEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot
    let live: Bool

    /// Waiting on the Captain (inner ring) across journeys.
    var yourMoves: [WatchWaiting] { snapshot.journeys.flatMap { $0.waiting.filter { $0.ring == .inner } } }
    /// The journey whose next leg is most urgent: held up first, then soonest.
    var focus: WatchJourney? {
        snapshot.journeys.filter { $0.nextLeg != nil }.sorted {
            let a = $0.nextLeg?.holdingParty != nil, b = $1.nextLeg?.holdingParty != nil
            if a != b { return a }
            return ($0.nextLeg?.eta ?? .distantFuture) < ($1.nextLeg?.eta ?? .distantFuture)
        }.first
    }
}

/// Tells iOS what to show and when to look again.
struct AvalonProvider: TimelineProvider {
    func placeholder(in context: Context) -> AvalonEntry {
        AvalonEntry(date: .now, snapshot: .sample(), live: false)
    }
    func getSnapshot(in context: Context, completion: @escaping (AvalonEntry) -> Void) {
        let d = WidgetData.load()
        completion(AvalonEntry(date: .now, snapshot: d.snapshot, live: d.live))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AvalonEntry>) -> Void) {
        let d = WidgetData.load()
        // The app asks for a refresh after each change; refresh hourly anyway so "days waiting" stays right.
        completion(Timeline(entries: [AvalonEntry(date: .now, snapshot: d.snapshot, live: d.live)],
                            policy: .after(.now.addingTimeInterval(3600))))
    }
}

// MARK: - Next leg

/// The Next leg widget.
struct NextLegWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AvalonNextLeg", provider: AvalonProvider()) { entry in
            NextLegView(entry: entry)
                .containerBackground(AvalonPalette.navy, for: .widget)
        }
        .configurationDisplayName("Next leg")
        .description("The most urgent next leg across your journeys, and who is holding it.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

/// How it looks in each size.
struct NextLegView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AvalonEntry

    var body: some View {
        let journey = entry.focus
        let leg = journey?.nextLeg
        switch family {
        case .accessoryInline:
            Text(leg.map { "\($0.code) \($0.title)" } ?? "All legs landed")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(journey?.title ?? "Avalon").font(.caption2.bold())
                Text(leg?.title ?? "All legs landed").font(.headline).lineLimit(1)
                Text(leg?.holdingParty ?? leg.map { status($0.status) } ?? "").font(.caption2).lineLimit(1)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Label("NEXT LEG", systemImage: "airplane").font(.caption2.bold()).foregroundStyle(AvalonPalette.gold)
                if let journey, let leg {
                    Text(journey.title).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    Text(leg.title).font(.headline).foregroundStyle(.white).lineLimit(2)
                    HStack(spacing: 6) {
                        Text(status(leg.status)).font(.system(size: 10, weight: .heavy)).foregroundStyle(color(leg.status))
                        if let eta = leg.eta {
                            Text(eta, format: .dateTime.month(.abbreviated).day()).font(.caption2).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    if let holding = leg.holdingParty {
                        Text(holding).font(.caption2).foregroundStyle(AvalonPalette.gold).lineLimit(2)
                    }
                    if family == .systemMedium {
                        Text("\(journey.legsLeft) leg\(journey.legsLeft == 1 ? "" : "s") to land · \(Int(journey.completion * 100))% of the way")
                            .font(.caption2).foregroundStyle(.white.opacity(0.6))
                    }
                } else {
                    Text("All legs landed").font(.headline).foregroundStyle(.white)
                }
                Spacer(minLength: 0)
                if !entry.live { Text("Sample").font(.system(size: 9)).foregroundStyle(.white.opacity(0.4)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func status(_ s: FlightStatus) -> String {
        switch s {
        case .delayed: return "DELAYED"
        case .holding: return "HOLDING"
        case .boarding: return "BOARDING"
        case .departed, .inFlight: return "IN FLIGHT"
        case .landed, .closed: return "LANDED"
        case .cancelled: return "CANCELLED"
        case .proposed, .scheduled: return "SCHEDULED"
        }
    }

    private func color(_ s: FlightStatus) -> Color {
        switch s {
        case .delayed, .holding: return AvalonPalette.red
        case .departed, .inFlight, .landed, .closed: return AvalonPalette.teal
        default: return .white.opacity(0.8)
        }
    }
}

// MARK: - Your moves

/// The Your moves widget.
struct YourMovesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AvalonYourMoves", provider: AvalonProvider()) { entry in
            YourMovesView(entry: entry)
                .containerBackground(AvalonPalette.navy, for: .widget)
        }
        .configurationDisplayName("Your moves")
        .description("What's waiting on you (the inner ring) and Forms to sign.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

/// How it looks in each size.
struct YourMovesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AvalonEntry

    var body: some View {
        let moves = entry.yourMoves
        let forms = entry.snapshot.forms.count
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text("\(moves.count + forms)").font(.title2.bold())
                Text("yours").font(.system(size: 9))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("YOUR MOVES · \(moves.count)").font(.caption2.bold())
                Text(moves.first?.title ?? "Nothing waiting on you").font(.headline).lineLimit(1)
                Text("\(forms) Form\(forms == 1 ? "" : "s") to sign").font(.caption2)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Label("YOUR MOVES", systemImage: "person.crop.circle.badge.exclamationmark")
                    .font(.caption2.bold()).foregroundStyle(AvalonPalette.gold)
                Text("\(moves.count) waiting on you · \(forms) Form\(forms == 1 ? "" : "s")")
                    .font(.caption).foregroundStyle(.white.opacity(0.75))
                ForEach(moves.prefix(family == .systemMedium ? 3 : 2)) { m in
                    HStack(spacing: 6) {
                        Circle().fill(OrbitColors.ring(.inner)).frame(width: 7, height: 7)
                        Text(m.title).font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
                    }
                }
                if moves.isEmpty { Text("The next moves are other people's.").font(.caption).foregroundStyle(.white.opacity(0.7)) }
                Spacer(minLength: 0)
                if !entry.live { Text("Sample").font(.system(size: 9)).foregroundStyle(.white.opacity(0.4)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
