// Map
// Does: Why the tower refused something, in words for the person.
// Domain: none
// Interactions: none

import Foundation

/// Errors from the FlightTower and the Passport. Lives in Model so every module can throw it.
public enum TowerError: Error, LocalizedError, Equatable {
    case notAuthorized(String)
    case notFound(String)
    case invalid(String)
    public var errorDescription: String? {
        switch self {
        case .notAuthorized(let m), .notFound(let m), .invalid(let m): return m
        }
    }
}
