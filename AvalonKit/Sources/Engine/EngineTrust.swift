// Map
// Does: The engine lock: only engine code that ships with Avalon may run.
// Domain: EngineDescriptor
// Interactions: I-12

import Foundation
import Model

/// Build 34, the engine lock: which engine code may run on this device.
///
/// An engine's `signature` is only the SHA-256 of its own script. It shows the script wasn't altered by
/// accident, not who wrote it: anyone, an AI agent included, can compute one. Until certified Engineers can
/// sign for real, the only engine code Avalon runs is the code that ships in the app. Engines with Passport
/// rules only (Forms, Stamps, Badges; everything the Flight Builder makes) hold no code and are not affected.
public struct EngineTrust: Hashable, Sendable {
    /// SHA-256 (hex) of each script that may run.
    public var scriptHashes: Set<String>

    public init(scripts: [String]) { scriptHashes = Set(scripts.map(Hashing.sha256)) }

    /// The scripts that ship in the app.
    public static let shipped = EngineTrust(scripts: SampleCatalog.shippedEngineScripts)

    /// True when the engine has no code, or its code ships with the app.
    public func allows(_ engine: EngineDescriptor) -> Bool {
        guard engine.hasCode, let script = engine.script else { return true }
        return scriptHashes.contains(Hashing.sha256(script))
    }

    /// Why an engine is refused, in plain words. Nil when it may be used.
    public func refusal(for engine: EngineDescriptor) -> String? {
        allows(engine) ? nil : "\(engine.name) contains code, and Avalon only runs engine code that ships with the app. Engines with rules only can be imported."
    }
}

public extension EngineDescriptor {
    /// True when the engine carries a script (code), not only Passport rules and settings.
    var hasCode: Bool { !(script ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
