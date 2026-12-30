// Map
// Does: The Passport itself: records what a person verified. It holds results, never rules.
// Domain: Passport, PassportForm, PassportStamp, PassportBadge, PassportCredential, ManifestLink, StampBasis
// Interactions: I-13, I-14, I-15, I-16, I-21

import Foundation
import Model

// The Passport holder: results only (Forms, Stamps, Badges, Credentials, Manifest links). The parts live in
// Model (PassportParts.swift); the rules that decide what to ask for live in Engines (Engine/EnginePassport.swift).

/// One person's Forms, Stamps, Badges, Credentials and links. Stays on their device.
public struct Passport: Codable, Hashable, Sendable {
    public var schemaVersion: String = AvalonVersion.schema
    public private(set) var forms: [PassportForm] = []
    public private(set) var stamps: [PassportStamp] = []
    public private(set) var badges: [PassportBadge] = []
    public private(set) var credentials: [PassportCredential] = []
    public private(set) var manifest: [ManifestLink] = []

    public init() {}

    public var pendingForms: [PassportForm] { forms.filter { $0.status == .pending } }
    /// A Form, by id.
    public func form(_ id: String) -> PassportForm? { forms.first { $0.id == id } }
    /// True when this Stamp was already placed.
    public func hasStamp(_ ruleId: String) -> Bool { stamps.contains { $0.ruleId == ruleId } }
    /// The links attached to a Form or Stamp.
    public func links(attachedTo id: String) -> [ManifestLink] { manifest.filter { $0.attachedTo == id } }

    private static func sameSpot(_ a: PassportRef?, _ b: PassportRef?) -> Bool {
        a?.journeyId == b?.journeyId && a?.boardingPassId == b?.boardingPassId
    }

    // MARK: Requests from Engines

