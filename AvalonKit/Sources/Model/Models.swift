// Map
// Does: The domain model: hubs, airports, airlines, flights, journeys, legs, people, proposals and records.
// Domain: Hub, Airport, Airline, Flight, FlightWaypoint, HubPackage, JourneyTemplate, JourneyStep, Journey, BoardingPass, Waypoint, Deliverable, WaitingOn, Destination, TowerMember, CrewMember, BusinessContact, BusinessAddress, Credential, StorageGrant, Connector, Repository, Proposal, StatusChange, DeliverableNotice, ActionRequest, ActionRecord, Finding, AtlasEntry, EngineDescriptor, SettledItem, CrewDuty
// Interactions: none

import Foundation

// Source of truth: spec/domain-model.md. Drawn in spec/domain-map.md.
// The client owns the airport, one device writes, nothing is overwritten,
// every delay names its bottleneck, and a human reviews every document.

// MARK: - Enumerations

/// Where a leg is, from proposed to closed.
public enum FlightStatus: String, Codable, CaseIterable, Sendable {
    case proposed, scheduled, boarding, departed
    case inFlight = "in-flight"
    case holding, delayed, landed, closed, cancelled

    /// Statuses where the flight is finished and delay rules no longer apply.
    public var isTerminal: Bool { self == .landed || self == .closed || self == .cancelled }
}

/// Who or what is holding a leg.
public enum WaitingCause: String, Codable, CaseIterable, Sendable {
    case passenger, document, flight, airline, external
}

/// A leg is either a flight or a Customs step.
public enum BoardingKind: String, Codable, Sendable {
    case flight     // operated by an Airline
    case customs    // a decision step held by the Captain (review, sign, approve)
}

/// Where the whole journey is.
public enum JourneyStatus: String, Codable, Sendable { case active, paused, arrived, abandoned }
/// Whether the journey's goal was reached.
public enum DestinationStatus: String, Codable, Sendable { case active, achieved }

/// What someone may do on the client's side. Only a Captain or Co-Captain commits changes.
public enum TowerRole: String, Codable, CaseIterable, Sendable {
    case captain, coCaptain, passenger, observer
    /// Only Captains and Co-Captains may commit changes to Journey state.
    public var canCommit: Bool { self == .captain || self == .coCaptain }
    /// For people to read.
    public var title: String {
        switch self {
        case .captain: return "Captain"
        case .coCaptain: return "Co-Captain"
        case .passenger: return "Passenger"
        case .observer: return "Observer"
        }
    }
}

/// An airline person's role on a leg.
public enum CrewRole: String, Codable, CaseIterable, Sendable { case pilot, coPilot, crew }

/// Build 47: someone's place in Crew Bay, which decides when a passenger's call reaches them.
public enum CrewDuty: String, Codable, CaseIterable, Sendable {
    case crew, pilot, coPilot, coCaptain, captain, brigadier

    /// The step on the ladder: 4 is asked first, 1 last. The Brigadier isn't on it: he can step in at any time.
    public var level: Int? {
        switch self {
        case .crew: return 4
        case .pilot, .coPilot: return 3
        case .coCaptain: return 2
        case .captain: return 1
        case .brigadier: return nil
        }
    }
    /// What they may do in the room itself.
    public var role: TowerRole {
        switch self {
        case .captain: return .captain
        case .coCaptain: return .coCaptain
        default: return .observer
        }
    }
    /// For people to read.
    public var title: String {
        switch self {
        case .crew: return "Crew"
        case .pilot: return "Pilot"
        case .coPilot: return "Co-Pilot"
        case .coCaptain: return "Co-Captain"
        case .captain: return "Captain"
        case .brigadier: return "Brigadier"
        }
    }
}

/// A person or an AI agent. Both can only propose.
public enum CrewKind: String, Codable, Sendable { case human, agent }

/// What a Credential allows.
public enum Permission: String, Codable, CaseIterable, Sendable { case read, propose, invite, observe }
/// Whether a Credential belongs to a member or to crew.
public enum RecipientKind: String, Codable, Sendable { case member, crew }
/// Whether access still works.
public enum CredentialStatus: String, Codable, Sendable { case active, revoked, expired }

/// A document's path: sent, received, reviewed, filed.
public enum DeliverableStatus: String, Codable, CaseIterable, Sendable { case sent, received, reviewed, filed }

/// What became of a proposal.
public enum ProposalStatus: String, Codable, Sendable {
    case pending, approved, rejected, autoApproved, blocked
}
/// Who wrote a proposal or caused an event.
public enum AuthorType: String, Codable, Sendable {
    case crew, member, engine, concierge, tower

