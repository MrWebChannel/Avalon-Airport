import Foundation

// Passport: proof of actions completed in journeys, kept on the person's own device.
//
// Atlas is the history of journeys (timeline and outcomes). Passport verifies the actions inside them,
// including actions that happen outside Avalon and Jet-Stream: "I attended the Zoom call."
//
//   Forms        one-step verification: a question the person answers yes or no
//   Stamps       timed, hash-chained audit trail of finished actions
//   Badges       a collection of completed actions
//   Credentials  levels reached by completing badges
//   Manifest     links to content: personal, privately shared or public
//
// The Passport holds results only. It has no game rules or logic: Engines decide when to ask for a
// Form or award a Badge or Credential level (see PassportRules.swift); only a person creates a Stamp. Nothing in a
// Passport travels through Jet-Stream. Media stays on the device or where the person keeps it; the
// Manifest only links to it.

public enum PassportFormStatus: String, Codable, Sendable { case pending, verified, declined }

/// Who placed a Stamp. Since build 9 only `person`: a stamp exists only because a human said "I did this".
/// `engine` remains so passports saved by build 8 still load.
public enum StampSource: String, Codable, Sendable { case person, engine }

public enum ManifestVisibility: String, Codable, CaseIterable, Sendable {
    case personal, shared, `public`
    public var label: String {
        switch self {
        case .personal: return "Personal"
        case .shared: return "Privately shared"
        case .public: return "Public"
        }
    }
}

/// Where in a journey an action happened. Display text only; no documents or contact details.
public struct PassportRef: Codable, Hashable, Sendable {
    public var journeyId: String
    public var journeyTitle: String
    public var boardingPassId: String?
    public var boardingPassCode: String?
    public var stepTitle: String?
    public init(journeyId: String, journeyTitle: String, boardingPassId: String? = nil,
                boardingPassCode: String? = nil, stepTitle: String? = nil) {
        self.journeyId = journeyId; self.journeyTitle = journeyTitle; self.boardingPassId = boardingPassId
        self.boardingPassCode = boardingPassCode; self.stepTitle = stepTitle
    }

    /// "AH-301 · Anti-Hustle Persuasion Workshop" or the journey title.
    public var label: String {
        if let code = boardingPassCode, let step = stepTitle { return "\(code) · \(step)" }
        return stepTitle ?? journeyTitle
    }
}

/// What an Engine asks of the Passport: show a Form, or (kind stamp) confirm an action the journey shows.
public struct PassportRequest: Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case form, stamp }
    public var kind: Kind
    public var engineId: String
    /// The Form rule id (kind form) or the Stamp id (kind stamp).
    public var ruleId: String
    public var title: String
    public var prompt: String?
    /// The Stamp placed when the person verifies (kind form), or the Stamp to place (kind stamp).
    public var stampId: String
    public var stampTitle: String
    public var ref: PassportRef?

    public init(kind: Kind, engineId: String, ruleId: String, title: String, prompt: String? = nil,
                stampId: String, stampTitle: String, ref: PassportRef?) {
        self.kind = kind; self.engineId = engineId; self.ruleId = ruleId; self.title = title; self.prompt = prompt
        self.stampId = stampId; self.stampTitle = stampTitle; self.ref = ref
    }
}

public struct PassportForm: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var engineId: String
    public var title: String
    public var prompt: String
    public var stampId: String
    public var stampTitle: String
    public var ref: PassportRef?
    public var requestedAt: Date
    public var status: PassportFormStatus
    public var answeredAt: Date?
    public var note: String?
}

/// One finished action, with its time. Stamps are hash-chained like the tower's event log, so an edited
/// or missing stamp shows up in `Passport.verifyStamps()`.
public struct PassportStamp: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    /// The Stamp id from the Engine's rules, e.g. "hcs.ah-session".
    public var ruleId: String
    public var title: String
    public var engineId: String
    public var source: StampSource
    public var formId: String?
    public var ref: PassportRef?
    public var at: Date
    public var note: String?
    public var previousHash: String?
    public var hash: String
}

public struct PassportBadge: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var title: String
    public var summary: String?
    public var engineId: String
    /// The Stamps (record ids) that completed this badge.
    public var stampIds: [String]
    public var awardedAt: Date
}

/// A level reached by completing badges. One record per credential; it moves up as levels are reached.
/// (Not the journey access `Credential` a Captain issues to crew.)
public struct PassportCredential: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var ruleId: String
    public var title: String
    public var engineId: String
    public var level: Int
    public var levelTitle: String
    public var maxLevel: Int
    public var badgeIds: [String]
    public var firstAwardedAt: Date
    public var awardedAt: Date
}

