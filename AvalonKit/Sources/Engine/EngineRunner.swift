// Map
// Does: Runs the Engines in order and limits what each may do. Engines only report; they never change a journey.
// Domain: EngineDescriptor, Finding, Proposal, PassportRequest
// Interactions: I-11, I-12

import Foundation
import Model
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

// Engine -> Finding -> (Proposal) -> Captain approves -> GroundCrew -> ActionRecord -> Event
//
// The EngineRunner lives inside the FlightTower on the Captain's device. It verifies package
// engine signatures, loads the engines of the boarding pass being evaluated (engines ride on one
// Flight), runs them by type (security, analytics, contentBehavior) and limits what each type may
// output. Engines never change Journey state: they only return Findings.

/// What set the Engines off.
public enum EngineTrigger: String, Codable, Sendable { case onProposal, onEvent, onAppOpen, onSchedule }

/// What an Engine gets to look at. A copy, so it can't change anything.
public struct EngineContext {
    public var trigger: EngineTrigger
    public var now: Date
    public var journey: Journey
    public var boardingPass: BoardingPass?
    public var proposal: Proposal?
    public var credential: Credential?
    public var settings: [String: String] = [:]
}

/// A change an Engine suggests.
public struct Recommendation: Hashable, Sendable {
    public var message: String
    public var statusChange: StatusChange?
    public var actions: [ActionRequest]
    public init(message: String, statusChange: StatusChange? = nil, actions: [ActionRequest] = []) {
        self.message = message; self.statusChange = statusChange; self.actions = actions
    }
}

/// An engine asking the Passport for a Form (by form rule id) or to have the person confirm a Stamp.
public struct PassportAsk: Hashable, Sendable {
    public var form: String?
    public var stamp: String?
    public var title: String?
    public init(form: String? = nil, stamp: String? = nil, title: String? = nil) {
        self.form = form; self.stamp = stamp; self.title = title
    }
}

/// What an Engine returns, before its type's limits are applied.
public struct FindingDraft: Hashable, Sendable {
    public var severity: FindingSeverity
    /// Empty when the draft only asks something of the Passport; then no Finding is recorded.
    public var message: String
    public var recommendation: Recommendation?
    public var passport: PassportAsk?
    public init(_ severity: FindingSeverity, _ message: String, recommendation: Recommendation? = nil,
                passport: PassportAsk? = nil) {
        self.severity = severity; self.message = message; self.recommendation = recommendation; self.passport = passport
    }
}

/// An engine compiled into the app (default tier).
public protocol NativeEngine {
    var descriptor: EngineDescriptor { get set }
    func evaluate(_ context: EngineContext) -> [FindingDraft]
}

/// Runs package engine scripts. The script must define `function evaluate(context)` returning an
/// array of `{severity, message, recommendation: {message, statusChange: {status, reason, cause}}}`
/// and/or `{passport: {form}}` / `{passport: {stamp, title}}`.
/// No native functions are exposed to the script (no bridges to storage, network or notifications).
public protocol ScriptRuntime {
    /// Runs one script and returns its answer as text.
    func run(script: String, contextJSON: String) throws -> String
}

/// Why a script failed.
public enum EngineError: Error, LocalizedError {
    case runtimeUnavailable
    case script(String)
    case timedOut(seconds: Double)
    public var errorDescription: String? {
        switch self {
        case .runtimeUnavailable: return "JavaScript runtime unavailable on this platform"
        case .script(let message): return "Engine script error: \(message)"
        case .timedOut(let seconds): return "it ran longer than \(seconds.formatted()) seconds"
        }
    }
}

#if canImport(JavaScriptCore)
/// Sandboxed JavaScriptCore runtime: a fresh JSContext per run, nothing bridged in.
///
/// Build 34: each run has its own thread and a time limit, so a script that never ends can't freeze the app.
/// JavaScriptCore has no public way to stop a running script, so the thread of one that times out is left
/// behind; the EngineRunner then stops using that engine, so at most one such thread exists per engine.
public final class JavaScriptCoreRuntime: ScriptRuntime {
    public let timeLimit: TimeInterval
    public init(timeLimit: TimeInterval = 2) { self.timeLimit = timeLimit }

