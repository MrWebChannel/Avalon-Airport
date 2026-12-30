// Map
// Does: The Apple TV app: read-only boards, showing demo journeys for now.
// Domain: Journey, WaitingAction, JourneyInstruments
// Interactions: I-36

import SwiftUI
import Model
import Engine
import Visuals

// Build 22: the Apple TV app. Read-only, for the room: the Departures Board, the Orbit (BTS3) and each
// journey's Route and Altitude instruments, driven by the Siri Remote (focus engine). No signing, no web
// views, no media playback. Until sync exists (see "Device roles" in spec/domain-model.md) it shows the
// demo journeys, built by the same Engine code the iPhone/iPad app uses.

/// Where the TV app starts.
@main
struct AvalonTVApp: App {
    @State private var model = TVModel()

    var body: some Scene {
        WindowGroup {
            TVRootView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

/// The demo journeys on the TV. The TV can't change anything.
@Observable
final class TVModel {
    private(set) var towers: [FlightTower]

    init() {
        towers = DemoJourneys.make(captainName: "Captain")
    }

    var journeys: [Journey] { towers.map(\.journey) }

    /// One journey's flight board.
    func board(for journeyId: String) -> [FlightBoardRow] {
        towers.first { $0.journey.id == journeyId }?.flightBoard() ?? []
    }

    /// A journey's legs, ready to draw.
    func legs(for journeyId: String) -> [JourneyLeg] {
        let rows = board(for: journeyId)
        let currentId = rows.first { !$0.status.isTerminal }?.id
        return rows.map { $0.leg(currentId: currentId) }
    }

    /// Every leg of every journey: open legs first by date, finished legs last.
    var departures: [DepartureRow] {
        var open: [(Date, DepartureRow)] = []
        var done: [DepartureRow] = []
        for journey in journeys {
            for row in board(for: journey.id) {
                let dep = row.departure(journeyTitle: journey.title)
                if row.status.isTerminal { done.append(dep) } else { open.append((row.eta ?? .distantFuture, dep)) }
            }
        }
        return open.sorted { $0.0 < $1.0 }.map(\.1) + done
    }

    /// A journey's dials.
    func instruments(for journeyId: String) -> JourneyInstruments? {
        journeys.first { $0.id == journeyId }.map { JourneyInstruments.make(journey: $0, forms: []) }
    }

    /// Loads fresh demo journeys. Real journeys wait for syncing.
    /// Interaction I-36: Show journeys on Apple TV.
    func reload() { towers = DemoJourneys.make(captainName: "Captain") }
}

/// The TV's tabs.
struct TVRootView: View {
    var body: some View {
        TabView {
            TVDeparturesView()
                .tabItem { Label("Departures", systemImage: "airplane.departure") }
            TVOrbitView()
                .tabItem { Label("Orbit", systemImage: "circle.circle") }
            TVJourneyView()
                .tabItem { Label("Journeys", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
            TVAboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
    }
}

// MARK: - Departures

/// The board pages itself like an airport screen: 9 rows at a time, a new page every 10 seconds.
struct TVDeparturesView: View {
    @Environment(TVModel.self) private var model
    private let pageSize = 9

    var body: some View {
        let rows = model.departures
        let pages = max(Int(ceil(Double(rows.count) / Double(pageSize))), 1)
        TimelineView(.periodic(from: .now, by: 10)) { context in
            let page = Int(context.date.timeIntervalSinceReferenceDate / 10) % pages
            let slice = Array(rows.dropFirst(page * pageSize).prefix(pageSize))
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    Label("DEPARTURES", systemImage: "airplane.departure")
                        .font(.system(size: 44, weight: .heavy)).kerning(4)
                        .foregroundStyle(AvalonPalette.gold)
                    Spacer()
                    Text("\(model.journeys.count) journeys · \(rows.count) flights")
                        .foregroundStyle(.secondary)
                    if pages > 1 {
                        Text("Page \(page + 1) of \(pages)").foregroundStyle(.secondary)
                    }
                    Text(context.date, style: .time).font(.title2.monospacedDigit().bold())
                }
                DeparturesBoardView(rows: slice)
                    .font(.title3)
                    .animation(.easeInOut, value: page)
                Spacer(minLength: 0)
                Text("Red rows are held up; the line underneath says by whom.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 80).padding(.vertical, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AvalonPalette.navy)
        }
        // Lets the tab bar keep focus while the board pages itself.
        .focusable()
    }
}

// MARK: - Orbit

/// Orbit on the TV.
struct TVOrbitView: View {
    @Environment(TVModel.self) private var model
    /// Empty = all journeys.
    @State private var chosen: Set<String> = []
    @State private var selectedId: String?
    @FocusState private var focusedEntry: String?

    var body: some View {
        let journeys = model.journeys
        let visible = chosen.isEmpty ? Set(journeys.map(\.id)) : chosen
        let entries = OrbitEntry.make(journeys: journeys, visible: visible)
        let captain = journeys.first?.members.first { $0.role == .captain }?.displayName ?? "You"
        HStack(alignment: .top, spacing: 60) {
            VStack(spacing: 20) {
                OrbitView(dots: entries.map(\.dot), captain: captain, selectedId: selectedId)
                if let entry = entries.first(where: { $0.id == selectedId }) {
                    card(entry)
                } else {
                    Text("Move through the list on the right to light up a dot.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    journeyChooser(journeys)
                    bottlenecks(entries)
                    waitingList(entries)
                }
                .padding(.vertical, 20)
            }
            .frame(width: 720)
        }
        .padding(60)
        .onChange(of: focusedEntry) { _, id in if let id { selectedId = id } }
    }

    private func journeyChooser(_ journeys: [Journey]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SHOW").font(.caption.bold()).foregroundStyle(.secondary)
            ScrollView(.horizontal) {
                HStack(spacing: 20) {
                    Button { chosen.removeAll() } label: {
                        Label("All", systemImage: chosen.isEmpty ? "checkmark.circle.fill" : "circle")
                    }
                    ForEach(Array(journeys.enumerated()), id: \.element.id) { index, journey in
                        Button {
                            if chosen.contains(journey.id) { chosen.remove(journey.id) } else { chosen.insert(journey.id) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: chosen.contains(journey.id) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(OrbitColors.journey(index))
                                Text("\(OrbitEntry.letter(index)) · \(journey.title)").lineLimit(1)
                            }
                        }
                    }
                }
                .padding(.vertical, 20).padding(.horizontal, 4)
            }
            .scrollClipDisabled()
        }
    }

    private func bottlenecks(_ entries: [OrbitEntry]) -> some View {
        let counts = Dictionary(grouping: entries, by: { $0.action.ring }).mapValues(\.count)
        let top = counts.values.max() ?? 0
        let busiest = BTS3Ring.allCases.first { (counts[$0] ?? 0) == top && top > 0 }
        return VStack(alignment: .leading, spacing: 12) {
            Text("WAITING BY RING · \(entries.count)").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(BTS3Ring.allCases.reversed(), id: \.self) { ring in
                let n = counts[ring] ?? 0
                HStack(spacing: 16) {
                    Text(ring.title).font(.callout.bold()).foregroundStyle(OrbitColors.ring(ring))
                        .frame(width: 300, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Color.secondary.opacity(0.2))
                            .overlay(alignment: .leading) {
                                Capsule().fill(OrbitColors.ring(ring))
                                    .frame(width: top == 0 ? 0 : g.size.width * CGFloat(n) / CGFloat(top))
                            }
                    }
                    .frame(height: 14)
                    Text("\(n)").font(.callout.bold()).frame(width: 40, alignment: .trailing)
                }
            }
            if let busiest {
                Text(busiest.callout).font(.callout)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(OrbitColors.ring(busiest).opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func waitingList(_ entries: [OrbitEntry]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WAITING NOW").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(BTS3Ring.allCases.reversed(), id: \.self) { ring in
                ForEach(entries.filter { $0.action.ring == ring }) { entry in
                    Button { selectedId = entry.id } label: {
                        HStack(spacing: 18) {
                            Text(entry.dot.label)
                                .font(.callout.bold()).foregroundStyle(.white)
                                .frame(width: 60, height: 60)
                                .background(OrbitColors.journey(entry.dot.journeyIndex), in: Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.action.title).font(.headline)
                                Text("\(entry.action.who) · \(ring.title)").font(.callout)
                                    .foregroundStyle(OrbitColors.ring(ring))
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .focused($focusedEntry, equals: entry.id)
                }
            }
            if entries.isEmpty {
                Text("Nothing is waiting. Every open leg is still ahead.").foregroundStyle(.secondary)
            }
        }
    }

    private func card(_ entry: OrbitEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(entry.dot.label) · \(entry.journeyTitle) · \(entry.action.ring.title)")
                .font(.callout.bold())
                .foregroundStyle(OrbitColors.ring(entry.action.ring))
            Text(entry.action.title).font(.title3.bold())
            Text("Waiting on \(entry.action.who)")
            Text(entry.action.waitingLine).font(.callout).foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: 760, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - Journeys: Route and Altitude

/// Route or Altitude.
enum TVJourneyStyle: String, CaseIterable, Identifiable {
    case route = "Route", altitude = "Altitude"
    var id: String { rawValue }
}

/// One journey, large.
struct TVJourneyView: View {
    @Environment(TVModel.self) private var model
    @State private var journeyId: String?
    @State private var style: TVJourneyStyle = .route

    var body: some View {
        let journeys = model.journeys
        let current = journeys.first { $0.id == journeyId } ?? journeys.first
        VStack(alignment: .leading, spacing: 24) {
            ScrollView(.horizontal) {
                HStack(spacing: 30) {
                    ForEach(Array(journeys.enumerated()), id: \.element.id) { index, journey in
                        Button { journeyId = journey.id } label: {
                            journeyCard(journey, index: index, selected: journey.id == current?.id)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.vertical, 24).padding(.horizontal, 8)
            }
            .scrollClipDisabled()

            Picker("View", selection: $style) {
                ForEach(TVJourneyStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 600)

            if let journey = current {
                switch style {
                case .route:
                    RouteMapView(legs: model.legs(for: journey.id), destination: journey.destination.title)
                        .padding(24)
                        .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 28))
                        .foregroundStyle(.white)
                        .frame(maxHeight: .infinity)
                case .altitude:
                    if let inst = model.instruments(for: journey.id) {
                        altitude(inst, destination: journey.destination.title)
                    }
                }
            } else {
                Text("No journeys yet.").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 60).padding(.bottom, 40)
    }

    private func journeyCard(_ journey: Journey, index: Int, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(OrbitEntry.letter(index))
                    .font(.headline).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(OrbitColors.journey(index), in: Circle())
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(AvalonPalette.gold) }
            }
            Text(journey.title).font(.headline).lineLimit(1)
            Text("\(Int(journey.completion * 100))% · \(journey.waitingActions().count) waiting")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 340, alignment: .leading)
    }

    private func altitude(_ inst: JourneyInstruments, destination: String) -> some View {
        HStack(alignment: .top, spacing: 30) {
            ComplexityChartView(legs: inst.legs, destination: destination)
                .padding(20)
                .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 28))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 16) {
                DialView(kind: .fuel, reading: inst.fuel)
                DialView(kind: .airspeed, reading: inst.airspeed)
                DialView(kind: .tachometer, reading: inst.tachometer)
                fog(inst.legs)
                Spacer(minLength: 0)
            }
            .frame(width: 620)
        }
    }

    /// On the iPad you tap the fog; on the TV the fog is listed here instead.
    private func fog(_ legs: [InstrumentLeg]) -> some View {
        let foggy = legs.filter { !$0.fog.isEmpty }
        return VStack(alignment: .leading, spacing: 8) {
            Label("FOG · WHAT'S GOING WRONG", systemImage: "cloud.fog")
                .font(.caption.bold()).foregroundStyle(.secondary)
            if foggy.isEmpty {
                Text("Clear skies on every leg.").font(.callout)
            }
            ForEach(foggy) { leg in
                VStack(alignment: .leading, spacing: 2) {
                    Text(leg.title).font(.callout.bold())
                    ForEach(leg.fog, id: \.self) { Text("· \($0)").font(.caption) }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - About

/// The build number, and the hubs that ship with the app.
struct TVAboutView: View {
    @Environment(TVModel.self) private var model
    private let files = SampleCatalog.hubFiles

    var body: some View {
        HStack(alignment: .top, spacing: 60) {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "airplane.circle.fill")
                    .font(.system(size: 120))
                Text("Avalon Airport")
                    .font(.largeTitle.bold())
                Text("Apple TV · read-only. Showing demo journeys until sync from your iPhone or iPad arrives.")
                    .foregroundStyle(.secondary)
                BuildBadge()
                Button("Reload demo journeys") { model.reload() }
            }
            .frame(width: 560, alignment: .leading)
            List {
                ForEach(files) { file in
                    Section(file.identity.name) {
                        ForEach(file.hubs) { hub in
                            SummaryRow(hub.name,
                                       detail: "\(file.airports(in: hub.id).count) airports · \(hub.summary)",
                                       systemImage: "building.2")
                        }
                    }
                }
            }
        }
        .padding(60)
    }
}
