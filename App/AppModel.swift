// Map
// Does: The app's main state: the person's journeys, their Passport and Atlas, and every change routed through a FlightTower.
// Domain: Journey, FlightTower, Proposal, Manifest, AtlasEntry
// Interactions: I-06, I-08, I-09, I-10, I-19

import Foundation
import Observation
import UniformTypeIdentifiers
import Model
import YAML
import Engine
import JetStream
import Passport

extension UTType {
    static let avalonManifest = UTType(filenameExtension: "avj") ?? .data
}

/// Holds this person's journeys (one FlightTower each), the hub library, the Passport, the Atlas, and any
/// snapshots received while acting as a provider. Every change goes through a tower, then it is saved.
/// One Passport and one Atlas cover all journeys.
@Observable
final class AppModel {
    /// One tower per journey, in the order they were started.
    private(set) var towers: [FlightTower] = [] {
        didSet { for t in towers where t.human !== human { t.human = human } }
    }
    /// Build 35: one gate for every journey and the hubs. Locked until this device has a confirmation key.
    let human = HumanGate(HumanKey.publicKey().map(HumanGate.Policy.key) ?? .locked)
    /// The journey shown in the Journey and Tower tabs.
    private(set) var selectedJourneyId: String?
    /// The selected journey's tower.
    var tower: FlightTower? { towers.first { $0.journey.id == selectedJourneyId } ?? towers.first }
    let hubs = HubLibrary()
    /// Build 26: watches the places of arrival Forms (geofences) during their time windows.
    let arrivals = ArrivalMonitor()
    /// Build 33: the Captain's own budgets (Tank), kept on this device only, outside the journeys.
    let tank = TankStore()
    /// The person's long-term memory of arrivals, across all journeys.
    private(set) var atlasEntries: [AtlasEntry] = []
    private(set) var version = 0
    var actingMemberId: String = ""
    var errorMessage: String?
    var infoMessage: String?
    private(set) var providerSnapshots: [Manifest] = []
    /// The person's Passport (see PassportModel.swift). Kept on this device only.
    var passport = Passport()
    /// Flights built in the Flight Builder, kept on this device (build 16).
    let drafts = DraftStore()
    /// Build 48: the public flight lists this person prepares, and the ones they follow.
    let flightLists = FlightListStore()
    /// Build 49: tickets bought on this device.
    let tickets = TicketStore()
    /// A flight someone sent for this Captain to approve (build 19).
    var flightToReview: FlightDraft?
    /// The Passport Form shown as a pop-up, if any.
    var presentedFormId: String?

    let storage = FilesStorageService()
    let calendar = EventKitCalendarService()
    let notifier = LocalNotificationService()
    private var services: GroundServices { GroundServices(storage: storage, calendar: calendar, notifier: notifier) }

    /// Build 8 and earlier kept one journey here; it moves into the journeys folder on first launch.
    private var legacyTowerURL: URL { URL.documentsDirectory.appending(path: "avalon-tower.json") }
    private var towersFolder: URL { URL.documentsDirectory.appending(path: "avalon-journeys", directoryHint: .isDirectory) }
    /// Where one journey is saved on this device.
    private func towerURL(_ journeyId: String) -> URL { towersFolder.appending(path: "\(journeyId).json") }
    private var atlasURL: URL { URL.documentsDirectory.appending(path: "avalon-atlas.json") }
    private var snapshotsURL: URL { URL.documentsDirectory.appending(path: "avalon-provider-snapshots.json") }
    var passportURL: URL { URL.documentsDirectory.appending(path: "avalon-passport.json") }

    init() {
        load()
    }

    // MARK: Reads (touch `version` so views refresh after each change)

