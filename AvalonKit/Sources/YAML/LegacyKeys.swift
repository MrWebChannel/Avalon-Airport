// Map
// Does: Lets files from build 7 and earlier still open, by translating old names.
// Domain: none
// Interactions: none

import Foundation
import Yams

// Build 8 renamed "plugin" to "engine". Towers saved on a device and .avj files written by build 7 or
// earlier still use the old key names; these helpers read them with the new names. Nothing is written
// with the old names.

/// The old names and what they are called now.
public enum LegacyKeys {
    static let renames: [String: String] = [
        "pluginIds": "engineIds",
        "plugins": "engines",
        "packagePlugins": "packageEngines",
        "pluginId": "engineId",
        "pluginType": "engineType"
    ]

    /// Any key in a file.
    struct Key: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue; intValue = nil }
        init?(intValue: Int) { stringValue = String(intValue); self.intValue = intValue }
    }

    /// For `JSONDecoder.keyDecodingStrategy`: renames old keys, leaves every other key as it is.
    static func modernize(_ path: [CodingKey]) -> CodingKey {
        guard let last = path.last else { return Key(stringValue: "")! }
        if last.intValue != nil { return last }
        guard let renamed = renames[last.stringValue] else { return last }
        return Key(stringValue: renamed)!
    }

    /// A JSON decoder that also reads files saved before build 8.
    public static func jsonDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .custom { modernize($0) }
        return decoder
    }

    /// Returns YAML with old keys renamed. Text without old keys is returned unchanged.
    public static func modernizedYAML(_ text: String) -> String {
        guard renames.keys.contains(where: { text.contains($0 + ":") }) else { return text }
        guard let object = try? Yams.load(yaml: text),
              let renamed = try? Yams.dump(object: rename(object)) else { return text }
        return renamed
    }

    private static func rename(_ value: Any) -> Any {
        if let map = value as? [AnyHashable: Any] {
            var out: [String: Any] = [:]
            for (key, item) in map {
                let name = (key.base as? String) ?? String(describing: key.base)
                out[renames[name] ?? name] = rename(item)
            }
            return out
        }
        if let map = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, item) in map { out[renames[key] ?? key] = rename(item) }
            return out
        }
        if let list = value as? [Any] { return list.map(rename) }
        return value
    }
}