/// A link to content: a web address, or a file kept on this device ("local:" + file name).
public struct ManifestLink: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var location: String
    public var visibility: ManifestVisibility
    /// A Stamp, Badge or Credential id this content belongs to (optional).
    public var attachedTo: String?
    public var addedAt: Date
    public var note: String?

    public var isLocalFile: Bool { location.hasPrefix(Self.localPrefix) }
    public var localFileName: String? { isLocalFile ? String(location.dropFirst(Self.localPrefix.count)) : nil }
    public static let localPrefix = "local:"
}

/// Badges and credential levels an Engine awards. The Passport records them.
public struct PassportAwards: Hashable, Sendable {
    public var badges: [PassportBadge] = []
    public var credentials: [PassportCredential] = []
    public var isEmpty: Bool { badges.isEmpty && credentials.isEmpty }
    public init(badges: [PassportBadge] = [], credentials: [PassportCredential] = []) {
        self.badges = badges; self.credentials = credentials
    }
}

public struct Passport: Codable, Hashable, Sendable {
    public var schemaVersion: String = AvalonVersion.schema
    public private(set) var forms: [PassportForm] = []
    public private(set) var stamps: [PassportStamp] = []
    public private(set) var badges: [PassportBadge] = []
    public private(set) var credentials: [PassportCredential] = []
    public private(set) var manifest: [ManifestLink] = []

    public init() {}

    public var pendingForms: [PassportForm] { forms.filter { $0.status == .pending } }
    public func form(_ id: String) -> PassportForm? { forms.first { $0.id == id } }
    public func hasStamp(_ ruleId: String) -> Bool { stamps.contains { $0.ruleId == ruleId } }
    public func links(attachedTo id: String) -> [ManifestLink] { manifest.filter { $0.attachedTo == id } }

    private static func sameSpot(_ a: PassportRef?, _ b: PassportRef?) -> Bool {
        a?.journeyId == b?.journeyId && a?.boardingPassId == b?.boardingPassId
    }

    // MARK: Requests from Engines

    /// Takes an Engine's request and turns it into a Form for the person. An Engine never places a Stamp:
    /// a request to stamp becomes a pre-filled Form ("The journey shows ... Did you do this?"). A Form or
    /// Stamp already asked for at the same spot is ignored, so Engines can ask again on every check.
    /// Returns the new Form, if one was added. (`stamp` is always nil; kept for older call sites.)
    @discardableResult
    public mutating func receive(_ r: PassportRequest, at now: Date) -> (form: PassportForm?, stamp: PassportStamp?) {
        let ruleId = r.kind == .stamp ? r.stampId : r.ruleId
        guard !forms.contains(where: { $0.ruleId == ruleId && Self.sameSpot($0.ref, r.ref) }),
              !stamps.contains(where: { $0.ruleId == r.stampId && Self.sameSpot($0.ref, r.ref) }) else { return (nil, nil) }
        let prompt: String
        switch r.kind {
        case .form: prompt = r.prompt ?? r.title
        case .stamp: prompt = "The journey shows: \(r.stampTitle). Did you do this?"
        }
        let form = PassportForm(id: Ids.make("PF"), ruleId: ruleId, engineId: r.engineId, title: r.title,
                                prompt: prompt, stampId: r.stampId, stampTitle: r.stampTitle, ref: r.ref,
                                requestedAt: now, status: .pending, answeredAt: nil, note: nil)
        forms.append(form)
        return (form, nil)
    }

    // MARK: The person verifies an action on their own

