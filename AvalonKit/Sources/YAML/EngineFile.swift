// Map
// Does: Reads and writes an engine file.
// Domain: EngineDescriptor
// Interactions: I-12

import Foundation
import Yams
import Model

// MARK: - Engine files (YAML + JavaScript)

/// The engine file an enterprise customer writes or updates. Always installed as a package engine.
struct EngineFile: Decodable {
    var id: String
    var name: String
    var type: EngineType
    var version: String?
    var signature: String?
    var settings: [String: String]?
    var script: String?
    var passport: PassportRules?
    var flights: [String]?
}

public extension EngineDescriptor {
    /// Reads an engine file. Whatever the file says, it becomes a package engine (defaults ship in the app).
    static func fromYAML(_ text: String) throws -> EngineDescriptor {
        let file = try YAMLDecoder().decode(EngineFile.self, from: text)
        return EngineDescriptor(id: file.id, name: file.name, type: file.type, tier: .package,
                                version: file.version ?? "1.0", signature: file.signature,
                                settings: file.settings ?? [:], script: file.script,
                                passport: file.passport, flights: file.flights)
    }

    /// The engine as a YAML file.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }
}
