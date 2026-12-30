// Map
// Does: Reads and writes a built flight and the Captain's reply.
// Domain: FlightDraft, FlightReply
// Interactions: I-02, I-04

import Foundation
import Yams
import Model

public extension FlightDraft {
    /// The flight as YAML, the file a Pilot or Brigadier sends to a Captain.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }
    /// Reads a built flight.
    static func fromYAML(_ text: String) throws -> FlightDraft { try YAMLDecoder().decode(FlightDraft.self, from: text) }
}

public extension FlightReply {
    /// The reply file a Captain sends back to the builder.
    func yaml() throws -> String { try YAMLEncoder().encode(self) }
    /// Reads a Captain's reply.
    static func fromYAML(_ text: String) throws -> FlightReply {
        let reply = try YAMLDecoder().decode(FlightReply.self, from: text)
        guard reply.kind == "flightReply" else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a flight reply")) }
        return reply
    }
}