    /// "Verify an action": the person says they completed something, with no engine asking. A known
    /// action (an engine's stamp id) counts toward badges; `stampId` nil means Other, a verified record
    /// that counts toward nothing until an engine recognizes it. `at` is when it happened (can be earlier).
    @discardableResult
    public mutating func verifyAction(stampId: String?, title: String, engineId: String?, ref: PassportRef?,
                                      happenedAt: Date, note: String? = nil, now: Date) throws -> PassportStamp {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw TowerError.invalid("Say what you completed") }
        guard happenedAt <= now.addingTimeInterval(60) else { throw TowerError.invalid("That time is in the future") }
        let rule = stampId ?? "other:" + name.lowercased()
        if stamps.contains(where: { $0.ruleId == rule && Self.sameSpot($0.ref, ref) }) {
            throw TowerError.invalid("You already verified this here")
        }
        let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = (clean ?? "").isEmpty ? nil : clean
        // The verified Form is the record that the person started this themselves.
        let form = PassportForm(id: Ids.make("PF"), ruleId: rule, engineId: engineId ?? "person", title: name,
                                prompt: "I completed: \(name)", stampId: rule, stampTitle: name, ref: ref,
                                requestedAt: now, status: .verified, answeredAt: now, note: trimmed)
        forms.removeAll { $0.stampId == rule && $0.status == .pending && Self.sameSpot($0.ref, ref) }
        forms.append(form)
        return appendStamp(ruleId: rule, title: name, engineId: engineId ?? "person", source: .person,
                           formId: form.id, ref: ref, at: happenedAt, note: trimmed)
    }

    // MARK: The person answers a Form

    /// "Yes, I did this": the Form is verified and its Stamp placed with the time.
    @discardableResult
    public mutating func verify(formId: String, note: String? = nil, at now: Date) throws -> PassportStamp {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { throw TowerError.notFound("No form \(formId)") }
        guard forms[i].status == .pending else { throw TowerError.invalid("This form is already answered") }
        let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = (clean ?? "").isEmpty ? nil : clean
        forms[i].status = .verified
        forms[i].answeredAt = now
        forms[i].note = trimmed
        let f = forms[i]
        return appendStamp(ruleId: f.stampId, title: f.stampTitle, engineId: f.engineId, source: .person,
                           formId: f.id, ref: f.ref, at: now, note: trimmed)
    }

    /// "It didn't happen": the Form is closed with no Stamp.
    public mutating func decline(formId: String, note: String? = nil, at now: Date) throws {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { throw TowerError.notFound("No form \(formId)") }
        guard forms[i].status == .pending else { throw TowerError.invalid("This form is already answered") }
        forms[i].status = .declined
        forms[i].answeredAt = now
        forms[i].note = note
    }

    // MARK: Awards from Engines

    /// Records badges and credential levels an Engine awarded. A credential moves up in place.
    public mutating func record(_ awards: PassportAwards) {
        for badge in awards.badges where !badges.contains(where: { $0.ruleId == badge.ruleId }) {
            badges.append(badge)
        }
        for credential in awards.credentials {
            if let i = credentials.firstIndex(where: { $0.ruleId == credential.ruleId }) {
                guard credential.level > credentials[i].level else { continue }
                let first = credentials[i].firstAwardedAt
                let id = credentials[i].id
                credentials[i] = credential
                credentials[i].firstAwardedAt = first
                credentials[i].id = id
            } else {
                credentials.append(credential)
            }
        }
    }

    // MARK: Manifest (links only)

    @discardableResult
    public mutating func addLink(title: String, location: String, visibility: ManifestVisibility,
                                 attachedTo: String? = nil, note: String? = nil, at now: Date) throws -> ManifestLink {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = location.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw TowerError.invalid("Give the link a title") }
        let lower = place.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://") || place.hasPrefix(ManifestLink.localPrefix) else {
            throw TowerError.invalid("A link must be a web address (https://) or a file on this device")
        }
        if place.hasPrefix(ManifestLink.localPrefix) && visibility == .public {
            throw TowerError.invalid("A file on this device cannot be public. Upload it somewhere and link to it instead.")
        }
        let link = ManifestLink(id: Ids.make("ML"), title: name, location: place, visibility: visibility,
                                attachedTo: attachedTo, addedAt: now, note: note)
        manifest.append(link)
        return link
    }

    public mutating func removeLink(_ id: String) {
        manifest.removeAll { $0.id == id }
    }

    // MARK: Audit trail

    /// Recomputes every stamp hash. Returns the id of the first broken stamp, or nil when the chain is intact.
    public func verifyStamps() -> String? {
        var previous: String? = nil
        for s in stamps {
            if s.previousHash != previous || s.hash != Self.hash(s, previous: previous) { return s.id }
            previous = s.hash
        }
        return nil
    }

    private mutating func appendStamp(ruleId: String, title: String, engineId: String, source: StampSource,
                                      formId: String?, ref: PassportRef?, at: Date, note: String?) -> PassportStamp {
        let previous = stamps.last?.hash
        var stamp = PassportStamp(id: "ST-\(String(format: "%04d", stamps.count + 1))", ruleId: ruleId, title: title,
                                  engineId: engineId, source: source, formId: formId, ref: ref, at: at, note: note,
                                  previousHash: previous, hash: "")
        stamp.hash = Self.hash(stamp, previous: previous)
        stamps.append(stamp)
        return stamp
    }

    static func hash(_ s: PassportStamp, previous: String?) -> String {
        let parts = [s.id, s.ruleId, s.title, s.engineId, s.source.rawValue, s.formId ?? "",
                     s.ref?.journeyId ?? "", s.ref?.boardingPassId ?? "", String(s.at.timeIntervalSince1970),
                     s.note ?? "", previous ?? ""]
        return Hashing.sha256(parts.joined(separator: "|"))
    }

    // MARK: Persistence (device only)

    public func save() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func load(_ data: Data) throws -> Passport {
        try JSONDecoder().decode(Passport.self, from: data)
    }
}
