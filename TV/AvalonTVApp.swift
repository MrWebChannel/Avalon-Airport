import SwiftUI
import Model
import Visuals

// Apple TV: read-only and shared. No signing, no web views, tiny local storage; data will come from sync
// (see "Device roles" in spec/domain-model.md). Build 10 is a placeholder home that reads shared Model data.

@main
struct AvalonTVApp: App {
    var body: some Scene {
        WindowGroup {
            TVHomeView()
                .preferredColorScheme(.dark)
        }
    }
}

struct TVHomeView: View {
    private let files = SampleCatalog.hubFiles

    var body: some View {
        NavigationStack {
            HStack(alignment: .top, spacing: 60) {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "airplane.circle.fill")
                        .font(.system(size: 120))
                    Text("Avalon Airport")
                        .font(.largeTitle.bold())
                    Text("Apple TV · read-only")
                        .foregroundStyle(.secondary)
                    BuildBadge()
                }
                .frame(width: 520, alignment: .leading)
                List {
                    ForEach(files) { file in
                        Section(file.identity.name) {
                            ForEach(file.hubs) { hub in
                                SummaryRow(hub.name,
                                           detail: "\(file.airports(in: hub.id).count) airports · \(hub.summary)",
                                           systemImage: "building.2")
                            }
                        }
                    }
                }
            }
            .padding(60)
        }
    }
}