    /// Files from build 7 and earlier say "plugin"; they read as `engine`.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "plugin" { self = .engine; return }
        guard let value = AuthorType(rawValue: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown author type \(raw)"))
        }
        self = value
    }

    /// The name used inside event hashes. Engines keep the pre-build-8 name so older event logs still verify.
    var hashName: String { self == .engine ? "plugin" : rawValue }
}

/// The only actions Ground Crew can carry out. Nothing outside this list can run.
public enum ActionType: String, Codable, CaseIterable, Sendable {
    case notify, addCalendarEvent, verifyDeliverable, shareFolderLink, revokeFolderLink
    case issueCredential, revokeCredential, remindCustoms, updateEta
}
/// How an action ended.
public enum ActionResult: String, Codable, Sendable { case success, failed, skipped }

/// How serious a finding is. Only a block stops something.
public enum FindingSeverity: String, Codable, CaseIterable, Comparable, Sendable {
    case info, warning, block
    private var rank: Int {
        switch self {
        case .info: return 0
        case .warning: return 1
        case .block: return 2
        }
    }
    public static func < (a: Self, b: Self) -> Bool { a.rank < b.rank }
}

/// The three engine types. The EngineRunner orders engines by type and limits what each may output.
public enum EngineType: String, Codable, CaseIterable, Sendable {
    case security, analytics, contentBehavior

    /// runOrder: security, analytics, contentBehavior
    public var runRank: Int {
        switch self {
        case .security: return 0
        case .analytics: return 1
        case .contentBehavior: return 2
        }
    }

    /// security: block, warning, info / analytics: warning, info / contentBehavior: info only
    public var maxSeverity: FindingSeverity {
        switch self {
        case .security: return .block
        case .analytics: return .warning
        case .contentBehavior: return .info
        }
    }
    /// Only analytics engines may turn a recommendation into a Proposal.
    public var mayRaiseProposal: Bool { self == .analytics }
}

/// Default engines ship in the app; package engines arrive in a file.
public enum EngineTier: String, Codable, Sendable { case `default`, package }

/// What is linked: storage or a calendar.
public enum ConnectorType: String, Codable, Sendable { case storage, calendar }
/// Whether the link still works.
public enum ConnectorStatus: String, Codable, Sendable { case linked, expired, revoked }

// MARK: - People and providers

/// Someone on the client's side of a journey.
public struct TowerMember: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var role: TowerRole
    /// Never sent to providers.
    public var contact: String?
    public init(id: String, displayName: String, role: TowerRole, contact: String? = nil) {
        self.id = id; self.displayName = displayName; self.role = role; self.contact = contact
    }
}

/// A person or AI agent working for an Airline on a BoardingPass.
public struct CrewMember: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var role: CrewRole
    public var kind: CrewKind
    public var airlineId: String
    public var contact: String?
    public init(id: String, displayName: String, role: CrewRole, kind: CrewKind = .human,
                airlineId: String, contact: String? = nil) {
        self.id = id; self.displayName = displayName; self.role = role; self.kind = kind
        self.airlineId = airlineId; self.contact = contact
    }
}

/// A professional service provider (the firm).
public struct Airline: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var type: String
    /// The firm's public business card (optional).
    public var contact: BusinessContact?
    /// Build 27: where the firm is, for the Stops map (optional; the provider's public business address).
    public var address: BusinessAddress?
    /// Build 39: the firm running this airline, once one has signed on. `name` is the practice (Sales
    /// Transformation) and stays the same. Nil while the airport runs the practice itself.
    public var firm: String?
    public init(id: String, name: String, type: String, contact: BusinessContact? = nil, address: BusinessAddress? = nil,
                firm: String? = nil) {
        self.id = id; self.name = name; self.type = type; self.contact = contact; self.address = address; self.firm = firm
    }

    /// What people see: "Northwind-Sales Transformation", or just the practice.
    public var displayName: String {
        guard let firm = firm?.trimmingCharacters(in: .whitespacesAndNewlines), !firm.isEmpty else { return name }
        return "\(firm)-\(name)"
    }
}

/// Build 27: a provider's public business address. Coordinates are optional; the app looks the address up
/// on the device when they're missing. Never the Captain's or a traveler's own address.
public struct BusinessAddress: Codable, Hashable, Sendable {
    public var street: String
    public var latitude: Double?
    public var longitude: Double?
    public init(street: String, latitude: Double? = nil, longitude: Double? = nil) {
        self.street = street; self.latitude = latitude; self.longitude = longitude
    }
}

