// Map
// Does: What a Form can carry: media, questions, and a place to arrive at.
// Domain: FormMedia, FormQuestion, ArrivalSpec
// Interactions: I-14, I-17

import Foundation

// Build 14: a Form is a guided decision-support artifact. Besides its question it may carry media the
// person must open or play first, and quiz questions. Media is only ever linked; it never travels through
// Jet-Stream. Scoring answers belongs to Engines (the Passport only records them).

/// The kind of media.
public enum FormMediaType: String, Codable, CaseIterable, Sendable {
    case image, audio, video, preroll, lesson
}

/// What the person must do with it before answering.
public enum MediaRequirement: String, Codable, CaseIterable, Sendable {
    case none, opened, played
}

/// Media linked from a Form. The file itself never travels.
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

/// One question, with choices or free text.
public struct FormQuestion: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var ask: String
    public var choices: [String]

    public init(id: String, ask: String, choices: [String]) {
        self.id = id; self.ask = ask; self.choices = choices
    }
}

// MARK: - Arrival (build 26)

/// A place the person should arrive at (a doctor's office, a concert venue). The phone watches a circle
/// around it and, on arrival inside the time window, asks the person to confirm. Location only ever asks;
/// the person's yes is the Stamp. No location trail is kept or sent anywhere.
public struct ArrivalSpec: Codable, Hashable, Sendable {
    public var address: String
    public var latitude: Double?
    public var longitude: Double?
    /// How close counts as arrived. 200 m by default (iOS is reliable from about 150 m).
    public var radiusMeters: Int
    /// The check is armed this many minutes either side of the appointment time: 30-minute steps, up to 4 hours.
    public var windowMinutes: Int

    public static let radiusChoices = [200, 500, 1000]
    public static let windowChoices = Array(stride(from: 30, through: 240, by: 30))

    public init(address: String, latitude: Double? = nil, longitude: Double? = nil, radiusMeters: Int = 200,
                windowMinutes: Int = 60) {
        self.address = address; self.latitude = latitude; self.longitude = longitude
        self.radiusMeters = radiusMeters; self.windowMinutes = min(max(windowMinutes, 30), 240)
    }

    public var hasLocation: Bool { latitude != nil && longitude != nil }

    /// "1 h 30 min"
    public static func windowLabel(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) h"
        default: return "\(h) h \(m) min"
        }
    }

    /// When the check is armed: the appointment time ± the window, or, with no appointment time set, the
    /// whole day the leg is due. nil when neither is known.
    public func window(appointment: Date?, legDue: Date?, calendar: Calendar = .current) -> DateInterval? {
        if let appointment {
            let span = TimeInterval(windowMinutes * 60)
            return DateInterval(start: appointment.addingTimeInterval(-span), end: appointment.addingTimeInterval(span))
        }
        guard let legDue else { return nil }
        return calendar.dateInterval(of: .day, for: legDue)
    }
}

public extension PassportForm {
    /// The arrival check's window for this Form (see `ArrivalSpec.window`).
    func arrivalWindow(legDue: Date?) -> DateInterval? {
        arrival?.window(appointment: appointmentAt, legDue: legDue)
    }

    /// Still unconfirmed after its window closed: shown as fog on the leg.
    func arrivalMissed(legDue: Date?, now: Date = Date()) -> Bool {
        guard arrival != nil, status == .pending, let w = arrivalWindow(legDue: legDue) else { return false }
        return now > w.end
    }
}
