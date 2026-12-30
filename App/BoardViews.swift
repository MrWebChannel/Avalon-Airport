// Map
// Does: The flight board, one leg's details, adding crew, changing a status, and the list of stops.
// Domain: BoardingPass, CrewMember, StatusChange, Destination, SettledItem
// Interactions: I-07, I-08, I-10, I-19, I-42

import SwiftUI
import Model
import YAML
import Engine
import JetStream
import Passport
import Visuals

// MARK: - Flight board

/// Every leg of the selected journey, with what is holding each one.
struct FlightBoardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let journey = model.journey {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(journey.destination.title).font(.headline)
                            ProgressView(value: journey.completion)
                            Text("\(Int(journey.completion * 100))% complete · \(journey.status.rawValue)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Section("Flights") {
                        ForEach(model.board) { row in
                            NavigationLink(value: row.id) { FlightRowView(row: row) }
                        }
                    }
                }
                .navigationTitle(journey.title)
                .toolbar {
                    Button { model.runChecks() } label: { Label("Run checks", systemImage: "checkmark.shield") }
                }
                .refreshable { model.runChecks() }
            } else {
                NoJourneyView().navigationTitle("Dashboard")
            }
        }
    }
}

/// One line of the flight board.
struct FlightRowView: View {
    let row: FlightBoardRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(row.code).font(.system(.headline, design: .monospaced))
                Text(row.title).font(.headline).lineLimit(1)
                Spacer()
                Text(row.status.rawValue.uppercased())
                    .font(.caption.bold())
                    .foregroundStyle(row.status.color)
            }
            HStack {
                Image(systemName: row.kind == .customs ? "person.badge.shield.checkmark" : "airplane")
                NameLine(name: row.operatedBy, size: 18)
                Spacer()
                if let eta = row.eta { Text("ETA \(shortDate.string(from: eta))") }
            }
            .font(.caption).foregroundStyle(.secondary)
            if let holding = row.holdingParty { Label(holding, systemImage: "hourglass").font(.caption).foregroundStyle(.orange) }
            if let delayedBy = row.delayedBy { Label("Delayed by \(delayedBy)", systemImage: "arrow.down.right").font(.caption).foregroundStyle(.red) }
            if row.noContact { Label("No contact from aircraft", systemImage: "antenna.radiowaves.left.and.right.slash").font(.caption).foregroundStyle(.red) }
            if row.deliverablesAwaitingReview > 0 {
                Label("\(row.deliverablesAwaitingReview) document(s) to review and file", systemImage: "doc.badge.clock")
                    .font(.caption).foregroundStyle(.purple)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Boarding pass detail

/// One leg: status, crew, business card, deliverables and findings.
struct BoardingPassDetailView: View {
    @Environment(AppModel.self) private var model
    let boardingPassId: String
    @State private var shareItem: ShareItem?
    @State private var showAddCrew = false
    @State private var showStatus = false
    @State private var showVerify = false

    var body: some View {
        if let journey = model.journey, let bp = journey.boardingPass(boardingPassId) {
            List {
                Section("Flight") {
                    LabeledContent("Status", value: bp.status.rawValue)
                    LabeledContent("Operated by") {
                        NameLine(name: bp.kind == .customs ? "You (customs)" : (journey.airline(bp.airlineId)?.displayName ?? "-"))
                    }
                    if let eta = bp.eta { LabeledContent("ETA", value: shortDate.string(from: eta)) }
                    if let original = bp.originalEta { LabeledContent("Original ETA", value: shortDate.string(from: original)) }
                    if !bp.dependsOn.isEmpty {
                        LabeledContent("Depends on", value: bp.dependsOn.compactMap { journey.boardingPass($0)?.code }.joined(separator: ", "))
                    }
                    if !bp.engineIds.isEmpty { LabeledContent("Flight engines", value: bp.engineIds.joined(separator: ", ")) }
                    Button("Update status or ETA") { showStatus = true }
                }

                if bp.kind == .flight, let airline = journey.airline(bp.airlineId), let card = airline.contact, !card.isEmpty {
                    Section("Business card") {
                        BusinessCardView(card: card, caption: airline.displayName)
                    }
                }

                if bp.kind == .flight {
                    Section("Flight crew") {
                        ForEach(bp.crewIds, id: \.self) { id in
                            if let crew = journey.crewMember(id) {
                                HStack {
                                    NamePicture(name: crew.displayName, size: 34, kind: crew.kind == .agent ? .agent : .person)
                                    VStack(alignment: .leading) {
                                        Text(crew.displayName)
                                        Text("\(crew.role.rawValue) · \(crew.kind.rawValue)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if let cred = model.credentials.first(where: { $0.recipientId == id && $0.covers(bp.id) && $0.status == .active }) {
                                        Button("Send .avj") { shareItem = model.exportSnapshot(credentialId: cred.id).map(ShareItem.init) }
                                            .buttonStyle(.bordered)
                                    }
                                }
                            }
                        }
                        Button("Add Pilot, Co-Pilot or Crew") { showAddCrew = true }
                    }
                }

                let docs = journey.deliverables.filter { $0.boardingPassId == bp.id }
                PromisedSection(leg: bp)
                if !docs.isEmpty {
                    Section("Deliverables") {
                        ForEach(docs) { d in LabeledContent(d.title, value: d.status.rawValue) }
                    }
                }

                Section {
                    Button { showVerify = true } label: { Label("Verify an action", systemImage: "checkmark.seal") }
                } header: {
                    Text("Passport")
                } footer: {
                    Text("Say you completed something on this flight, such as attending a call. You get a timed stamp.")
                }

                Section("Findings") {
                    let findings = model.findings(for: bp.id)
                    if findings.isEmpty { Text("None yet. Run checks from the board.").foregroundStyle(.secondary) }
                    ForEach(findings) { f in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(f.message, systemImage: f.severity.symbol).foregroundStyle(f.severity.color)
                            if let rec = f.recommendation { Text(rec).font(.caption).foregroundStyle(.secondary) }
                            Text("\(f.engineId) · \(f.engineType.rawValue)").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .navigationTitle("\(bp.code) \(bp.title)")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAddCrew) { AddCrewView(boardingPass: bp) }
            .sheet(isPresented: $showStatus) { StatusChangeView(boardingPass: bp) }
            .sheet(isPresented: $showVerify) { VerifyActionView(journeyId: journey.id, boardingPassId: bp.id) }
            .sheet(item: $shareItem) { item in ShareSheetView(url: item.url) }
        } else {
            NoJourneyView()
        }
    }
}

/// Build 44: what a leg promised that isn't there yet. The Captain marks it done, or waives it with a reason.
struct PromisedSection: View {
    @Environment(AppModel.self) private var model
    let leg: BoardingPass
    @State private var waiving: String?
    @State private var reason = ""

    var body: some View {
        let left = model.journey?.outstanding(on: leg) ?? []
        let settled = leg.settled ?? []
        if !left.isEmpty || !settled.isEmpty {
            Section {
                ForEach(left, id: \.self) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item)
                        HStack {
                            Button("Done") { settle(item, .done, nil) }.buttonStyle(.borderedProminent)
                            Button("Not needed") { reason = ""; waiving = item }.buttonStyle(.bordered)
                        }
                        .font(.caption.bold())
                    }
                }
                ForEach(settled, id: \.self) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        Label(s.title, systemImage: s.outcome == .done ? "checkmark.circle.fill" : "minus.circle")
                        NameLine(name: s.by, text: "\(s.outcome == .done ? "Done" : "Waived") by \(s.by)\(s.reason.map { ": \($0)" } ?? "")", size: 18)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Promised")
            } footer: {
                if !left.isEmpty { Text("A document counts by itself once you file it under the same name. The journey arrives when nothing is left here.") }
            }
            .alert("Why isn't it needed?", isPresented: Binding(get: { waiving != nil }, set: { if !$0 { waiving = nil } })) {
                TextField("Reason", text: $reason)
                Button("Waive") { if let waiving { settle(waiving, .waived, reason) } }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func settle(_ item: String, _ outcome: SettledItem.Outcome, _ why: String?) {
        model.perform { t in try t.settle(item, on: leg.id, as: outcome, reason: why, by: model.actingMemberId) }
    }
}

/// A file ready for the share sheet.
struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Shares a file by Messages, email or AirDrop.
struct ShareSheetView: View {
    let url: URL
    var note = "Send this file by Messages, email or AirDrop. It only contains what this credential may see."
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.badge.arrow.up").font(.largeTitle)
            Text(url.lastPathComponent).font(.headline)
            Text(note)
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .presentationDetents([.medium])
    }
}

/// Adds a Pilot, Co-Pilot or Crew member, or an AI agent, to one leg. Asks the person to confirm it's them.
struct AddCrewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let boardingPass: BoardingPass
    @State private var name = ""
    @State private var role: CrewRole = .pilot
    @State private var kind: CrewKind = .human

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Role", selection: $role) { ForEach(CrewRole.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Picker("Kind", selection: $kind) {
                    Text("Human").tag(CrewKind.human)
                    Text("AI agent").tag(CrewKind.agent)
                }
                Text("They get a credential scoped to \(boardingPass.code) only. They can propose updates; only you commit them.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Add crew")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let crew = CrewMember(id: "CW-\(UUID().uuidString.prefix(6))", displayName: name, role: role,
                                              kind: kind, airlineId: boardingPass.airlineId ?? "")
                        let member = model.actingMemberId
                        if let tower = model.tower {
                            model.confirm(.addCrew(crew, to: boardingPass.id, journey: tower.journey, by: member)) { proof in
                                model.perform("\(crew.displayName) added", on: tower) { t in
                                    _ = try t.addCrew(crew, to: boardingPass.id, by: member, proof: proof)
                                }
                            }
                        }
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
            }
        }
    }
}