/// One domain of expertise inside a Hub, with the Airlines (service providers) that serve it.
public struct Airport: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    /// One line under the name, e.g. "Persuasion and Sales success without stress".
    public var summary: String?
    public var airlineIds: [String]
    public var contact: BusinessContact?
    /// Build 39: who owns the airport and answers for the whole journey, as they want to be named.
    public var brigadier: String?
    /// Build 48: where its public flight list is (https), so everyone with this hub file sees what's coming up.
    public var flightList: String?
    public init(id: String, name: String, summary: String? = nil, airlineIds: [String] = [], contact: BusinessContact? = nil,
                brigadier: String? = nil, flightList: String? = nil) {
        self.flightList = flightList
        self.id = id; self.name = name; self.summary = summary; self.airlineIds = airlineIds; self.contact = contact
        self.brigadier = brigadier
    }
}

/// Content with specific domains of expertise. Each domain is an Airport.
public struct Hub: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var contact: BusinessContact?
    public init(id: String, name: String, summary: String, contact: BusinessContact? = nil) {
        self.id = id; self.name = name; self.summary = summary; self.contact = contact
    }
}

/// A business card published by a Hub, Airport or Airline: what a firm prints on its own card.
/// Allowed in YAML because the firm chooses to be reachable. Personal contact details of Passengers and
/// tower members are never put in YAML. The photo travels as an https link the app downloads, never as an image.
public struct BusinessContact: Codable, Hashable, Sendable {
    /// A named person at the firm, e.g. "Joe Ramirez". Optional.
    public var name: String?
    public var jobTitle: String?
    public var organization: String?
    public var phone: String?
    public var email: String?
    public var website: String?
    /// https only. Anything else is dropped by `sanitized()`.
    public var photoURL: String?

    public init(name: String? = nil, jobTitle: String? = nil, organization: String? = nil, phone: String? = nil,
                email: String? = nil, website: String? = nil, photoURL: String? = nil) {
        self.name = name; self.jobTitle = jobTitle; self.organization = organization; self.phone = phone
        self.email = email; self.website = website; self.photoURL = photoURL
    }

