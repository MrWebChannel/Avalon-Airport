import WidgetKit
import SwiftUI
import Model
import Visuals

// Widget extension (iPhone and iPad home screen). Build 10 is a placeholder that reads shared Model data
// and shows the build number. Journey status widgets come later.

@main
struct AvalonWidgets: WidgetBundle {
    var body: some Widget {
        AvalonStatusWidget()
    }
}

struct AvalonStatusEntry: TimelineEntry {
    let date: Date
    let hubCount: Int
}

struct AvalonStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> AvalonStatusEntry {
        AvalonStatusEntry(date: .now, hubCount: SampleCatalog.hubs.count)
    }

    func getSnapshot(in context: Context, completion: @escaping (AvalonStatusEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AvalonStatusEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

struct AvalonStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AvalonStatus", provider: AvalonStatusProvider()) { entry in
            VStack(alignment: .leading, spacing: 6) {
                Label("Avalon", systemImage: "airplane.circle.fill")
                    .font(.headline)
                Text("\(entry.hubCount) hubs")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                BuildBadge(compact: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(AvalonColors.night.gradient, for: .widget)
        }
        .configurationDisplayName("Avalon")
        .description("Build number and hubs.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
