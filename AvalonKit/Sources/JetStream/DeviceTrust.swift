// Map
// Does: Which of a person's devices get my messages. A new one waits until I allow it.
// Domain: DeviceTrust
// Interactions: I-26, I-40

import Foundation

/// Build 43: the devices I accept for each person, by public key. The server says which devices an account has, so
/// a device that appears later gets nothing until the person holding this one allows it. The first time I meet
/// someone, the devices they have then are accepted; comparing security codes is how to be sure.
public struct DeviceTrust: Codable, Hashable, Sendable {
    /// Accepted device keys per account.
    public private(set) var allowed: [String: [String]]
    /// New ones, waiting for a yes.
    public private(set) var waiting: [String: [String]] = [:]

    public init(allowed: [String: [String]] = [:]) { self.allowed = allowed }

    /// The keys to use for this person, out of the ones the server lists. New ones are set aside.
    /// `isNew` is true the first time a waiting device is seen, so it is pointed out once.
    public mutating func use(_ listed: [String], for person: String) -> (keys: [String], isNew: Bool) {
        guard let known = allowed[person], !known.isEmpty else { return (listed, false) }
        let fresh = listed.filter { !known.contains($0) }
        let isNew = !Set(fresh).subtracting(waiting[person] ?? []).isEmpty
        waiting[person] = fresh.isEmpty ? nil : fresh
        return (listed.filter(known.contains), isNew)
    }

    /// Accepts the devices of someone I hadn't met before. Does nothing for anyone already known.
    public mutating func meet(_ person: String, with listed: [String]) {
        guard !listed.isEmpty, (allowed[person] ?? []).isEmpty else { return }
        allowed[person] = listed
    }

    /// Allows this person's new devices, and forgets ones they no longer have.
    /// Interaction I-40: Allow a person's new device.
    public mutating func allowNew(for person: String, listed: [String]) {
        guard !listed.isEmpty else { return }
        allowed[person] = listed
        waiting[person] = nil
    }
}