    /// Takes an Engine's request and turns it into a Form for the person. An Engine never places a Stamp:
    /// a request to stamp becomes a pre-filled Form ("The journey shows ... Did you do this?"). A Form or
    /// Stamp already asked for at the same spot is ignored, so Engines can ask again on every check.
    /// Returns the new Form, if one was added. (`stamp` is always nil; kept for older call sites.)
    /// Interaction I-13: Ask for a Form.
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
                                requestedAt: now, status: .pending, answeredAt: nil, note: nil,
                                media: r.media, questions: r.questions)
        var added = form
        added.arrival = r.arrival
        added.needsQuiz = r.isQuiz
        forms.append(added)
        return (added, nil)
    }

    // MARK: Arrival Forms (build 26)

    /// The appointment time the arrival check is armed around (nil: the leg's due day).
    public mutating func setAppointment(formId: String, at time: Date?) {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { return }
        forms[i].appointmentAt = time
    }

    /// The phone noticed the person arrive. Only remembers when; the Stamp still needs their yes.
    public mutating func markArrived(formId: String, at time: Date) {
        guard let i = forms.firstIndex(where: { $0.id == formId }), forms[i].arrivedAt == nil else { return }
        forms[i].arrivedAt = time
    }

    // MARK: The person verifies an action on their own

    /// "Verify an action": the person says they completed something, with no engine asking. A known
    /// action (an engine's stamp id) counts toward badges; `stampId` nil means Other, a verified record
    /// that counts toward nothing until an engine recognizes it. `at` is when it happened (can be earlier).
    /// Interaction I-15: Record something you did.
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
                           formId: form.id, ref: ref, at: happenedAt, note: trimmed, basis: .selfReported)
    }

    // MARK: The person answers a Form

    /// Build 19: records a quiz attempt on a pending Form (the Engine graded it; the Passport only records).
    public mutating func recordQuiz(formId: String, questions: [FormQuestion]?, usedIds: [String], attempts: Int,
                                    locked: Bool, passed: Bool, granted: Bool = false) {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { return }
        if let questions { forms[i].questions = questions }
        forms[i].quizUsedIds = usedIds
        forms[i].quizAttempts = attempts
        forms[i].quizLocked = locked
        forms[i].quizPassed = passed
        forms[i].quizGranted = granted ? true : nil
    }

    /// Build 44: a Captain or Co-Captain approved something an Engine's rule asked for; that approval is the Stamp.
    /// Interaction I-21: Answer a permission request.
    @discardableResult
    public mutating func recordApproval(stampId: String, title: String, engineId: String, ref: PassportRef?, by name: String,
                                        at now: Date) -> PassportStamp? {
        guard !stamps.contains(where: { $0.ruleId == stampId && Self.sameSpot($0.ref, ref) }) else { return nil }
        return appendStamp(ruleId: stampId, title: title, engineId: engineId, source: .person, formId: nil, ref: ref, at: now,
                           note: "Approved by \(name)", basis: .authorized)
    }

    /// "Yes, I did this": the Form is verified and its Stamp placed with the time. A quiz needs a pass. An arrival
    /// the phone didn't notice becomes a self-report, which counts toward no badge (build 44).
    /// Interaction I-14: Answer a Form.
    @discardableResult
    public mutating func verify(formId: String, note: String? = nil, answers: [String: String]? = nil,
                                at now: Date) throws -> PassportStamp {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { throw TowerError.notFound("No form \(formId)") }
        guard forms[i].status == .pending else { throw TowerError.invalid("This form is already answered") }
        guard forms[i].needsQuiz != true || forms[i].quizPassed == true else { throw TowerError.invalid("Pass the quiz first") }
        let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = (clean ?? "").isEmpty ? nil : clean
        forms[i].status = .verified
        forms[i].answeredAt = now
        forms[i].note = trimmed
        if let answers, !answers.isEmpty { forms[i].answers = answers }
        let f = forms[i]
        if f.arrival != nil, f.arrivedAt == nil {
            return appendStamp(ruleId: "reported:\(f.stampId)", title: "\(f.stampTitle) (reported)", engineId: f.engineId, source: .person,
                               formId: f.id, ref: f.ref, at: now, note: trimmed, basis: .selfReported)
        }
        let basis: StampBasis = f.arrival != nil ? .arrived
            : f.quizPassed == true ? (f.quizGranted == true ? .authorized : .quizPassed) : .confirmed
        return appendStamp(ruleId: f.stampId, title: f.stampTitle, engineId: f.engineId, source: .person,
                           formId: f.id, ref: f.ref, at: now, note: trimmed, basis: basis)
    }

    /// "It didn't happen": the Form is closed with no Stamp.
    /// Interaction I-14: Answer a Form.
    public mutating func decline(formId: String, note: String? = nil, at now: Date) throws {
        guard let i = forms.firstIndex(where: { $0.id == formId }) else { throw TowerError.notFound("No form \(formId)") }
        guard forms[i].status == .pending else { throw TowerError.invalid("This form is already answered") }
        forms[i].status = .declined
        forms[i].answeredAt = now
        forms[i].note = note
    }

    // MARK: Awards from Engines

    /// Records badges and credential levels an Engine awarded. A credential moves up in place.
    /// Interaction I-16: Earn Badges and Credentials.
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

    /// Attaches evidence: a web link, or a file copied to this device. A file on this device can't be marked public.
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

    /// Removes a link.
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
                                      formId: String?, ref: PassportRef?, at: Date, note: String?, basis: StampBasis) -> PassportStamp {
        let previous = stamps.last?.hash
        var stamp = PassportStamp(id: "ST-\(String(format: "%04d", stamps.count + 1))", ruleId: ruleId, title: title,
                                  engineId: engineId, source: source, formId: formId, ref: ref, at: at, note: note,
                                  previousHash: previous, hash: "")
        stamp.basis = basis
        stamp.hash = Self.hash(stamp, previous: previous)
        stamps.append(stamp)
        return stamp
    }

    /// A Stamp's fingerprint, which includes the one before it.
    static func hash(_ s: PassportStamp, previous: String?) -> String {
        var parts = [s.id, s.ruleId, s.title, s.engineId, s.source.rawValue, s.formId ?? "",
                     s.ref?.journeyId ?? "", s.ref?.boardingPassId ?? "", String(s.at.timeIntervalSince1970),
                     s.note ?? "", previous ?? ""]
        if let basis = s.basis { parts.append(basis.rawValue) }   // older stamps keep the fingerprint they had
        return Hashing.sha256(parts.joined(separator: "|"))
    }

    // MARK: Persistence (device only)

    /// The Passport as data for its file.
    public func save() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Reads the Passport back.
    public static func load(_ data: Data) throws -> Passport {
        try JSONDecoder().decode(Passport.self, from: data)
    }
}