    /// Trimmed, empty fields removed, and the photo kept only if it is an https link.
    public func sanitized() -> BusinessContact {
        /// Trims a field, and drops it when empty.
        func clean(_ value: String?) -> String? {
            guard let t = value?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        var c = BusinessContact(name: clean(name), jobTitle: clean(jobTitle), organization: clean(organization),
                                phone: clean(phone), email: clean(email), website: clean(website), photoURL: clean(photoURL))
        if let url = c.photoURL, !url.lowercased().hasPrefix("https://") { c.photoURL = nil }
        if let site = c.website, !site.lowercased().hasPrefix("http") { c.website = "https://" + site }
        return c
    }

    /// True when there is nothing to show or save.
    public var isEmpty: Bool {
        [name, organization, phone, email, website].allSatisfy { ($0 ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The best label for the card: the person, else the firm.
    public var displayName: String { name ?? organization ?? email ?? phone ?? "Contact" }
}

// MARK: - Templates and packages (the product)

/// A reusable service offering published by an Airline.
public struct Flight: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var airlineId: String
    public var title: String
    public var description: String
    public var defaultDeliverables: [String]
    public var typicalDurationDays: Int
    public var engineIds: [String]
    public var version: String
    /// Where the service is delivered when it lives on another platform (a Udemy or LinkedIn Learning
    /// course page). https only. Optional.
    public var url: String?
    /// Build 25: the Flight's waypoints, in order, each with what it delivers. Optional: a Flight without
    /// them is one waypoint delivering `defaultDeliverables`.
    public var waypoints: [FlightWaypoint]?
    public init(id: String, airlineId: String, title: String, description: String,
                defaultDeliverables: [String], typicalDurationDays: Int,
                engineIds: [String] = [], version: String = "1.0", url: String? = nil, waypoints: [FlightWaypoint]? = nil) {
        self.id = id; self.airlineId = airlineId; self.title = title; self.description = description
        self.defaultDeliverables = defaultDeliverables; self.typicalDurationDays = typicalDurationDays
        self.engineIds = engineIds; self.version = version; self.url = url; self.waypoints = waypoints
    }
}

/// One step of a JourneyTemplate: an Airline's Flight or a Customs step held by the Captain.
public struct JourneyStep: Codable, Hashable, Sendable {
    public var kind: BoardingKind
    public var flightId: String?
    public var title: String?
    public var durationDays: Int?
    /// Build 24: what a customs step delivers (a flight step's deliverables come from its Flight).
    /// Every waypoint delivers something; see "Waypoints deliver" in spec/domain-model.md.
    public var deliverables: [String]?
    public init(flight flightId: String) { kind = .flight; self.flightId = flightId }
    public init(customs title: String, durationDays: Int = 3, deliverables: [String] = []) {
        kind = .customs; self.title = title; self.durationDays = durationDays
        self.deliverables = deliverables.isEmpty ? nil : deliverables
    }
}

/// A ready-made sequence of Flights toward a Destination.
public struct JourneyTemplate: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var destinationTitle: String
    public var successCriteria: [String]
    public var steps: [JourneyStep]
    public init(id: String, title: String, destinationTitle: String, successCriteria: [String], steps: [JourneyStep]) {
        self.id = id; self.title = title; self.destinationTitle = destinationTitle
        self.successCriteria = successCriteria; self.steps = steps
    }
}

/// Describes an Engine: the rules that read Avalon's YAML. Default engines ship in the app; package engines
/// arrive in a HubPackage or as an engine file an enterprise customer updates: YAML settings and Passport
/// rules plus a JavaScript `evaluate(context)` function.
public struct EngineDescriptor: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var type: EngineType
    public var tier: EngineTier
    public var version: String
    /// SHA-256 of `script` (of an empty string when there is no script), hex. Stand-in for real code
    /// signing; checked before a package engine runs.
    public var signature: String?
    public var settings: [String: String]
    public var script: String?
    /// When to ask for a Passport Form, award a Badge or raise a Credential level.
    public var passport: PassportRules?
    /// Flights (by flight id) this engine rides on when it is installed from a file.
    public var flights: [String]?
    public init(id: String, name: String, type: EngineType, tier: EngineTier, version: String = "1.0",
                signature: String? = nil, settings: [String: String] = [:], script: String? = nil,
                passport: PassportRules? = nil, flights: [String]? = nil) {
        self.id = id; self.name = name; self.type = type; self.tier = tier; self.version = version
        self.signature = signature; self.settings = settings; self.script = script
        self.passport = passport; self.flights = flights
    }
}

/// The sellable bundle: content, journey templates, flights, engines and connected providers.
public struct HubPackage: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var hubId: String
    public var publisher: String
    public var title: String
    public var summary: String
    public var version: String
    public var contentRefs: [String]
    public var journeyTemplates: [JourneyTemplate]
    public var flights: [Flight]
    public var engines: [EngineDescriptor]
    public var airports: [Airport]
    public var airlines: [Airline]
    public var customizedFor: String?
    public init(id: String, hubId: String, publisher: String, title: String, summary: String, version: String = "1.0",
                contentRefs: [String] = [], journeyTemplates: [JourneyTemplate] = [], flights: [Flight] = [],
                engines: [EngineDescriptor] = [], airports: [Airport] = [], airlines: [Airline] = [],
                customizedFor: String? = nil) {
        self.id = id; self.hubId = hubId; self.publisher = publisher; self.title = title; self.summary = summary
        self.version = version; self.contentRefs = contentRefs; self.journeyTemplates = journeyTemplates
        self.flights = flights; self.engines = engines; self.airports = airports; self.airlines = airlines
        self.customizedFor = customizedFor
    }
}

// MARK: - Journey and its parts

/// Where a journey is headed, and how success is judged.
public struct Destination: Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var successCriteria: [String]
    public var status: DestinationStatus
    public var achievedAt: Date?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, title: String, successCriteria: [String], status: DestinationStatus, achievedAt: Date? = nil) {
        self.id = id; self.title = title; self.successCriteria = successCriteria; self.status = status; self.achievedAt = achievedAt
    }
}

/// What holds a leg, and since when.
public struct WaitingOn: Codable, Hashable, Sendable {
    public var kind: WaitingCause
    public var ref: String?
    public var since: Date
    public init(kind: WaitingCause, ref: String? = nil, since: Date) { self.kind = kind; self.ref = ref; self.since = since }
}

/// A stage inside one Flight (naming decided build 25: a Journey is made of legs, one Flight each; a Flight
/// is made of waypoints; a waypoint is made of tiles, its deliverables). Every waypoint delivers something.
public struct Waypoint: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var dueAt: Date?
    public var reachedAt: Date?
    /// Build 25: what this waypoint delivers.
    public var deliverables: [String]?

    public init(id: String, title: String, dueAt: Date? = nil, reachedAt: Date? = nil, deliverables: [String]? = nil) {
        self.id = id; self.title = title; self.dueAt = dueAt; self.reachedAt = reachedAt; self.deliverables = deliverables
    }
}

/// Build 25: a waypoint as a Flight defines it (the plan), copied onto each boarding pass as a Waypoint.
public struct FlightWaypoint: Codable, Hashable, Sendable {
    public var title: String
    public var deliverables: [String]
    public init(title: String, deliverables: [String]) { self.title = title; self.deliverables = deliverables }
}