    var journey: Journey? { _ = version; return tower?.journey }
    var journeys: [Journey] { _ = version; return towers.map(\.journey) }
    /// The flight board of one journey.
    func board(for journeyId: String) -> [FlightBoardRow] {
        _ = version
        return towers.first { $0.journey.id == journeyId }?.flightBoard() ?? []
    }
    /// Proposals waiting in every journey (the Tower tab badge).
    var pendingCount: Int { _ = version; return towers.reduce(0) { $0 + $1.pendingProposals.count } }
    var board: [FlightBoardRow] { _ = version; return tower?.flightBoard() ?? [] }
    var pending: [Proposal] { _ = version; return tower?.pendingProposals ?? [] }
    var decided: [Proposal] {
        _ = version
        return (tower?.state.proposals ?? []).filter { $0.status != .pending }.sorted { ($0.decidedAt ?? .distantPast) > ($1.decidedAt ?? .distantPast) }
    }
    var events: [Event] { _ = version; return tower.map { Array($0.events.reversed()) } ?? [] }
    var credentials: [Credential] { _ = version; return tower?.state.credentials ?? [] }
    var grants: [StorageGrant] { _ = version; return tower?.state.storageGrants ?? [] }
    var sharesToRemove: [StorageGrant] { _ = version; return tower?.sharesToRemove ?? [] }
    var connectors: [Connector] { _ = version; return tower?.state.connectors ?? [] }
    var actionRecords: [ActionRecord] { _ = version; return tower.map { Array($0.state.actionRecords.reversed()) } ?? [] }
    var snapshots: [Manifest] { _ = version; return providerSnapshots }
    var acting: TowerMember? { journey?.member(actingMemberId) }
    var atlas: [AtlasEntry] { _ = version; return atlasEntries.sorted { $0.completedAt > $1.completedAt } }
    var loungeMessages: [LoungeMessage] { _ = version; return tower?.loungeMessages ?? [] }

    /// Adds a note to the journey's own on-device notes. Not the shared Lounges (see LoungeViews).
    func postToLounge(_ text: String) {
        perform { t in try t.postToLounge(text, by: actingMemberId) }
    }

    /// The latest 20 Engine findings on one leg, newest first.
    func findings(for bpId: String) -> [Finding] {
        _ = version
        return Array((tower?.findings(for: bpId) ?? []).suffix(20).reversed())
    }

    // MARK: Changes

    /// Runs a change on the selected journey's tower (or the given one), then saves it.
    func perform(_ success: String? = nil, on target: FlightTower? = nil, _ body: (FlightTower) throws -> Void) {
        guard let tower = target ?? tower else { errorMessage = "Start a journey first"; return }
        do {
            try body(tower)
            save(tower)
            if let success { infoMessage = success }
        } catch {
            errorMessage = error.localizedDescription
        }
        harvestAtlas()
        syncPassport()
        refreshArrivals()
        presentArrivedForm()
        publishWidgets()
        version += 1
    }

    /// Switches the Journey and Tower tabs to another journey and remembers the choice.
    func selectJourney(_ journeyId: String) {
        guard selectedJourneyId != journeyId, let t = towers.first(where: { $0.journey.id == journeyId }) else { return }
        selectedJourneyId = journeyId
        actingMemberId = t.captain?.id ?? ""
        UserDefaults.standard.set(journeyId, forKey: "avalon.selectedJourney")
        version += 1
    }

    /// Starts a journey from a hub's template, with this person as Captain, and opens it.
    /// Interaction I-06: Start a journey.
    func startJourney(template: JourneyTemplate, package: HubPackage, title: String, captainName: String, coCaptainName: String) {
        let captain = TowerMember(id: "M-CAP", displayName: captainName.isEmpty ? "Captain" : captainName, role: .captain)
        var others: [TowerMember] = []
        if !coCaptainName.isEmpty { others.append(TowerMember(id: "M-CO", displayName: coCaptainName, role: .coCaptain)) }
        let created = FlightTower.create(from: template, in: package, title: title.isEmpty ? nil : title,
                                         captain: captain, others: others, start: Date(), services: services)
        towers.append(created)
        save(created)
        selectJourney(created.journey.id)
        notifier.requestAuthorization()   // asked when a journey starts, not at launch
        syncPassport()
        version += 1
    }

    /// Deletes the selected journey. Its Passport stamps and Atlas entries stay.
    func deleteSelectedJourney() {
        guard let t = tower else { return }
        try? FileManager.default.removeItem(at: towerURL(t.journey.id))
        towers.removeAll { $0 === t }
        selectedJourneyId = nil
        if let next = towers.last { selectJourney(next.journey.id) }
        version += 1
    }

    /// Adds the demo journeys (fictional firms and people) so every view has something to show.
    func loadDemoJourneys() {
        let name = towers.first?.captain?.displayName ?? "Captain"
        let created = DemoJourneys.make(captainName: name, packages: hubs.files.flatMap(\.packages) + SampleCatalog.packages,
                                        services: services)
        for t in created {
            towers.append(t)
            save(t)
        }
        if let first = created.first { selectJourney(first.journey.id) }
        syncPassport()
        infoMessage = "Added \(created.count) demo journeys"
        version += 1
    }