/// Changes a leg's status or ETA, with the reason and what it waits on.
struct StatusChangeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let boardingPass: BoardingPass
    @State private var status: FlightStatus = .scheduled
    @State private var changeEta = false
    @State private var eta = Date()
    @State private var reason = ""
    @State private var cause: WaitingCause = .passenger
    @State private var message = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Status", selection: $status) { ForEach(FlightStatus.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Toggle("Change ETA", isOn: $changeEta)
                if changeEta { DatePicker("New ETA", selection: $eta, displayedComponents: .date) }
                Section("Reason (required when the flight is delayed)") {
                    TextField("Reason", text: $reason)
                    Picker("Cause", selection: $cause) { ForEach(WaitingCause.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                }
                TextField("Note", text: $message)
            }
            .navigationTitle(boardingPass.code)
            .onAppear { status = boardingPass.status; eta = boardingPass.eta ?? Date() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Commit") {
                        let change = StatusChange(status: status == boardingPass.status ? nil : status,
                                                  eta: changeEta ? eta : nil,
                                                  reason: reason.isEmpty ? nil : reason,
                                                  cause: reason.isEmpty ? nil : cause)
                        model.propose(boardingPassId: boardingPass.id, message: message.isEmpty ? "Status update" : message, change: change)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Journeys: swipe across every journey you are in

/// One page per journey. Swiping changes the selected journey, which the Tower tab follows.
struct JourneysView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("journeyStyle") private var style: JourneyStyle = .stops

    var body: some View {
        let journeys = model.journeys
        Group {
            if journeys.isEmpty {
                NoJourneyView()
            } else {
                VStack(spacing: 0) {
                    Picker("View", selection: $style) {
                        ForEach(JourneyStyle.allCases) { s in
                            Label(s.rawValue, systemImage: s.symbol).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)

                    if style == .orbit {
                        OrbitScreen()
                    } else {
                    TabView(selection: Binding(get: { model.journey?.id ?? journeys[0].id },
                                               set: { model.selectJourney($0) })) {
                        ForEach(Array(journeys.enumerated()), id: \.element.id) { index, journey in
                            page(journey, index: index, count: journeys.count)
                                .tag(journey.id)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: journeys.count > 1 ? .always : .never))
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                    }
                }
            }
        }
        .navigationTitle("Journey")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    DeparturesView()
                } label: {
                    Label("Departures", systemImage: "airplane.departure")
                }
            }
        }
        .navigationDestination(for: String.self) { id in BoardingPassDetailView(boardingPassId: id) }
    }

    @ViewBuilder private func page(_ journey: Journey, index: Int, count: Int) -> some View {
        let position = count > 1 ? "Journey \(index + 1) of \(count)" : nil
        if style == .stops {
            JourneyMapView(journeyId: journey.id, position: position)
        } else {
            ScrollView {
                JourneyPictureView(journeyId: journey.id, style: style, position: position)
            }
        }
    }
}