    /// Carries the result from the script's thread. Written once before `done` is signalled, read after.
    private final class Box: @unchecked Sendable {
        let done = DispatchSemaphore(value: 0)
        var result: Result<String, Error>?
    }

    /// Runs the script on its own thread and gives up after the time limit.
    public func run(script: String, contextJSON: String) throws -> String {
        let box = Box()
        let thread = Thread {
            box.result = Result { try Self.evaluate(script: script, contextJSON: contextJSON) }
            box.done.signal()
        }
        thread.name = "Avalon engine script"
        thread.stackSize = 2 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
        guard box.done.wait(timeout: .now() + timeLimit) == .success, let result = box.result else {
            throw EngineError.timedOut(seconds: timeLimit)
        }
        return try result.get()
    }

    private static func evaluate(script: String, contextJSON: String) throws -> String {
        guard let context = JSContext() else { throw EngineError.runtimeUnavailable }
        var thrown: String?
        context.exceptionHandler = { _, exception in thrown = exception?.toString() ?? "unknown error" }
        context.evaluateScript(script)
        if let thrown { throw EngineError.script(thrown) }
        context.setObject(contextJSON, forKeyedSubscript: "__avalonContext" as NSString)
        let result = context.evaluateScript(
            "JSON.stringify(typeof evaluate === 'function' ? (evaluate(JSON.parse(__avalonContext)) || []) : [])")
        if let thrown { throw EngineError.script(thrown) }
        guard let text = result?.toString(), text != "undefined" else { return "[]" }
        return text
    }
}
#endif

/// Everything one run produced.
public struct EngineResult {
    public var findings: [Finding] = []
    public var raisedProposals: [Proposal] = []
    /// Forms and Stamps scripts asked the Passport for.
    public var passportRequests: [PassportRequest] = []
    public var blocked: Bool { findings.contains { $0.severity == .block } }
    public var blockMessages: [String] { findings.filter { $0.severity == .block }.map(\.message) }
}

/// Holds the Engines, checks each package engine, and runs them.
public final class EngineRunner {
    public let runOrder: [EngineType] = EngineType.allCases.sorted { $0.runRank < $1.runRank }
    public private(set) var defaults: [NativeEngine]
    public private(set) var packageEngines: [String: EngineDescriptor] = [:]
    public private(set) var rejectedEngines: [String: String] = [:]
    /// Engines whose script ran past the time limit. Not run again until the app restarts.
    public private(set) var stoppedEngines: Set<String> = []
    public var runtime: ScriptRuntime?
    /// Which engine code may run (build 34).
    public let trust: EngineTrust

    public init(defaults: [NativeEngine] = EngineRunner.standardDefaults(), runtime: ScriptRuntime? = nil,
                trust: EngineTrust = .shipped) {
        self.defaults = defaults
        self.trust = trust
        #if canImport(JavaScriptCore)
        self.runtime = runtime ?? JavaScriptCoreRuntime()
        #else
        self.runtime = runtime
        #endif
    }

    /// The Engines that ship in the app.
    public static func standardDefaults() -> [NativeEngine] {
        [SecurityEngine(), FlightChecksEngine(), DelayEngine()]
    }

    public var loadedEngineIds: [String] { defaults.map(\.descriptor.id) + packageEngines.keys.sorted() }

    /// An Engine's details, by id.
    public func descriptor(_ id: String) -> EngineDescriptor? {
        defaults.first { $0.descriptor.id == id }?.descriptor ?? packageEngines[id]
    }

    /// Package engines must carry a signature: the SHA-256 of their script, or of an empty string for an
    /// engine with Passport rules only.
    public func verifySignature(_ engine: EngineDescriptor) -> Bool {
        guard let signature = engine.signature else { return false }
        return Hashing.sha256(engine.script ?? "") == signature
    }

