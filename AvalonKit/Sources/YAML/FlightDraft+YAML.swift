import Foundation
import Yams
import Model

public extension FlightDraft {
    /// The flight as YAML, the file a Pilot or Brigadier sends to a Captain.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }
    static func fromYAML(_ text: String) throws -> FlightDraft { try YAMLDecoder().decode(FlightDraft.self, from: text) }
}
