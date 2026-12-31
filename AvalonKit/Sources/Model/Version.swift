// Map
// Does: The build, core and schema numbers.
// Domain: none
// Interactions: none

import Foundation

/// Version numbers shown on the splash screen. Bump `core` with every AvalonKit change (Model, YAML, Engine, JetStream, Passport).
public enum AvalonVersion {
    /// Build number. Every pull request bumps it by 1 (see AGENTS.md). Shown on the splash screen.
    public static let build = 46
    /// AvalonKit version.
    public static let core = "0.23.0"
    /// Domain model / file schema version (matches spec/domain-model.md). Written into `.avj` manifests,
    /// hub files, drafts and Jet-Stream packages. Every field added since 0.6 is optional, so 0.6 files still load.
    public static let schema = "0.15"
}