    /// Registers a package engine, replacing an earlier version with the same id (that is how an enterprise
    /// customer updates an engine). Returns false and records the reason when it is rejected.
    /// Interaction I-12: Install an engine.
    @discardableResult
    public func register(_ engine: EngineDescriptor) -> Bool {
        guard engine.tier == .package else {
            rejectedEngines[engine.id] = "Only package engines can be registered; defaults ship in the app"
            return false
        }
        guard !defaults.contains(where: { $0.descriptor.id == engine.id }) else {
            rejectedEngines[engine.id] = "A package engine cannot replace a default engine"
            return false
        }
        guard verifySignature(engine) else {
            rejectedEngines[engine.id] = "Signature does not match script"
            return false
        }
        // Build 34, the engine lock. Every way in (engine file, hub file, saved journey) ends here.
        if let refusal = trust.refusal(for: engine) {
            rejectedEngines[engine.id] = refusal
            return false
        }
        packageEngines[engine.id] = engine
        rejectedEngines[engine.id] = nil
        return true
    }

    /// Updates a default engine's settings (for example the Delay engine's graceHours).
    public func setDefaultSetting(engineId: String, key: String, value: String) {
        for i in defaults.indices where defaults[i].descriptor.id == engineId {
            defaults[i].descriptor.settings[key] = value
        }
    }

    /// One setting of an Engine.
    public func setting(engineId: String, key: String) -> String? {
        descriptor(engineId)?.settings[key]
    }

    /// Why an engine was rejected, if it was.
    public func rejection(_ engineId: String) -> String? { rejectedEngines[engineId] }

    /// Runs every applicable engine in run order and applies the per-type limits.
    /// Once a security engine blocks, later types do not run.
    /// Interaction I-11: Run the Engines.
    public func run(_ base: EngineContext) -> EngineResult {
        var result = EngineResult()
        let flightEngineIds = Set(base.boardingPass?.engineIds ?? [])

        for type in runOrder {
            if result.blocked { break }
            let natives = defaults.filter { $0.descriptor.type == type }
            let scripts = packageEngines.values
                .filter { $0.type == type && $0.hasCode && flightEngineIds.contains($0.id) && !stoppedEngines.contains($0.id) }
                .sorted { $0.id < $1.id }

            for engine in natives {
                var context = base
                context.settings = engine.descriptor.settings
                collect(engine.evaluate(context), from: engine.descriptor, base: base, into: &result)
            }
            for engine in scripts {
                var context = base
                context.settings = engine.settings
                collect(runScript(engine, context: context), from: engine, base: base, into: &result)
            }
        }
        return result
    }

    /// Applies an Engine type's limits to what it returned.
    private func collect(_ drafts: [FindingDraft], from engine: EngineDescriptor, base: EngineContext,
                         into result: inout EngineResult) {
        for draft in drafts {
            if let ask = draft.passport, let request = passportRequest(ask, from: engine, base: base) {
                result.passportRequests.append(request)
            }
            if draft.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            // Enforce the type limit: contentBehavior may only inform, analytics may not block.
            let severity = min(draft.severity, engine.type.maxSeverity)
            let finding = Finding(id: Ids.make("FN"), engineId: engine.id, engineType: engine.type,
                                  boardingPassId: base.boardingPass?.id, proposalId: base.proposal?.id,
                                  severity: severity, message: draft.message,
                                  recommendation: draft.recommendation?.message, createdAt: base.now)
            result.findings.append(finding)

            if let rec = draft.recommendation, engine.type.mayRaiseProposal,
               rec.statusChange != nil || !rec.actions.isEmpty {
                var proposal = Proposal(boardingPassId: base.boardingPass?.id, authorId: engine.id,
                                        authorType: .engine, reportedAt: base.now, message: rec.message,
                                        statusChange: rec.statusChange, actionRequests: rec.actions)
                proposal.findingIds = [finding.id]
                result.raisedProposals.append(proposal)
            }
        }
    }

    /// Turns a script's request into one for the Passport.
    private func passportRequest(_ ask: PassportAsk, from engine: EngineDescriptor, base: EngineContext) -> PassportRequest? {
        let ref = Self.ref(for: base.boardingPass, in: base.journey)
        if let formId = ask.form, let rule = engine.passport?.form(formId) {
            var request = PassportRequest(kind: .form, engineId: engine.id, ruleId: rule.id, title: rule.title, prompt: rule.prompt,
                                          stampId: rule.stamp, stampTitle: rule.stampTitle ?? rule.title, ref: ref,
                                          arrival: rule.arrival)
            request.authorizer = rule.authorizer
            request.isQuiz = rule.quiz != nil ? true : nil
            return request
        }
        if let stampId = ask.stamp, !stampId.isEmpty {
            let title = ask.title ?? stampId
            return PassportRequest(kind: .stamp, engineId: engine.id, ruleId: stampId, title: title,
                                   stampId: stampId, stampTitle: title, ref: ref)
        }
        return nil
    }