    /// Demo reset: deletes every journey, the Passport (with its linked files) and the Atlas. Hubs stay.
    func resetDemo() {
        try? FileManager.default.removeItem(at: towersFolder)
        try? FileManager.default.removeItem(at: passportURL)
        try? FileManager.default.removeItem(at: passportMediaFolder)
        try? FileManager.default.removeItem(at: atlasURL)
        towers = []
        selectedJourneyId = nil
        passport = Passport()
        presentedFormId = nil
        atlasEntries = []
        infoMessage = "Demo reset: journeys and Passport cleared, hubs kept"
        version += 1
    }

    /// Submits a proposal as the acting tower member (Captains commit at once).
    func propose(boardingPassId: String, message: String, change: StatusChange?) {
        perform { t in
            let p = t.submit(Proposal(boardingPassId: boardingPassId, authorId: actingMemberId, authorType: .member,
                                      reportedAt: Date(), message: message, statusChange: change))
            if p.status == .blocked { throw TowerError.invalid(p.decisionNote ?? "Blocked") }
        }
    }

    /// EngineRunner trigger onAppOpen: delay rules, flight checks and package engines run when the app opens.
    func appOpened() {
        guard !towers.isEmpty else { return }
        for t in towers {
            t.tick(trigger: .onAppOpen)
            save(t)
        }
        harvestAtlas()
        syncPassport()
        refreshArrivals()
        presentArrivedForm()
        publishWidgets()
        version += 1
    }

    /// Runs every Engine on the selected journey now and says how many findings need attention.
    func runChecks() {
        perform { t in
            let findings = t.tick()
            let notable = findings.filter { $0.severity != .info }.count
            infoMessage = "Checks ran: \(findings.count) findings, \(notable) need attention"
        }
    }

    // MARK: Connectors

    /// Links a folder the Captain picked in Files, read only.
    func linkStorage(folder: URL) {
        perform("Storage folder linked") { t in
            let id = "C-\(UUID().uuidString.prefix(6))"
            try storage.storeBookmark(for: folder, connectorId: id)
            try t.linkConnector(Connector(id: id, type: .storage, provider: "Files", auth: "iOS Files",
                                          rootPath: folder.path, capabilities: ["read"]), by: actingMemberId)
            try t.addRepository(connectorId: id, path: folder.path, by: actingMemberId)
        }
    }

    /// Links the device calendar, so ETAs can be posted to it.
    func linkCalendar() async {
        let granted = await calendar.requestAccess()
        guard granted else { errorMessage = "Calendar access was not granted"; return }
        perform("Calendar linked") { t in
            try t.linkConnector(Connector(id: "C-CAL", type: .calendar, provider: "device calendar",
                                          auth: "device calendar", rootPath: "", capabilities: ["write"]), by: actingMemberId)
        }
    }

    // MARK: .avj files