/// One instance of a Flight inside a Journey (or a Customs step).
public struct BoardingPass: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var code: String
    public var title: String
    public var kind: BoardingKind
    public var flightId: String?
    public var airlineId: String?
    public var status: FlightStatus
    public var originalEta: Date?
    public var eta: Date?
    public var departedAt: Date?
    public var landedAt: Date?
    public var lastContactAt: Date?
    public var dependsOn: [String]
    public var crewIds: [String]
    public var waypoints: [Waypoint]
    public var waitingOn: WaitingOn?
    public var deliverableIds: [String]
    public var engineIds: [String]
    /// Build 24: what this leg is expected to deliver, copied from its Flight (or customs step) when the
    /// journey starts. Journeys started before build 24 have none recorded.
    public var expectedDeliverables: [String]?
    /// Build 31: authority requests for moves on this leg (see Authority.swift).
    public var authority: [AuthorityRequest]?
    /// Build 44: promised items the Captain marked done or waived, because no filed document stands for them.
    public var settled: [SettledItem]?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, code: String, title: String, kind: BoardingKind, flightId: String? = nil, airlineId: String? = nil, status: FlightStatus, originalEta: Date? = nil, eta: Date? = nil, departedAt: Date? = nil, landedAt: Date? = nil, lastContactAt: Date? = nil, dependsOn: [String], crewIds: [String], waypoints: [Waypoint], waitingOn: WaitingOn? = nil, deliverableIds: [String], engineIds: [String], expectedDeliverables: [String]? = nil) {
        self.id = id; self.code = code; self.title = title; self.kind = kind; self.flightId = flightId; self.airlineId = airlineId; self.status = status; self.originalEta = originalEta; self.eta = eta; self.departedAt = departedAt; self.landedAt = landedAt; self.lastContactAt = lastContactAt; self.dependsOn = dependsOn; self.crewIds = crewIds; self.waypoints = waypoints; self.waitingOn = waitingOn; self.deliverableIds = deliverableIds; self.engineIds = engineIds
        self.expectedDeliverables = expectedDeliverables
    }
}

public extension BoardingPass {
    /// Build 41: this leg as its own provider may see it. Leaves out authority requests (they hold the Captain's
    /// notes), who exactly is being waited on, and the Engines.
    var shared: BoardingPass {
        BoardingPass(id: id, code: code, title: title, kind: kind, flightId: flightId, airlineId: airlineId, status: status,
                     originalEta: originalEta, eta: eta, departedAt: departedAt, landedAt: landedAt, lastContactAt: lastContactAt,
                     dependsOn: dependsOn, crewIds: crewIds, waypoints: waypoints,
                     waitingOn: waitingOn.map { WaitingOn(kind: $0.kind, since: $0.since) },
                     deliverableIds: deliverableIds, engineIds: [], expectedDeliverables: expectedDeliverables)
    }

    /// Build 41: this leg as any other provider may see it: code, status and ETA. Even its flight or airline id
    /// would give away what it is.
    var outline: BoardingPass {
        BoardingPass(id: id, code: code, title: code, kind: .flight, status: status, eta: eta,
                     dependsOn: [], crewIds: [], waypoints: [], deliverableIds: [], engineIds: [])
    }
}

/// Build 44: how a promised item was settled without a filed document.
public struct SettledItem: Codable, Hashable, Sendable {
    /// Done, or not needed after all.
    public enum Outcome: String, Codable, Sendable { case done, waived }
    public var title: String
    public var outcome: Outcome
    /// Why. Always there for a waiver.
    public var reason: String?
    /// The member who decided.
    public var by: String
    public var at: Date

    public init(title: String, outcome: Outcome, reason: String? = nil, by: String, at: Date) {
        self.title = title; self.outcome = outcome; self.reason = reason; self.by = by; self.at = at
    }
}

public extension Journey {
    /// Build 44: what a leg promised that is neither filed nor settled. A cancelled leg owes nothing.
    func outstanding(on bp: BoardingPass) -> [String] {
        guard bp.status != .cancelled else { return [] }
        var have = Set((bp.settled ?? []).map { $0.title.lowercased() })
        for d in deliverables where d.boardingPassId == bp.id && d.status == .filed { have.insert(d.title.lowercased()) }
        return (bp.expectedDeliverables ?? []).filter { !have.contains($0.lowercased()) }
    }