    /// Runs a package engine's script, and stops using it if it takes too long.
    private func runScript(_ engine: EngineDescriptor, context: EngineContext) -> [FindingDraft] {
        guard let runtime, let script = engine.script else {
            return [FindingDraft(.info, "\(engine.name) skipped: no script runtime")]
        }
        do {
            let output = try runtime.run(script: script, contextJSON: ScriptContext.json(context))
            let decoded = try JSONDecoder().decode([ScriptFinding].self, from: Data(output.utf8))
            return decoded.map { $0.draft }
        } catch let error as EngineError {
            if case .timedOut = error {
                stoppedEngines.insert(engine.id)
                return [FindingDraft(.warning, "\(engine.name) was stopped: \(error.localizedDescription). It won't run again until Avalon restarts.")]
            }
            return [FindingDraft(.info, "\(engine.name) failed: \(error.localizedDescription)")]
        } catch {
            return [FindingDraft(.info, "\(engine.name) failed: \(error.localizedDescription)")]
        }
    }
}

// MARK: - What a script sees and returns

/// What a script sees, as plain data.
struct ScriptContext: Encodable {
    /// The leg, as a script sees it.
    struct Pass: Encodable {
        var id, code, title, kind, status: String
        var eta: String?
        var waitingOn: String?
        var daysWaiting: Int?
        var daysToEta: Int?
    }
    var trigger: String
    var now: String
    var journeyTitle: String
    var boardingPass: Pass?
    var proposalMessage: String?
    var settings: [String: String]

    /// The context as text for the script.
    static func json(_ c: EngineContext) -> String {
        let iso = ISO8601DateFormatter()
        var pass: Pass?
        if let bp = c.boardingPass {
            pass = Pass(id: bp.id, code: bp.code, title: bp.title, kind: bp.kind.rawValue, status: bp.status.rawValue,
                        eta: bp.eta.map { iso.string(from: $0) }, waitingOn: bp.waitingOn?.kind.rawValue,
                        daysWaiting: bp.waitingOn.map { Calendar.current.dateComponents([.day], from: $0.since, to: c.now).day ?? 0 },
                        daysToEta: bp.eta.map { Calendar.current.dateComponents([.day], from: c.now, to: $0).day ?? 0 })
        }
        let value = ScriptContext(trigger: c.trigger.rawValue, now: iso.string(from: c.now), journeyTitle: c.journey.title,
                                  boardingPass: pass, proposalMessage: c.proposal?.message, settings: c.settings)
        let data = (try? JSONEncoder().encode(value)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}

/// What a script may answer.
struct ScriptFinding: Decodable {
    /// A script's suggestion.
    struct Rec: Decodable {
        /// The change it suggests.
        struct Change: Decodable { var status: String?; var reason: String?; var cause: String? }
        var message: String
        var statusChange: Change?
    }
    /// What it asks of the Passport.
    struct Ask: Decodable { var form: String?; var stamp: String?; var title: String? }
    var severity: String?
    var message: String?
    var recommendation: Rec?
    var passport: Ask?

    var draft: FindingDraft {
        var rec: Recommendation?
        if let r = recommendation {
            var change: StatusChange?
            if let c = r.statusChange {
                change = StatusChange(status: c.status.flatMap(FlightStatus.init(rawValue:)), reason: c.reason,
                                      cause: c.cause.flatMap(WaitingCause.init(rawValue:)))
            }
            rec = Recommendation(message: r.message, statusChange: change)
        }
        let ask = passport.map { PassportAsk(form: $0.form, stamp: $0.stamp, title: $0.title) }
        return FindingDraft(FindingSeverity(rawValue: severity ?? "info") ?? .info, message ?? "",
                            recommendation: rec, passport: ask)
    }
}