    /// Writes a snapshot for one credential holder and returns the file to share.
    /// Interaction I-08: Send a journey snapshot.
    func exportSnapshot(credentialId: String) -> URL? {
        guard let tower else { return nil }
        do {
            let manifest = try tower.snapshotManifest(for: credentialId)
            save(tower)   // it now remembers which key this file carries
            let name = (manifest.recipient.name ?? "provider").replacingOccurrences(of: " ", with: "-")
            let url = FileManager.default.temporaryDirectory.appending(path: "Avalon-\(name).avj")
            try manifest.yaml().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// A proposal file goes to the tower; a snapshot file is kept for provider mode.
    func importManifest(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Build 30: a Captain's reply to a flight built on this device.
        if let text = try? String(contentsOf: url, encoding: .utf8), let reply = try? FlightReply.fromYAML(text) {
            infoMessage = drafts.apply(reply)
            return
        }
        // Build 19: a flight a Pilot or Brigadier built and sent for approval.
        if url.lastPathComponent.lowercased().hasSuffix(".avflight.yaml") || url.pathExtension.lowercased() == "yaml",
           let text = try? String(contentsOf: url, encoding: .utf8), let draft = try? FlightDraft.fromYAML(text) {
            flightToReview = draft
            return
        }
        do {
            let manifest = try Manifest.fromYAML(String(contentsOf: url, encoding: .utf8))
            switch manifest.kind {
            case .proposal:
                guard let target = towers.first(where: { $0.journey.id == manifest.journeyId }) else {
                    errorMessage = "That reply is for a journey that is not on this device"
                    return
                }
                perform(on: target) { t in
                    let p = try t.receive(manifest)
                    infoMessage = "Proposal received for \(t.journey.title): \(p.status.rawValue)"
                }
            case .snapshot:
                providerSnapshots.removeAll { $0.journeyId == manifest.journeyId && $0.credentialId == manifest.credentialId }
                providerSnapshots.append(manifest)
                saveSnapshots()
                infoMessage = "Snapshot added to Provider mode"
                version += 1
            }
        } catch {
            errorMessage = "Could not read that file: \(error.localizedDescription)"
        }
    }

    /// Provider mode: builds the reply file to send back to the Captain.
    /// Interaction I-09: Propose an update.
    func exportReply(to snapshot: Manifest, proposal: Proposal) -> URL? {
        do {
            let reply = snapshot.reply(with: proposal, sentAt: Date())
            let url = FileManager.default.temporaryDirectory.appending(path: "Avalon-reply-\(proposal.id).avj")
            try reply.yaml().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Provider mode: forgets a journey snapshot a Captain sent.
    func removeSnapshot(_ manifest: Manifest) {
        providerSnapshots.removeAll { $0 == manifest }
        saveSnapshots()
        version += 1
    }

    // MARK: Persistence

    /// Build 31: saves one journey's tower from other files (authority raised during a Passport sync).
    func saveTower(_ t: FlightTower) { save(t) }

    /// Writes one journey to its own file.
    private func save(_ t: FlightTower) {
        do {
            try FileManager.default.createDirectory(at: towersFolder, withIntermediateDirectories: true)
            try t.save().write(to: towerURL(t.journey.id), options: .atomic)
        } catch {
            errorMessage = "Save failed: \(error.localizedDescription)"
        }
    }

    /// Copies each journey's arrival into the person's Atlas (kept even if the journey is deleted).
    private func harvestAtlas() {
        var added = false
        for t in towers {
            for entry in t.atlasEntries where !atlasEntries.contains(where: { $0.id == entry.id }) {
                atlasEntries.append(entry)
                added = true
            }
        }
        if added { try? SavedFile.writeJSON(atlasEntries, to: atlasURL) }
    }

    /// Writes the provider-mode snapshots to disk.
    private func saveSnapshots() {
        try? SavedFile.writeJSON(providerSnapshots, to: snapshotsURL)
    }

    /// Reads everything saved on this device at launch, upgrading files from older builds.
    private func load() {
        let fm = FileManager.default
        // Move a build 8 journey into the journeys folder.
        if let data = try? Data(contentsOf: legacyTowerURL), let t = try? FlightTower.load(data, services: services) {
            save(t)
            // The old file goes only once the new one opens.
            if let data = try? Data(contentsOf: towerURL(t.journey.id)), (try? FlightTower.load(data, services: services)) != nil {
                try? fm.removeItem(at: legacyTowerURL)
            }
        }
        let urls = (try? fm.contentsOfDirectory(at: towersFolder, includingPropertiesForKeys: nil)) ?? []
        towers = urls.filter { $0.pathExtension == "json" }
            .compactMap { url in (try? Data(contentsOf: url)).flatMap { try? FlightTower.load($0, services: services) } }
            .sorted { $0.journey.createdAt < $1.journey.createdAt }
        let unread = urls.filter { $0.pathExtension == "json" }.count - towers.count
        if unread > 0 { errorMessage = "\(unread) saved journey\(unread == 1 ? "" : "s") couldn't be opened. Nothing was deleted; the files are still on this device." }
        // Build 24: journeys started earlier get the deliverables their waypoints were meant to deliver.
        let packages = hubs.files.flatMap(\.packages) + SampleCatalog.packages
        for tower in towers { tower.backfillExpectedDeliverables(from: packages) }
        let remembered = UserDefaults.standard.string(forKey: "avalon.selectedJourney")
        if let t = towers.first(where: { $0.journey.id == remembered }) ?? towers.last {
            selectedJourneyId = t.journey.id
            actingMemberId = t.captain?.id ?? ""
        }
        if let saved = SavedFile.loadJSON([AtlasEntry].self, from: atlasURL) {
            atlasEntries = saved
        }
        harvestAtlas()
        loadPassport()
        if let list = SavedFile.load(snapshotsURL, Manifest.savedList(from:)) {
            providerSnapshots = list
        }
    }
}