    /// Build 44: what still keeps this journey from arriving, once its legs have landed, in words.
    var leftToArrive: [(leg: BoardingPass, item: String)] {
        var left: [(leg: BoardingPass, item: String)] = []
        for bp in boardingPasses where bp.status != .cancelled {
            let toFile = deliverables.filter { $0.boardingPassId == bp.id && $0.status != .filed }
            let arriving = Set(toFile.map { $0.title.lowercased() })
            for item in outstanding(on: bp) where !arriving.contains(item.lowercased()) { left.append((bp, item)) }
            for document in toFile { left.append((bp, "File \(document.title)")) }
            for request in bp.authority ?? [] where request.state == .requested || request.state == .initiated {
                left.append((bp, "Answer: \(request.title)"))
            }
        }
        return left
    }

    /// True when every leg that wasn't cancelled has landed.
    var allLegsLanded: Bool {
        let counted = boardingPasses.filter { $0.status != .cancelled }
        return !counted.isEmpty && counted.allSatisfy { $0.status == .landed || $0.status == .closed }
    }
}

/// A document a provider owes. Avalon tracks it but never holds the file.
public struct Deliverable: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var boardingPassId: String
    public var title: String
    public var status: DeliverableStatus
    /// How the provider sent it to the Captain: patient portal, secure email, in person.
    public var sentVia: String?
    public var sentAt: Date?
    public var reviewedBy: String?
    public var filedPath: String?

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, boardingPassId: String, title: String, status: DeliverableStatus, sentVia: String? = nil, sentAt: Date? = nil, reviewedBy: String? = nil, filedPath: String? = nil) {
        self.id = id; self.boardingPassId = boardingPassId; self.title = title; self.status = status; self.sentVia = sentVia; self.sentAt = sentAt; self.reviewedBy = reviewedBy; self.filedPath = filedPath
    }
}

/// A folder in the Captain's own storage, reached through a Connector.
public struct Repository: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var connectorId: String
    public var path: String
    public var ownerMemberId: String
    public var mode: String = "read-only"

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, connectorId: String, path: String, ownerMemberId: String, mode: String = "read-only") {
        self.id = id; self.connectorId = connectorId; self.path = path; self.ownerMemberId = ownerMemberId; self.mode = mode
    }
}

/// A note in a journey's own on-device notes. The shared Lounges are in LoungeRooms.swift.
public struct LoungeMessage: Codable, Hashable, Sendable {
    public var authorId: String
    public var text: String
    public var at: Date

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(authorId: String, text: String, at: Date) {
        self.authorId = authorId; self.text = text; self.at = at
    }
}

/// Private space for tower members. Airlines never see it.
public struct Lounge: Codable, Hashable, Sendable {
    public var memberIds: [String]
    public var conciergeAccess: Bool
    public var messages: [LoungeMessage]

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(memberIds: [String], conciergeAccess: Bool, messages: [LoungeMessage]) {
        self.memberIds = memberIds; self.conciergeAccess = conciergeAccess; self.messages = messages
    }
}

/// The Passenger's long-term memory of significant journeys: one entry per arrival.
public struct AtlasEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var journeyId: String
    public var title: String
    public var destinationTitle: String
    public var startedAt: Date
    public var completedAt: Date
    public var summary: String

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, journeyId: String, title: String, destinationTitle: String, startedAt: Date, completedAt: Date, summary: String) {
        self.id = id; self.journeyId = journeyId; self.title = title; self.destinationTitle = destinationTitle; self.startedAt = startedAt; self.completedAt = completedAt; self.summary = summary
    }
}

/// One client's whole trip, made of legs. Belongs to the client, never to a firm.
public struct Journey: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var description: String
    public var status: JourneyStatus
    public var destination: Destination
    public var hubId: String?
    public var templateId: String?
    public var members: [TowerMember]
    public var airlines: [Airline]
    public var crew: [CrewMember]
    public var boardingPasses: [BoardingPass]
    public var deliverables: [Deliverable]
    public var repositories: [Repository]
    public var lounge: Lounge?
    public var createdAt: Date
    public var updatedAt: Date

    /// Computed from boarding pass states, never stored.
    public var completion: Double {
        let counted = boardingPasses.filter { $0.status != .cancelled }
        guard !counted.isEmpty else { return 0 }
        let done = counted.filter { $0.status == .landed || $0.status == .closed }.count
        return Double(done) / Double(counted.count)
    }

    /// A leg, by id.
    public func boardingPass(_ id: String) -> BoardingPass? { boardingPasses.first { $0.id == id } }
    /// Someone on the client's side, by id.
    public func member(_ id: String) -> TowerMember? { members.first { $0.id == id } }
    /// An airline person, by id.
    public func crewMember(_ id: String) -> CrewMember? { crew.first { $0.id == id } }
    /// An airline on this journey, by id.
    public func airline(_ id: String?) -> Airline? { airlines.first { $0.id == id } }

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, title: String, description: String, status: JourneyStatus, destination: Destination, hubId: String? = nil, templateId: String? = nil, members: [TowerMember], airlines: [Airline], crew: [CrewMember], boardingPasses: [BoardingPass], deliverables: [Deliverable], repositories: [Repository], lounge: Lounge? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id; self.title = title; self.description = description; self.status = status; self.destination = destination; self.hubId = hubId; self.templateId = templateId; self.members = members; self.airlines = airlines; self.crew = crew; self.boardingPasses = boardingPasses; self.deliverables = deliverables; self.repositories = repositories; self.lounge = lounge; self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

