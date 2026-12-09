import Foundation

/// Version numbers shown on the splash screen. Bump `core` with every AvalonKit change (Model, YAML, Engine, JetStream, Passport).
public enum AvalonVersion {
    /// Build number. Every pull request bumps it by 1 (see AGENTS.md). Shown on the splash screen.
    public static let build = 22
    /// AvalonKit version.
    public static let core = "0.13.0"
    /// Domain model / .avj schema version (matches spec/domain-model.md).
    public static let schema = "0.6"
}
