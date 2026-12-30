// Map
// Does: Turns an Engine's Passport rules into requests for Forms, and into earned Badges.
// Domain: PassportRules, PassportRequest, PassportBadge, PassportCredential
// Interactions: I-13, I-16

import Foundation
import Model
import Passport

// MARK: - What the Engines ask of the Passport

public extension EngineRunner {
    /// Forms and Stamps the package engines' rules call for, given the journey as it is now.
    /// Interaction I-13: Ask for a Form.
    func passportRequests(for journey: Journey) -> [PassportRequest] {
        var out: [PassportRequest] = []
        for engine in packageEngines.values.sorted(by: { $0.id < $1.id }) {
            guard let rules = engine.passport else { continue }
            for rule in rules.forms ?? [] {
                guard let when = rule.when else { continue }
                for ref in Self.matches(when, in: journey) {
                    var request = PassportRequest(kind: .form, engineId: engine.id, ruleId: rule.id, title: rule.title,
                                                  prompt: rule.prompt, stampId: rule.stamp,
                                                  stampTitle: rule.stampTitle ?? rule.title, ref: ref,
                                                  media: rule.media,
                                                  questions: rule.quiz.map { $0.draw().map(\.formQuestion) } ?? rule.questions,
                                                  arrival: rule.arrival)
                    request.authorizer = rule.authorizer
                    request.isQuiz = rule.quiz != nil ? true : nil
                    out.append(request)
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

    /// Which journey and leg a Form belongs to.
    static func ref(for bp: BoardingPass?, in journey: Journey) -> PassportRef {
        PassportRef(journeyId: journey.id, journeyTitle: journey.title, boardingPassId: bp?.id,
                    boardingPassCode: bp?.code, stepTitle: bp?.title)
    }

    /// Badges and Credential levels the engines' rules award for the Stamps in this Passport.
    /// Interaction I-16: Earn Badges and Credentials.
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
        /// True when the rule covers this leg.
        func applies(_ when: PassportWhen?) -> Bool {
            guard let when else { return false }
            if let flight = when.flight { return flight == bp.flightId }
            if let step = when.step { return bp.title.caseInsensitiveCompare(step) == .orderedSame }
            return false
        }
        for engine in engines {
            guard let rules = engine.passport else { continue }
            let rides = bp.engineIds.contains(engine.id)
            // Build 44: an approval, a graded quiz and an arrival come from the real thing, never from saying so.
            for f in rules.forms ?? [] where f.authorizer == nil && f.quiz == nil && f.arrival == nil
                && (applies(f.when) || (f.when == nil && rides)) {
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
