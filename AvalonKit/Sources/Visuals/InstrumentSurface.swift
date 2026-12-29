// Map
// Does: Keeps the instruments dark in light mode, like a cockpit.
// Domain: none
// Interactions: none

import SwiftUI

// Build 30: the app follows the system's light or dark appearance, but instruments (Departures board,
// Route map, Altitude chart and dials, Orbit, Flight Builder canvas, leg cards) stay dark, like a cockpit
// display. Visuals' instruments set this themselves; app screens use `instrumentPanel()` for theirs.

public extension View {
    /// A dark navy panel that keeps dark-appearance colours inside, whatever the system appearance.
    func instrumentPanel(cornerRadius: CGFloat = 24) -> some View {
        self
            .environment(\.colorScheme, .dark)
            .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: cornerRadius))
    }
}
