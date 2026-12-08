import SwiftUI
import Model
import Visuals

// Apple Watch: views and signs only. Gets its data from the iPhone; no JavaScriptCore, so the Engine
// module is never linked here (see "Device roles" in spec/domain-model.md). Build 10 is a placeholder home
// that reads shared Model data.

@main
struct AvalonWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchHomeView()
        }
    }
}

struct WatchHomeView: View {
    private let files = SampleCatalog.hubFiles

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Avalon", systemImage: "airplane.circle.fill")
                            .font(.headline)
                        BuildBadge(compact: true)
                    }
                }
                Section("Hubs") {
                    ForEach(files.flatMap(\.hubs)) { hub in
                        SummaryRow(hub.name, detail: hub.summary, systemImage: "building.2")
                    }
                }
            }
            .navigationTitle("Avalon")
        }
    }
}