// MARK: - Journey map: are we getting closer, and what's holding us up?

/// The journey as a list of stops with the provider map beside or below it.
struct JourneyMapView: View {
    @Environment(AppModel.self) private var model
    let journeyId: String
    var position: String?
    /// Build 27: the leg highlighted on the provider map and in the list.
    @State private var selectedLeg: String?

    var body: some View {
        if let journey = model.journeys.first(where: { $0.id == journeyId }) {
            let rows = model.board(for: journeyId)
            let arrivals = model.passport.forms.filter { $0.ref?.journeyId == journeyId && $0.status == .pending }.compactMap(\.arrival)
            let map = ProviderMapView(journey: journey, rows: rows, arrivals: arrivals, selectedId: $selectedLeg)
            // Build 27: landscape (wide): stops left, map right. Portrait: map under the stops.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    stopsList(journey, rows: rows).frame(minWidth: 540, idealWidth: 540, maxWidth: .infinity)
                    map.frame(minWidth: 540, idealWidth: 540, maxWidth: .infinity).padding()
                }
                stopsList(journey, rows: rows, footer: AnyView(map.frame(height: 380).padding(.top, 20)))
            }
        }
    }

    private func stopsList(_ journey: Journey, rows: [FlightBoardRow], footer: AnyView? = nil) -> some View {
        let currentId = rows.first { !$0.status.isTerminal }?.id
        return ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let position { Text(position).font(.caption.bold()).foregroundStyle(.secondary) }
                        Text(journey.title).font(.title2.bold())
                        ProgressView(value: journey.completion)
                        Text("\(Int(journey.completion * 100))% of the way to \(journey.destination.title)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 20)

                    ForEach(rows) { row in
                        stopRow(row, journey: journey, isCurrent: row.id == currentId)
                    }
                    DestinationStopView(destination: journey.destination)
                    if let footer { footer }
                }
                .padding()
                .padding(.bottom, 40)
            }
    }

    /// One stop, with a button that finds its provider on the map (build 27).
    private func stopRow(_ row: FlightBoardRow, journey: Journey, isCurrent: Bool) -> some View {
        let selected = selectedLeg == row.id
        let highlight: Color = selected ? AvalonPalette.gold.opacity(0.12) : .clear
        return HStack(alignment: .top, spacing: 6) {
            NavigationLink(value: row.id) {
                JourneyStopView(row: row, isCurrent: isCurrent)
            }
            .buttonStyle(.plain)
            // Opening a stop works on its own journey.
            .simultaneousGesture(TapGesture().onEnded { model.selectJourney(journeyId) })
            if hasAddress(journey, row) {
                Button {
                    withAnimation { selectedLeg = row.id }
                } label: {
                    Image(systemName: selected ? "mappin.circle.fill" : "mappin.circle").font(.title3)
                }
                .accessibilityLabel("Show on the map")
            }
        }
        .padding(.horizontal, 6)
        .background(highlight, in: RoundedRectangle(cornerRadius: 12))
    }

    private func hasAddress(_ journey: Journey, _ row: FlightBoardRow) -> Bool {
        guard let bp = journey.boardingPasses.first(where: { $0.id == row.id }) else { return false }
        return journey.airline(bp.airlineId)?.address != nil
    }
}

