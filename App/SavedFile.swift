// Map
// Does: Reads and writes this app's files on the device so that a damaged or locked file is never overwritten.
// Domain: none
// Interactions: none

import Foundation

/// Build 43: one careful way to load and save. A file that can't be understood is copied aside before anything
/// replaces it. A file that can't be opened right now (the device is locked) is left alone until it can.
enum SavedFile {
    /// Files that exist but couldn't be opened. Nothing is written to them.
    private static var locked: Set<URL> = []

    /// Why a file wasn't written.
    struct Unavailable: LocalizedError {
        var errorDescription: String? { "The saved file couldn't be opened, so it was left as it is. Unlock the device and try again." }
    }

    /// Reads a file. Nil when there is none, or when it couldn't be used (then the original is safe).
    static func load<T>(_ url: URL, _ read: (Data) throws -> T) -> T? {
        locked.remove(url)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url) else { locked.insert(url); return nil }
        if let value = try? read(data) { return value }
        // Not readable by this build: keep a copy, so saving again can't destroy it.
        let copy = url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date().timeIntervalSince1970)).\(url.pathExtension)")
        do { try FileManager.default.copyItem(at: url, to: copy) } catch { locked.insert(url) }
        return nil
    }

    /// Reads a JSON file.
    static func loadJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? { load(url) { try JSONDecoder().decode(type, from: $0) } }

    /// True when the file exists but couldn't be opened.
    static func isLocked(_ url: URL) -> Bool { locked.contains(url) }

    /// Writes a file in one step, unless the one there couldn't be opened.
    static func write(_ data: Data, to url: URL, options: Data.WritingOptions = .atomic) throws {
        guard !locked.contains(url) else { throw Unavailable() }
        try data.write(to: url, options: options.union(.atomic))
    }

    /// Writes a value as JSON.
    static func writeJSON<T: Encodable>(_ value: T, to url: URL, options: Data.WritingOptions = .atomic) throws {
        try write(try JSONEncoder().encode(value), to: url, options: options)
    }
}
