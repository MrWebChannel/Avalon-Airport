// Map
// Does: Reads and writes an .avj file.
// Domain: Manifest
// Interactions: I-08, I-09

import Foundation
import Yams
import Model

public extension Manifest {
    /// The file as YAML.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }
    /// Also reads files written before build 8 (when engines were called plugins).
    static func fromYAML(_ text: String) throws -> Manifest {
        try YAMLDecoder().decode(Manifest.self, from: LegacyKeys.modernizedYAML(text))
    }

    /// Reads a list of manifests saved on the device (JSON), including lists saved before build 8.
    static func savedList(from data: Data) throws -> [Manifest] {
        try LegacyKeys.jsonDecoder().decode([Manifest].self, from: data)
    }
}