/// One stop in the list.
struct JourneyStopView: View {
    let row: FlightBoardRow
    let isCurrent: Bool

    private var done: Bool { row.status == .landed || row.status == .closed }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(done ? Color.green : (isCurrent ? Color.blue : Color(.systemGray5)))
                        .frame(width: 40, height: 40)
                    Image(systemName: done ? "checkmark" : (row.kind == .customs ? "signature" : "airplane"))
                        .foregroundStyle(done || isCurrent ? Color.white : Color.secondary)
                }
                Rectangle()
                    .fill(done ? Color.green : Color(.systemGray4))
                    .frame(width: 3, height: 56)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(row.code).font(.system(.subheadline, design: .monospaced).bold())
                    Text(row.title).font(.headline)
                }
                NameLine(name: row.operatedBy, size: 18).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(row.status.rawValue.uppercased()).font(.caption.bold()).foregroundStyle(row.status.color)
                    if let eta = row.eta { Text("ETA \(shortDate.string(from: eta))").font(.caption).foregroundStyle(.secondary) }
                }
                if let holding = row.holdingParty { Label(holding, systemImage: "hourglass").font(.caption).foregroundStyle(.orange) }
                if let delayedBy = row.delayedBy { Label("Delayed by \(delayedBy)", systemImage: "arrow.down.right").font(.caption).foregroundStyle(.red) }
            }
            .padding(.top, 8)
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

/// The last stop: where the journey is headed and how success is judged.
struct DestinationStopView: View {
    let destination: Destination

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(destination.status == .achieved ? Color.green : Color.orange)
                    .frame(width: 40, height: 40)
                Image(systemName: "flag.checkered").foregroundStyle(Color.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(destination.title).font(.headline)
                Text(destination.status == .achieved ? "Arrived" : "Destination")
                    .font(.caption.bold())
                    .foregroundStyle(destination.status == .achieved ? Color.green : Color.orange)
                ForEach(destination.successCriteria, id: \.self) { c in
                    Label(c, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)
        }
    }
}

// The Lounge moved to LoungeViews.swift (Jet-Stream chat) in build 5.