// MARK: - Governance objects (device only)

/// Access to a journey for one person: what they may do, on which legs, until when.
public struct Credential: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var issuedBy: String
    public var recipientId: String
    public var recipientKind: RecipientKind
    public var permissions: [Permission]
    /// nil means the whole journey; otherwise these boarding passes only.
    public var scopeBoardingPassIds: [String]?
    /// Before build 41, one reusable code for every reply. Not used any more (see ReplyKey); kept so saved journeys load.
    public var keyCode: String
    public var expiresAt: Date?
    public var status: CredentialStatus

    /// True when this access includes the leg.
    public func covers(_ boardingPassId: String) -> Bool {
        scopeBoardingPassIds?.contains(boardingPassId) ?? true
    }
    /// True when access hasn't been revoked and hasn't expired.
    public func isActive(at now: Date) -> Bool {
        status == .active && (expiresAt.map { now < $0 } ?? true)
    }

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, issuedBy: String, recipientId: String, recipientKind: RecipientKind, permissions: [Permission], scopeBoardingPassIds: [String]? = nil, keyCode: String, expiresAt: Date? = nil, status: CredentialStatus) {
        self.id = id; self.issuedBy = issuedBy; self.recipientId = recipientId; self.recipientKind = recipientKind; self.permissions = permissions; self.scopeBoardingPassIds = scopeBoardingPassIds; self.keyCode = keyCode; self.expiresAt = expiresAt; self.status = status
    }
}

/// Read-only access to one folder of the Captain's storage, tied to a Credential.
public struct StorageGrant: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var credentialId: String
    public var repositoryId: String
    public var folderPath: String
    public var permission: String = "read"
    public var issuedBy: String
    /// The grant expires when this boarding pass lands.
    public var expiresOnLandingOf: String?
    public var link: String?
    public var status: CredentialStatus
    /// Build 41: true when Avalon ended the grant but couldn't close the share in the storage app; false once the
    /// storage app or the Captain confirmed it is closed.
    public var outsideShareOpen: Bool?

    /// The grant has ended here, but the folder may still be shared in the storage app. Only the Captain can close
    /// that share when Avalon never got a link for it.
    public var needsOutsideRemoval: Bool { status != .active && (outsideShareOpen ?? (link == nil)) }

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, credentialId: String, repositoryId: String, folderPath: String, permission: String = "read", issuedBy: String, expiresOnLandingOf: String? = nil, link: String? = nil, status: CredentialStatus) {
        self.id = id; self.credentialId = credentialId; self.repositoryId = repositoryId; self.folderPath = folderPath; self.permission = permission; self.issuedBy = issuedBy; self.expiresOnLandingOf = expiresOnLandingOf; self.link = link; self.status = status
    }
}

/// A link to the Captain's own storage or calendar.
public struct Connector: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var type: ConnectorType
    public var provider: String          // dropbox, box, gdrive, onedrive, icloud, device calendar
    public var auth: String              // "iOS Files", "device calendar", later "provider API"
    public var rootPath: String
    public var capabilities: [String]    // read, write, share, backgroundSync
    public var status: ConnectorStatus
    public init(id: String, type: ConnectorType, provider: String, auth: String, rootPath: String,
                capabilities: [String], status: ConnectorStatus = .linked) {
        self.id = id; self.type = type; self.provider = provider; self.auth = auth
        self.rootPath = rootPath; self.capabilities = capabilities; self.status = status
    }
}

/// What a proposal would change on a leg.
public struct StatusChange: Codable, Hashable, Sendable {
    public var status: FlightStatus?
    public var eta: Date?
    public var reason: String?
    public var cause: WaitingCause?
    public var waitingOn: WaitingOn?
    /// Explicitly clears waitingOn when true.
    public var clearWaitingOn: Bool?
    public init(status: FlightStatus? = nil, eta: Date? = nil, reason: String? = nil, cause: WaitingCause? = nil,
                waitingOn: WaitingOn? = nil, clearWaitingOn: Bool? = nil) {
        self.status = status; self.eta = eta; self.reason = reason; self.cause = cause
        self.waitingOn = waitingOn; self.clearWaitingOn = clearWaitingOn
    }
}

