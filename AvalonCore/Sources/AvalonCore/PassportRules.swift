import Foundation
import Yams

// Passport rules belong to Engines, never to the Passport. An Engine reads the journey's YAML and its
// own rules, then asks the Passport for a Form (one-step verification), and awards Badges and Credential
// levels from the Stamps the Passport holds. Since build 9 an Engine never places a Stamp: a `stamps`
// rule or a script's stamp request becomes a pre-filled Form, and only the person's yes creates the Stamp.
//
// Rules are YAML, so enterprise customers can update them without a new app build:
//
//   passport:
//     forms:
//       - id: hcs.ah-session
//         title: Anti-Hustle workshop session
//         prompt: Did you attend the live workshop session on Zoom?
//         stamp: hcs.ah-session
//         when: { event: flightDeparted, flight: FL-AH }
//     stamps:
//       - id: hcs.focus-chosen
//         title: Focus area chosen
//         when: { event: flightLanded, step: Choose focus area }
//     badges:
//       - id: hcs.anti-hustle-practitioner
//         title: Anti-Hustle Practitioner
//         requires: [hcs.ah-session, hcs.ah-practice]
//     credentials:
//       - id: hcs.business-accelerator
//         title: Business Accelerator
//         levels:
//           - { level: 1, title: Bronze, badges: 1 }
//           - { level: 2, title: Silver, badges: 2 }
//
// A script can also ask for a Form (or ask the person to confirm a stamp) by returning `{ passport: { form: "<form id>" } }`
// or `{ passport: { stamp: "<stamp id>", title: "<stamp title>" } }`.

/// What happened in the journey. Engines check the journey as it is now, so a rule fires on the first
/// check after it becomes true; the Passport ignores repeats.
public enum PassportEvent: String, Codable, CaseIterable, Sendable {
    case flightDeparted, flightLanded, deliverableFiled, journeyArrived
}

public struct PassportWhen: Codable, Hashable, Sendable {
    public var event: PassportEvent
    /// Only boarding passes of this flight id (e.g. FL-AH).
    public var flight: String?
    /// Only boarding passes with this title (for Customs steps, which have no flight id).
    public var step: String?
    public init(event: PassportEvent, flight: String? = nil, step: String? = nil) {
        self.event = event; self.flight = flight; self.step = step
    }
}

public struct FormRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var prompt: String?
    /// The Stamp placed when the person verifies.
    public var stamp: String
    public var stampTitle: String?
    /// nil: only a script asks for this Form.
    public var when: PassportWhen?
    public init(id: String, title: String, prompt: String? = nil, stamp: String, stampTitle: String? = nil,
                when: PassportWhen? = nil) {
        self.id = id; self.title = title; self.prompt = prompt; self.stamp = stamp
        self.stampTitle = stampTitle; self.when = when
    }
}

/// An action the journey itself shows happened. The Passport asks the person to confirm it (pre-filled
/// Form); the Stamp exists only after their yes.
public struct StampRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var when: PassportWhen
    public init(id: String, title: String, when: PassportWhen) { self.id = id; self.title = title; self.when = when }
}

public struct BadgeRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String?
    /// Stamp ids that must all be in the Passport.
    public var requires: [String]
    public init(id: String, title: String, summary: String? = nil, requires: [String]) {
        self.id = id; self.title = title; self.summary = summary; self.requires = requires
    }
}

public struct CredentialLevel: Codable, Hashable, Sendable {
    public var level: Int
    public var title: String
    /// Badges needed to reach this level.
    public var badges: Int
    public init(level: Int, title: String, badges: Int) { self.level = level; self.title = title; self.badges = badges }
}

public struct CredentialRule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// Badge ids that count. nil: every badge this Engine defines.
    public var badges: [String]?
    public var levels: [CredentialLevel]
    public init(id: String, title: String, badges: [String]? = nil, levels: [CredentialLevel]) {
        self.id = id; self.title = title; self.badges = badges; self.levels = levels
    }
}

public struct PassportRules: Codable, Hashable, Sendable {
    public var forms: [FormRule]?
    public var stamps: [StampRule]?
    public var badges: [BadgeRule]?
    public var credentials: [CredentialRule]?
    public init(forms: [FormRule]? = nil, stamps: [StampRule]? = nil, badges: [BadgeRule]? = nil,
                credentials: [CredentialRule]? = nil) {
        self.forms = forms; self.stamps = stamps; self.badges = badges; self.credentials = credentials
    }
    public func form(_ id: String) -> FormRule? { forms?.first { $0.id == id } }
}

// MARK: - Engine files (YAML + JavaScript)

/// The engine file an enterprise customer writes or updates. Always installed as a package engine.
struct EngineFile: Decodable {
    var id: String
    var name: String
    var type: EngineType
    var version: String?
    var signature: String?
    var settings: [String: String]?
    var script: String?
    var passport: PassportRules?
    var flights: [String]?
}

public extension EngineDescriptor {
    /// Reads an engine file. Whatever the file says, it becomes a package engine (defaults ship in the app).
    static func fromYAML(_ text: String) throws -> EngineDescriptor {
        let file = try YAMLDecoder().decode(EngineFile.self, from: text)
        return EngineDescriptor(id: file.id, name: file.name, type: file.type, tier: .package,
                                version: file.version ?? "1.0", signature: file.signature,
                                settings: file.settings ?? [:], script: file.script,
                                passport: file.passport, flights: file.flights)
    }

    func yaml() throws -> String { try YAMLEncoder().encode(self) }
}

// MARK: - What the Engines ask of the Passport

