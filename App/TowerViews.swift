// Map
// Does: The Tower tab: dashboard, inbox, documents, Atlas and settings, and the screen that starts a journey.
// Domain: FlightTower, Proposal, Deliverable, Credential, StorageGrant, AtlasEntry
// Interactions: I-06, I-10, I-12, I-22, I-37, I-38, I-39, I-42

import SwiftUI
import UniformTypeIdentifiers
import Model
import YAML
import Engine
import JetStream
import Passport

// MARK: - Inbox: proposals waiting for the Captain

/// What waits for the Captain's decision.
struct InboxView: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    @State private var rejecting: Proposal?
    @State private var rejectNote = ""
    @State private var newAuthority = false

    /// Build 35: a proposal that opens access needs the person, not only a tap.
    private func approve(_ p: Proposal) {
        guard let tower = model.tower else { return }
        let member = model.actingMemberId
        guard tower.needsHuman(p) else {
            model.perform("Approved", on: tower) { t in _ = try t.approve(p.id, by: member) }
            return
        }
        model.confirm(tower.accessRequest(p.actionRequests, boardingPassId: p.boardingPassId, by: member)) { proof in
            model.perform("Approved", on: tower) { t in _ = try t.approve(p.id, by: member, proof: proof) }
        }
    }

    var body: some View {
        List {
            // Build 31: authority requests first; they expire.
            AuthorityInboxSection()
            SharesToRemoveSection()
            LeftToArriveSection()
            Section("Proposals waiting for you") {
                if model.pending.isEmpty { Text("Nothing to review").foregroundStyle(.secondary) }
                ForEach(model.pending) { p in
                    VStack(alignment: .leading, spacing: 6) {
                        ProposalSummary(proposal: p)
                        HStack {
                            Button("Approve") {
                                approve(p)
                            }
                            .buttonStyle(.borderedProminent)
                            Button("Reject", role: .destructive) { rejecting = p }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
            Section("Decided") {
                ForEach(model.decided.prefix(30)) { p in ProposalSummary(proposal: p) }
            }
        }
        .navigationTitle("Inbox")
        .toolbar {
            Button { newAuthority = true } label: { Label("Request authority", systemImage: "key") }
                .disabled(model.journey == nil)
            Button { importing = true } label: { Label("Import .avj", systemImage: "square.and.arrow.down") }
        }
        .sheet(isPresented: $newAuthority) { NewAuthorityRequestView() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.avalonManifest, .yaml, .plainText, .data]) { result in
            if case .success(let url) = result { model.importManifest(from: url) }
        }
        .alert("Reject proposal", isPresented: Binding(get: { rejecting != nil }, set: { if !$0 { rejecting = nil } })) {
            TextField("Reason", text: $rejectNote)
            Button("Reject", role: .destructive) {
                if let p = rejecting {
                    let note = rejectNote.isEmpty ? "Rejected" : rejectNote
                    model.perform("Rejected") { t in _ = try t.reject(p.id, by: model.actingMemberId, note: note) }
                }
                rejecting = nil
                rejectNote = ""
            }
            Button("Cancel", role: .cancel) { rejecting = nil }
        }
    }
}

/// Build 44: every leg has landed, but something promised is still open, so the journey hasn't arrived.
struct LeftToArriveSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let journey = model.journey, journey.status == .active, journey.allLegsLanded, !journey.leftToArrive.isEmpty {
            Section {
                ForEach(Array(journey.leftToArrive.enumerated()), id: \.offset) { _, left in
                    NavigationLink { BoardingPassDetailView(boardingPassId: left.leg.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(left.item)
                            Text("\(left.leg.code) \(left.leg.title)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Before \(journey.title) arrives")
            } footer: {
                Text("Every leg has landed. File, finish or waive these, and the journey is complete.")
            }
        }
    }
}

/// Build 41: folders Avalon stopped counting as shared, but that the storage app may still share. iOS can't close
/// those shares, so they stay listed until the Captain says it's done.
struct SharesToRemoveSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.sharesToRemove.isEmpty {
            Section {
                ForEach(model.sharesToRemove) { g in
                    VStack(alignment: .leading, spacing: 6) {
                        Label("\(g.folderPath) may still be shared", systemImage: "folder.badge.person.crop")
                            .font(.subheadline.bold()).foregroundStyle(.orange)
                        NameLine(name: who(g), text: "With \(who(g))").font(.caption).foregroundStyle(.secondary)
                        Button("I removed it") {
                            model.perform("Marked as removed") { t in try t.confirmShareRemoved(g.id, by: model.actingMemberId) }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } header: {
                Text("Remove in your storage app")
            } footer: {
                Text("Avalon can't stop sharing a folder in Dropbox, Google Drive, OneDrive or iCloud. Open that app, stop sharing the folder, then tap the button.")
            }
        }
    }

    /// Who the folder was shared with.
    private func who(_ g: StorageGrant) -> String {
        let id = model.credentials.first { $0.id == g.credentialId }?.recipientId ?? ""
        return model.journey?.crewMember(id)?.displayName ?? model.journey?.member(id)?.displayName ?? "someone no longer on this journey"
    }
}

/// What one proposal would change.
struct ProposalSummary: View {
    @Environment(AppModel.self) private var model
    let proposal: Proposal

    var body: some View {
        let journey = model.journey
        let code = proposal.boardingPassId.flatMap { journey?.boardingPass($0)?.code } ?? "Journey"
        let author = journey?.crewMember(proposal.authorId)?.displayName
            ?? journey?.member(proposal.authorId)?.displayName ?? proposal.authorId
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(code).font(.system(.subheadline, design: .monospaced).bold())
                NameLine(name: author).font(.subheadline)
                Spacer()
                Text(proposal.status.rawValue).font(.caption.bold())
                    .foregroundStyle(proposal.status == .blocked || proposal.status == .rejected ? Color.red : Color.secondary)
            }
            Text(proposal.message)
            if let sc = proposal.statusChange {
                let parts = [sc.status.map { "status \($0.rawValue)" }, sc.eta.map { "ETA \(shortDate.string(from: $0))" },
                             sc.reason.map { "reason: \($0)" }, sc.cause.map { "cause: \($0.rawValue)" },
                             sc.waitingOn.map { "waiting on \($0.kind.rawValue)" }].compactMap { $0 }
                if !parts.isEmpty { Text(parts.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
            }
            if let notice = proposal.deliverableNotice {
                Label("\(notice.title) sent via \(notice.sentVia)", systemImage: "doc").font(.caption).foregroundStyle(.purple)
            }
            ForEach(proposal.actionRequests) { a in
                Label(a.type.rawValue, systemImage: "gearshape").font(.caption).foregroundStyle(.secondary)
            }
            if let note = proposal.decisionNote { Text(note).font(.caption).foregroundStyle(.red) }
        }
    }
}

// MARK: - Documents: the Captain reviews and files every deliverable

/// Documents providers say they sent, and marking them received, reviewed and filed.
struct DeliverablesView: View {
    @Environment(AppModel.self) private var model
    @State private var filing: Deliverable?

    var body: some View {
        Group {
            if let journey = model.journey {
                List {
                    if journey.deliverables.isEmpty {
                        Text("Providers send documents to you through their own channel (portal, secure email, in person). They appear here when the provider tells the tower they sent one.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(journey.deliverables) { d in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(journey.boardingPass(d.boardingPassId)?.code ?? "").font(.system(.subheadline, design: .monospaced))
                                Text(d.title).font(.headline)
                                Spacer()
                                Text(d.status.rawValue).font(.caption.bold()).foregroundStyle(d.status == .filed ? Color.green : Color.purple)
                            }
                            if let via = d.sentVia { Text("Sent via \(via)").font(.caption).foregroundStyle(.secondary) }
                            if let path = d.filedPath { Text(path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1) }
                            if d.status != .filed {
                                HStack {
                                    if d.status == .sent {
                                        Button("Received") { mark(d, .received) }.buttonStyle(.bordered)
                                    }
                                    if d.status != .reviewed {
                                        Button("Reviewed") { mark(d, .reviewed) }.buttonStyle(.bordered)
                                    }
                                    Button("File it") { filing = d }.buttonStyle(.borderedProminent)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Documents")
                .fileImporter(isPresented: Binding(get: { filing != nil }, set: { if !$0 { filing = nil } }),
                              allowedContentTypes: [.item]) { result in
                    if case .success(let url) = result, let d = filing {
                        model.perform("Filed \(d.title)") { t in
                            try t.markDeliverable(d.id, as: .filed, filedPath: url.path, by: model.actingMemberId)
                        }
                    }
                    filing = nil
                }
            } else {
                NoJourneyView().navigationTitle("Documents")
            }
        }
    }

    private func mark(_ d: Deliverable, _ status: DeliverableStatus) {
        model.perform { t in try t.markDeliverable(d.id, as: status, by: model.actingMemberId) }
    }
}

// The Hub screen moved to HubViews.swift in build 9.

/// Reviews a template and starts the journey.
struct StartJourneyView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(\.dismiss) private var dismiss
    let package: HubPackage
    let template: JourneyTemplate
    @State private var title = ""
    @State private var captainName = ""
    @State private var coCaptainName = ""

    var body: some View {
        Form {
            Section("Route") {
                ForEach(Array(template.steps.enumerated()), id: \.offset) { index, step in
                    let flight = step.flightId.flatMap { id in package.flights.first { $0.id == id } }
                    let airline = flight.flatMap { f in package.airlines.first { $0.id == f.airlineId } }
                    HStack {
                        Text("\(index + 1).")
                        NamePicture(name: step.kind == .customs ? "You" : (airline?.displayName ?? flight?.title ?? "?"))
                        VStack(alignment: .leading) {
                            Text(flight?.title ?? step.title ?? "Customs")
                            Text(step.kind == .customs ? "Customs: your decision" : (airline?.displayName ?? ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("Destination", value: template.destinationTitle)
            }
            let cards = package.airlines.compactMap { a in a.contact.map { (a, $0) } }.filter { !$0.1.isEmpty }
            if !cards.isEmpty {
                Section("Who you'll work with") {
                    ForEach(cards, id: \.0.id) { pair in
                        BusinessCardView(card: pair.1, caption: pair.0.type.capitalized)
                    }
                }
            }
            if !package.engines.isEmpty {
                Section("Package engines") {
                    ForEach(package.engines) { p in LabeledContent(p.name, value: p.type.rawValue) }
                }
            }
            Section("Your journey") {
                TextField("Journey name (optional)", text: $title)
                TextField("Captain (you)", text: $captainName)
                TextField("Co-Captain (optional)", text: $coCaptainName)
            }
            Button("Approve and start journey") { start() }
        }
        .navigationTitle(template.title)
        // The onboarding name is the Captain by default.
        .onAppear { if captainName.isEmpty, jet.isSignedIn { captainName = jet.myName } }
    }

    private func start() {
        model.startJourney(template: template, package: package, title: title, captainName: captainName, coCaptainName: coCaptainName)
        dismiss()
    }
}

// MARK: - Tower settings: connectors, rules, engines, audit trail

/// Access keys, shared folders, storage, Engines, the event log and preferences.
struct TowerSettingsView: View {
    @Environment(AppModel.self) private var model
    /// One importer for both pickers (two .fileImporter modifiers on one view can conflict).
    @State private var importing = false
    @State private var importingEngine = false

    var body: some View {
        @Bindable var model = model
        List {
            Section("Version") {
                Text(SplashView.versionLine).font(.footnote.monospaced())
            }
            AppearanceSettingsSection()
            AdvisorySettingsSection()
            if let journey = model.journey {
                Section("Acting as") {
                    Picker("Member", selection: $model.actingMemberId) {
                        ForEach(journey.members.filter { $0.role.canCommit }) { m in Text("\(m.displayName) (\(m.role.rawValue))").tag(m.id) }
                    }
                }
                Section("Connectors") {
                    ForEach(model.connectors) { c in LabeledContent(c.type.rawValue, value: c.rootPath.isEmpty ? c.provider : c.rootPath) }
                    Button("Link a storage folder (Files)") { importingEngine = false; importing = true }
                    Button("Link my calendar") { Task { await model.linkCalendar() } }
                }
                Section("Storage grants (read-only)") {
                    if model.grants.isEmpty { Text("None").foregroundStyle(.secondary) }
                    ForEach(model.grants) { g in
                        LabeledContent(g.folderPath, value: g.needsOutsideRemoval ? "\(g.status.rawValue), still shared outside Avalon" : g.status.rawValue)
                    }
                }
                SharesToRemoveSection()
                Section("Credentials") {
                    ForEach(model.credentials) { c in
                        let name = journey.crewMember(c.recipientId)?.displayName ?? c.recipientId
                        HStack {
                            NamePicture(name: name, size: 34)
                            VStack(alignment: .leading) {
                                Text(name)
                                Text(c.status.rawValue).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if c.status == .active {
                                Menu("Actions") {
                                    if let bpId = c.scopeBoardingPassIds?.first, let repo = journey.repositories.first {
                                        Button("Share folder read-only") {
                                            guard let tower = model.tower else { return }
                                            let member = model.actingMemberId
                                            let share = ActionRequest(type: .shareFolderLink,
                                                                      params: ["credentialId": c.id, "repositoryId": repo.id,
                                                                               "folder": repo.path, "boardingPassId": bpId])
                                            model.confirm(tower.accessRequest([share], boardingPassId: bpId, by: member)) { proof in
                                                model.perform(on: tower) { t in
                                                    _ = try t.requestAction(share, boardingPassId: bpId, by: member,
                                                                            message: "Share \(repo.path) with \(name)", proof: proof)
                                                }
                                            }
                                        }
                                    }
                                    Button("Revoke", role: .destructive) {
                                        model.perform { t in
                                            try t.revokeCredential(c.id, by: model.actingMemberId)
                                            model.infoMessage = t.sharesToRemove.contains { $0.credentialId == c.id }
                                                ? "Access ended in Avalon. Now stop sharing the folder in your storage app; it's listed in the Inbox."
                                                : "Access ended"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Section("Engines") {
                    if let tower = model.tower {
                        ForEach(tower.runner.loadedEngineIds, id: \.self) { id in
                            if let d = tower.runner.descriptor(id) {
                                LabeledContent(d.name, value: "\(d.type.rawValue) · \(d.tier.rawValue)")
                            }
                        }
                        Text("Run order: security, analytics, content-behavior").font(.caption).foregroundStyle(.secondary)
                        // Build 34: engines this journey carries that Avalon refused to load or stopped.
                        ForEach(tower.runner.rejectedEngines.sorted { $0.key < $1.key }, id: \.key) { item in
                            Label(item.value, systemImage: "lock.fill").font(.caption).foregroundStyle(.orange)
                        }
                        ForEach(tower.runner.stoppedEngines.sorted(), id: \.self) { id in
                            Label("\(tower.runner.descriptor(id)?.name ?? id) was stopped for running too long. Restart Avalon to try it again.",
                                  systemImage: "timer").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Button("Import engine file (YAML)") { importingEngine = true; importing = true }
                    Text("Engines with rules only (Forms, stamps, badges) can be imported; a newer version replaces the old one. Engines that contain code are refused unless the code ships with Avalon.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Ground Crew") {
                    ForEach(model.actionRecords.prefix(20)) { r in
                        VStack(alignment: .leading) {
                            Text("\(r.type.rawValue): \(r.result.rawValue)").font(.subheadline)
                            Text(r.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Event log") {
                    if let tower = model.tower {
                        let broken = tower.state.log.verify()
                        Label(broken == nil ? "Chain intact (\(model.events.count) events)" : "Chain broken at \(broken!)",
                              systemImage: broken == nil ? "lock.shield" : "exclamationmark.octagon")
                            .foregroundStyle(broken == nil ? Color.green : Color.red)
                    }
                    ForEach(model.events.prefix(50)) { e in
                        VStack(alignment: .leading) {
                            Text(e.type.rawValue).font(.system(.caption, design: .monospaced))
                            Text(e.payload.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: " · "))
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                Section {
                    Button("Delete this journey", role: .destructive) { model.deleteSelectedJourney() }
                }
            } else {
                NoJourneyView()
            }
        }
        .navigationTitle("Tower Settings")
        .fileImporter(isPresented: $importing, allowedContentTypes: importingEngine ? Self.engineTypes : [.folder]) { result in
            guard case .success(let url) = result else { return }
            if importingEngine { model.importEngine(from: url) } else { model.linkStorage(folder: url) }
        }
    }
}


extension TowerSettingsView {
    static let engineTypes: [UTType] = [.yaml, UTType(filenameExtension: "yml") ?? .yaml, .plainText]
}

// MARK: - Flight Tower: Dashboard, Inbox, Documents, Atlas, Settings

/// The Tower's sections.
enum TowerSection: String, CaseIterable, Identifiable {
    case dashboard = "Dashboard", inbox = "Inbox", documents = "Docs", atlas = "Atlas", settings = "Settings"
    var id: String { rawValue }
}

/// The Tower tab.
struct FlightTowerView: View {
    @Environment(AppModel.self) private var model
    @State private var section: TowerSection = .dashboard

    var body: some View {
        Group {
            switch section {
            case .dashboard: FlightBoardView()
            case .inbox: InboxView()
            case .documents: DeliverablesView()
            case .atlas: AtlasView()
            case .settings: TowerSettingsView()
            }
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 6) {
                // The Tower follows the selected journey; switch here or by swiping in the Journey tab.
                if model.journeys.count > 1, let current = model.journey {
                    Menu {
                        ForEach(model.journeys) { j in
                            Button { model.selectJourney(j.id) } label: {
                                if j.id == current.id { Label(j.title, systemImage: "checkmark") } else { Text(j.title) }
                            }
                        }
                    } label: {
                        // Large and obviously a switch: tap to change which journey the Tower shows.
                        HStack(spacing: 12) {
                            Image(systemName: "airplane.circle.fill")
                                .font(.title)
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Journey \((model.journeys.firstIndex { $0.id == current.id } ?? 0) + 1) of \(model.journeys.count) · tap to switch")
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(current.title)
                                    .font(.title3.bold())
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.headline.bold())
                                .foregroundStyle(.secondary)
                                .padding(8)
                                .background(.fill.tertiary, in: Circle())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.separator, lineWidth: 1))
                        .contentShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(.horizontal)
                    .accessibilityLabel("Journey: \(current.title). Double-tap to switch journeys.")
                }
                Picker("Section", selection: $section) {
                    ForEach(TowerSection.allCases) { s in
                        Text(s == .inbox && !model.pending.isEmpty ? "Inbox \(model.pending.count)" : s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            }
            .padding(.bottom, 6)
            .background(.bar)
        }
        .navigationDestination(for: String.self) { id in BoardingPassDetailView(boardingPassId: id) }
    }
}

// MARK: - Atlas: the Passenger's long-term memory of completed journeys

/// Journeys that arrived.
struct AtlasView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let journey = model.journey, journey.status != .arrived {
                Section("In progress") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(journey.title).font(.headline)
                        Text("Heading to \(journey.destination.title)").font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: journey.completion)
                    }
                }
            }
            Section("Completed journeys") {
                if model.atlas.isEmpty {
                    Text("Arrivals are recorded here: where you went, when, and what was decided.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(model.atlas) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(entry.destinationTitle, systemImage: "flag.checkered").font(.headline)
                        Text(entry.title).font(.subheadline)
                        Text("\(shortDate.string(from: entry.startedAt)) to \(shortDate.string(from: entry.completedAt)) · \(entry.summary)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Atlas")
    }
}

// MARK: - Build 30: appearance and advisory thresholds (this device)

/// Follow the system's light or dark appearance (default), or keep Avalon dark or light.
/// Instruments stay dark either way.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "Follow system", dark = "Dark", light = "Light"
    var id: String { rawValue }
    static let key = "avalon.appearance"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

/// Light, dark or follow the system.
struct AppearanceSettingsSection: View {
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue
    var body: some View {
        Section {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppAppearance.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
        } header: {
            Text("Appearance")
        } footer: {
            Text("The Departures board, Route map, Altitude chart and dials, Orbit, leg cards and the Flight Builder stay dark, like a cockpit display.")
        }
    }
}

/// How early advisories appear.
struct AdvisorySettingsSection: View {
    @AppStorage(AdvisoryThresholds.dueSoonKey) private var dueSoon = AdvisoryThresholds().dueSoonDays
    @AppStorage(AdvisoryThresholds.outsideHoldingKey) private var holding = AdvisoryThresholds().outsideHoldingDays
    @AppStorage(AdvisoryThresholds.lowFuelKey) private var fuel = AdvisoryThresholds().lowFuelPercent
    var body: some View {
        Section {
            Stepper("Complex leg due within \(dueSoon) days", value: $dueSoon, in: AdvisoryThresholds.dueSoonRange)
            Stepper("Outside party holding over \(holding) days", value: $holding, in: AdvisoryThresholds.outsideHoldingRange)
            Stepper("Low fuel under \(fuel)% of the schedule", value: $fuel, in: AdvisoryThresholds.lowFuelRange, step: 5)
            Button("Restore defaults") {
                let d = AdvisoryThresholds()
                dueSoon = d.dueSoonDays; holding = d.outsideHoldingDays; fuel = d.lowFuelPercent
            }
        } header: {
            Text("Flight advisories")
        } footer: {
            Text("When the rule-based advisories on Altitude and the leg cards speak up. They come from these fixed rules, never from AI. Saved on this device.")
        }
    }
}
