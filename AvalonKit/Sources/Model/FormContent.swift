import Foundation

// Build 14: a Form is a guided decision-support artifact. Besides its question it may carry media the
// person must open or play first, and quiz questions. Media is only ever linked; it never travels through
// Jet-Stream. Scoring answers belongs to Engines (the Passport only records them).

public enum FormMediaType: String, Codable, CaseIterable, Sendable {
    case image, audio, video, preroll, lesson
}

public enum MediaRequirement: String, Codable, CaseIterable, Sendable {
    case none, opened, played
}

public struct FormMedia: Codable, Hashable, Sendable {
    public var type: FormMediaType
    public var url: String
    public var require: MediaRequirement
    public var title: String?

    public init(type: FormMediaType, url: String, require: MediaRequirement = .opened, title: String? = nil) {
        self.type = type; self.url = url; self.require = require; self.title = title
    }

    /// File types Apple's player can play and report the end of. Other links (a YouTube or Vimeo page)
    /// can only be opened.
    static let playableExtensions: Set<String> = ["mp4", "m4v", "mov", "m4a", "mp3", "aac", "wav", "m3u8"]

    public var isPlayable: Bool {
        guard type == .audio || type == .video || type == .preroll,
              let u = URL(string: url), u.scheme?.lowercased() == "https" else { return false }
        return Self.playableExtensions.contains(u.pathExtension.lowercased())
    }

    /// What Avalon can actually check. "played" falls back to "opened" when the link can't report playback.
    public var effectiveRequirement: MediaRequirement {
        if require == .played && !isPlayable { return .opened }
        return require
    }

    /// Shown to the Captain (and on the Form) when a Form asks for something Avalon cannot check.
    public var warning: String? {
        guard require == .played, !isPlayable else { return nil }
        return "Avalon can't confirm this link was played to the end, so opening it counts."
    }
}

public struct FormQuestion: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var ask: String
    public var choices: [String]

    public init(id: String, ask: String, choices: [String]) {
        self.id = id; self.ask = ask; self.choices = choices
    }
}