public extension EngineRunner {
    /// Forms and Stamps the package engines' rules call for, given the journey as it is now.
    func passportRequests(for journey: Journey) -> [PassportRequest] {
        var out: [PassportRequest] = []
        for engine in packageEngines.values.sorted(by: { $0.id < $1.id }) {
            guard let rules = engine.passport else { continue }
            for rule in rules.forms ?? [] {
                guard let when = rule.when else { continue }
                for ref in Self.matches(when, in: journey) {
                    out.append(PassportRequest(kind: .form, engineId: engine.id, ruleId: rule.id, title: rule.title,
                                               prompt: rule.prompt, stampId: rule.stamp,
                                               stampTitle: rule.stampTitle ?? rule.title, ref: ref))
                }
            }
            for rule in rules.stamps ?? [] {
                for ref in Self.matches(rule.when, in: journey) {
                    out.append(PassportRequest(kind: .stamp, engineId: engine.id, ruleId: rule.id, title: rule.title,
                                               stampId: rule.id, stampTitle: rule.title, ref: ref))
                }
            }
        }
        return out
    }

    /// Where in the journey a rule's event has happened.
    static func matches(_ when: PassportWhen, in journey: Journey) -> [PassportRef] {
        if when.event == .journeyArrived {
            return journey.status == .arrived ? [PassportRef(journeyId: journey.id, journeyTitle: journey.title)] : []
        }
        return journey.boardingPasses.filter { bp in
            if let flight = when.flight, bp.flightId != flight { return false }
            if let step = when.step, bp.title.caseInsensitiveCompare(step) != .orderedSame { return false }
            switch when.event {
            case .flightDeparted:
                let flown: [FlightStatus] = [.departed, .inFlight, .landed, .closed]
                return bp.departedAt != nil || flown.contains(bp.status)
            case .flightLanded:
                return bp.landedAt != nil || bp.status == .landed || bp.status == .closed
            case .deliverableFiled:
                return journey.deliverables.contains { $0.boardingPassId == bp.id && $0.status == .filed }
            case .journeyArrived:
                return false
            }
        }.map { Self.ref(for: $0, in: journey) }
    }

    static func ref(for bp: BoardingPass?, in journey: Journey) -> PassportRef {
        PassportRef(journeyId: journey.id, journeyTitle: journey.title, boardingPassId: bp?.id,
                    boardingPassCode: bp?.code, stepTitle: bp?.title)
    }

    /// Badges and Credential levels the engines' rules award for the Stamps in this Passport.
    static func passportAwards(for passport: Passport, engines: [EngineDescriptor], now: Date) -> PassportAwards {
        var awards = PassportAwards()
        var held = passport.badges
        for engine in engines {
            for rule in engine.passport?.badges ?? [] where !held.contains(where: { $0.ruleId == rule.id }) {
                guard !rule.requires.isEmpty, rule.requires.allSatisfy({ passport.hasStamp($0) }) else { continue }
                let stampIds = rule.requires.compactMap { id in passport.stamps.first { $0.ruleId == id }?.id }
                let badge = PassportBadge(id: Ids.make("PB"), ruleId: rule.id, title: rule.title, summary: rule.summary,
                                          engineId: engine.id, stampIds: stampIds, awardedAt: now)
                awards.badges.append(badge)
                held.append(badge)
            }
        }
        for engine in engines {
            let ownBadges = Set((engine.passport?.badges ?? []).map(\.id))
            for rule in engine.passport?.credentials ?? [] {
                let counted: Set<String> = rule.badges.map { Set($0) } ?? ownBadges
                let earned = held.filter { counted.contains($0.ruleId) }
                let levels = rule.levels.sorted { $0.level < $1.level }
                guard let reached = levels.last(where: { $0.badges <= earned.count && $0.badges > 0 }) else { continue }
                let current = passport.credentials.first { $0.ruleId == rule.id }?.level ?? 0
                guard reached.level > current else { continue }
                awards.credentials.append(PassportCredential(
                    id: Ids.make("PC"), ruleId: rule.id, title: rule.title, engineId: engine.id,
                    level: reached.level, levelTitle: reached.title, maxLevel: levels.last?.level ?? reached.level,
                    badgeIds: earned.map(\.id), firstAwardedAt: now, awardedAt: now))
            }
        }
        return awards
    }
}

// MARK: - Known actions (for "Verify an action")

/// An action an engine knows for a flight, offered in the "Verify an action" form. Verifying it places
/// the engine's stamp, so it counts toward badges and credential levels.
public struct KnownAction: Hashable, Identifiable, Sendable {
    public var engineId: String
    public var stampId: String
    public var title: String
    public var id: String { stampId }
}

public extension EngineRunner {
    /// Actions the engines know for this boarding pass: forms and stamps whose rule names its flight or
    /// step, plus script-only forms of the engines riding on it.
    static func knownActions(for bp: BoardingPass, engines: [EngineDescriptor]) -> [KnownAction] {
        var out: [KnownAction] = []
        func applies(_ when: PassportWhen?) -> Bool {
            guard let when else { return false }
            if let flight = when.flight { return flight == bp.flightId }
            if let step = when.step { return bp.title.caseInsensitiveCompare(step) == .orderedSame }
            return false
        }
        for engine in engines {
            guard let rules = engine.passport else { continue }
            let rides = bp.engineIds.contains(engine.id)
            for f in rules.forms ?? [] where applies(f.when) || (f.when == nil && rides) {
                out.append(KnownAction(engineId: engine.id, stampId: f.stamp, title: f.stampTitle ?? f.title))
            }
            for st in rules.stamps ?? [] where applies(st.when) {
                out.append(KnownAction(engineId: engine.id, stampId: st.id, title: st.title))
            }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.stampId).inserted }
    }
}