/// A provider telling the Captain a deliverable was sent through its own channel.
/// Avalon carries the notice, never the file.
public struct DeliverableNotice: Codable, Hashable, Sendable {
    public var title: String
    public var sentVia: String
    public init(title: String, sentVia: String) { self.title = title; self.sentVia = sentVia }
}

/// One action from the fixed list, waiting for approval.
public struct ActionRequest: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var type: ActionType
    public var params: [String: String]
    public init(id: String = Ids.make("AR"), type: ActionType, params: [String: String] = [:]) {
        self.id = id; self.type = type; self.params = params
    }
}

/// Every change from crew, engines or the Concierge enters the FlightTower as a Proposal.
public struct Proposal: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var boardingPassId: String?
    public var authorId: String
    public var authorType: AuthorType
    public var reportedAt: Date
    public var message: String
    public var statusChange: StatusChange?
    public var deliverableNotice: DeliverableNotice?
    public var waypointReached: String?
    public var actionRequests: [ActionRequest]
    public var status: ProposalStatus
    public var decidedBy: String?
    public var decidedAt: Date?
    public var decisionNote: String?
    public var findingIds: [String]
    /// Build 41: the access it arrived with, so approving it later can check that access again.
    public var credentialId: String?

    public init(id: String = Ids.make("PR"), boardingPassId: String?, authorId: String, authorType: AuthorType,
                reportedAt: Date, message: String, statusChange: StatusChange? = nil,
                deliverableNotice: DeliverableNotice? = nil, waypointReached: String? = nil,
                actionRequests: [ActionRequest] = []) {
        self.id = id; self.boardingPassId = boardingPassId; self.authorId = authorId; self.authorType = authorType
        self.reportedAt = reportedAt; self.message = message; self.statusChange = statusChange
        self.deliverableNotice = deliverableNotice; self.waypointReached = waypointReached
        self.actionRequests = actionRequests; self.status = .pending; self.findingIds = []
    }

    /// True when the proposal only moves status or ETA (eligible for auto-approve rules).
    public var isStatusOnly: Bool {
        deliverableNotice == nil && actionRequests.isEmpty && statusChange != nil
    }
}

/// Proof that an action ran, and how it ended.
public struct ActionRecord: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var proposalId: String?
    public var actionRequestId: String
    public var type: ActionType
    public var executedAt: Date
    public var result: ActionResult
    public var detail: String

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, proposalId: String? = nil, actionRequestId: String, type: ActionType, executedAt: Date, result: ActionResult, detail: String) {
        self.id = id; self.proposalId = proposalId; self.actionRequestId = actionRequestId; self.type = type; self.executedAt = executedAt; self.result = result; self.detail = detail
    }
}

/// What an Engine noticed. It never changes anything by itself.
public struct Finding: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var engineId: String
    public var engineType: EngineType
    public var boardingPassId: String?
    public var proposalId: String?
    public var severity: FindingSeverity
    public var message: String
    public var recommendation: String?
    public var createdAt: Date

    /// Public so the other AvalonKit modules can build it (was the implicit memberwise init).
    public init(id: String, engineId: String, engineType: EngineType, boardingPassId: String? = nil, proposalId: String? = nil, severity: FindingSeverity, message: String, recommendation: String? = nil, createdAt: Date) {
        self.id = id; self.engineId = engineId; self.engineType = engineType; self.boardingPassId = boardingPassId; self.proposalId = proposalId; self.severity = severity; self.message = message; self.recommendation = recommendation; self.createdAt = createdAt
    }
}

/// What the Captain lets Avalon approve without asking.
public enum AutoApproveRule: String, Codable, CaseIterable, Sendable {
    /// Delay engine proposals that mark an overdue flight delayed.
    case delayRule
    /// ETA changes by crew that stay inside the grace window of the current ETA.
    case etaWithinGraceWindow
}

// MARK: - IDs

/// Makes unique ids and access key codes.
public enum Ids {
    private static var counter = 0
    private static let lock = NSLock()
    /// A new id with a readable prefix.
    public static func make(_ prefix: String) -> String {
        lock.lock(); defer { lock.unlock() }
        counter += 1
        return "\(prefix)-\(String(UUID().uuidString.prefix(4)))\(counter)"
    }
    /// A code a provider's reply must carry.
    public static func keyCode(length: Int = 24) -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<length).map { _ in chars.randomElement()! })
    }
}
