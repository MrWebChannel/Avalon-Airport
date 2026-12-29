// Map
// Does: Reads and writes a hub file.
// Domain: HubFile
// Interactions: I-05

import Foundation
import Yams
import Model

public extension HubFile {
    // MARK: YAML

    /// The hub file as YAML.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }

    /// Reads a hub file. Business cards are cleaned (photo links kept only if https).
    static func fromYAML(_ text: String) throws -> HubFile {
        var file = try YAMLDecoder().decode(HubFile.self, from: LegacyKeys.modernizedYAML(text))
        file.identity.contact = file.identity.contact?.sanitized()
        for i in file.hubs.indices { file.hubs[i].contact = file.hubs[i].contact?.sanitized() }
        for p in file.packages.indices {
            for a in file.packages[p].airlines.indices {
                file.packages[p].airlines[a].contact = file.packages[p].airlines[a].contact?.sanitized()
            }
            for a in file.packages[p].airports.indices {
                file.packages[p].airports[a].contact = file.packages[p].airports[a].contact?.sanitized()
            }
        }
        return file
    }
}
