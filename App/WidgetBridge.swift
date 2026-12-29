// Map
// Does: Hands a small summary to the Home Screen widgets.
// Domain: WatchSnapshot
// Interactions: I-35

import Foundation
import WidgetKit
import Model

// Build 33: the app writes the glanceable snapshot (the same WatchSnapshot the Apple Watch reads) to the
// shared App Group container and asks WidgetKit to refresh. Without the App Group entitlement (it needs the
// Apple developer account) the container is unavailable, nothing is written, and widgets show the sample.
// Never includes Tank budgets, Passport answers or contacts: only journeys, legs, waits and pending Forms.

/// Writes the summary where the widgets can read it.
enum WidgetBridge {
    static let appGroup = "group.studio.hcs.avalon"
    static let fileName = "widget-snapshot.json"

    /// Writes the summary and asks the widgets to refresh.
    /// Interaction I-35: Show a summary in widgets.
    static func publish(_ snapshot: WatchSnapshot) {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Forms travel without answers or media links; the widget only counts them.
        var lean = snapshot
        lean.forms = snapshot.forms.map { f in
            var copy = f
            copy.answers = nil
            copy.media = nil
            copy.questions = nil
            copy.arrival = nil
            return copy
        }
        guard let data = try? encoder.encode(lean) else { return }
        try? data.write(to: dir.appending(path: fileName), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension AppModel {
    /// Called after changes: refreshes the widgets' snapshot.
    func publishWidgets() {
        let captain = towers.first?.captain?.displayName ?? "Captain"
        WidgetBridge.publish(WatchSnapshot.make(captainName: captain, journeys: journeys, forms: passport.forms))
    }
}
