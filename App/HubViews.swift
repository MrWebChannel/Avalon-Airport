// Map
// Does: The Hub tab: providers, hubs, airports, airlines and flights, and where hub files are managed.
// Domain: HubIdentity, Hub, Airport, Airline, Flight
// Interactions: I-05, I-06

import SwiftUI
import UniformTypeIdentifiers
import Model
import YAML
import Engine
import JetStream
import Passport

// MARK: - Hub screen: identities on top (pinned first), then shared hubs
//
// Hub = content with domains of expertise. Airport = one domain. Airline = a service provider.
// Flight = a service. Each identity (HCS, a firm, or "shared") comes from one hub file.

/// The Hub tab's first screen: providers, shared hubs and provider mode.
struct HubView: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: Set<String> = []
    @State private var shareItem: ShareItem?
    @State private var reviewingFile = false

    var body: some View {
        let library = model.hubs
        List {
            if !library.namedFiles.isEmpty {
                Section {
                    ForEach(library.namedFiles) { file in
                        identityBlock(file)
                    }
                } header: {
                    Text("Providers")
                } footer: {
                    Text("Touch and hold a provider to pin it to the top. Gold wings: the hub file is signed by its owner.")
                }
            }
            if !library.sharedFiles.isEmpty {
                Section("Shared hubs") {
                    ForEach(library.sharedFiles) { file in
                        ForEach(file.hubs) { hub in hubLink(hub, in: file) }
                    }
                }
            }
            Section {
                // Build 32: the Trust Engine's tiers for the providers on this device's journeys.
                NavigationLink { TrustView() } label: { Label("Provider trust", systemImage: "shield.lefthalf.filled") }
                NavigationLink {
                    ProviderView()
                } label: {
                    Label("Flights I operate for other Captains", systemImage: "briefcase")
                }
                NavigationLink {
                    FlightDraftsView()
                } label: {
                    Label("Flight Builder", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                }
                Button {
                    reviewingFile = true
                } label: {
                    Label("Review a flight a pilot sent", systemImage: "tray.and.arrow.down")
                }
            } header: {
                Text("Provider mode")
            } footer: {
                Text("Import a .avj a Captain sent you, propose updates, send the reply back. Build new flights in the Flight Builder and send them to a Captain.")
            }
        }
        .navigationTitle("Airport Hub")
        .fileImporter(isPresented: $reviewingFile, allowedContentTypes: [.yaml, UTType(filenameExtension: "yml") ?? .yaml, .plainText]) { result in
            guard case .success(let url) = result else { return }
            model.importManifest(from: url)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { ManageHubsView() } label: { Label("Manage hubs", systemImage: "slider.horizontal.3") }
            }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { FindView() } label: { Label("Find", systemImage: "magnifyingglass") }
            }
        }
        .sheet(item: $shareItem) { item in ShareSheetView(url: item.url, note: "A hub file (YAML). Edit it in any editor, then import it again from Manage hubs.") }
    }

    @ViewBuilder
    private func identityBlock(_ file: HubFile) -> some View {
        let isOpen = expanded.contains(file.id)
        Button {
            withAnimation { if isOpen { expanded.remove(file.id) } else { expanded.insert(file.id) } }
        } label: {
            HStack(spacing: 12) {
                IdentityBadge(name: file.identity.name)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(file.identity.name).font(.headline).foregroundStyle(.primary)
                        if file.isVerified { WingsPin().frame(width: 30, height: 14).accessibilityLabel("Verified") }
                        if model.hubs.isPinned(file.id) { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange) }
                    }
                    Text("\(file.hubs.count) hub\(file.hubs.count == 1 ? "" : "s")\(file.identity.summary.map { " · \($0)" } ?? "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(.secondary)
            }
        }
        .contextMenu {
            Button { model.hubs.togglePin(file.id) } label: {
                Label(model.hubs.isPinned(file.id) ? "Unpin" : "Pin to top", systemImage: model.hubs.isPinned(file.id) ? "pin.slash" : "pin")
            }
            Button {
                do { shareItem = ShareItem(url: try model.hubs.exportFile(file)) } catch { model.errorMessage = error.localizedDescription }
            } label: { Label("Export hub file", systemImage: "square.and.arrow.up") }
        }
        if isOpen {
            ForEach(file.hubs) { hub in hubLink(hub, in: file).padding(.leading, 20) }
        }
    }

    private func hubLink(_ hub: Hub, in file: HubFile) -> some View {
        NavigationLink {
            HubDetailView(file: file, hub: hub)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(hub.name).font(.subheadline.bold())
                Text("\(file.airports(in: hub.id).count) airport\(file.airports(in: hub.id).count == 1 ? "" : "s") · \(hub.summary)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// A round initial badge for an identity (logos are links; the app does not fetch them yet).
struct IdentityBadge: View {
    let name: String
    var body: some View {
        NamePicture(name: name, size: 36, kind: .firm)
    }
}

/// Gold flight-wing pin: shown when a hub file is signed by its identity's owner.
struct WingsPin: View {
    static let gold = Color(red: 0.86, green: 0.68, blue: 0.22)
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                WingShape().fill(Self.gold).frame(width: w * 0.46, height: h).position(x: w * 0.24, y: h / 2)
                WingShape().fill(Self.gold).frame(width: w * 0.46, height: h)
                    .scaleEffect(x: -1, y: 1).position(x: w * 0.76, y: h / 2)
                Circle().fill(Self.gold).frame(width: h * 0.8, height: h * 0.8).position(x: w / 2, y: h / 2)
                Image(systemName: "airplane").font(.system(size: h * 0.45, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.75)).position(x: w / 2, y: h / 2)
            }
        }
    }
}

/// One wing, pointing left, feathered toward the tip.
struct WingShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.25))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.1))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.25, y: r.minY + r.height * 0.42))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.5))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.42, y: r.minY + r.height * 0.7))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.32, y: r.minY + r.height * 0.8))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.85))
        p.closeSubpath()
        return p
    }
}

// MARK: - One hub: airports → airlines → flights, and journeys to start

/// One hub: journeys to start and its airports.
struct HubDetailView: View {
    let file: HubFile
    let hub: Hub

    var body: some View {
        List {
            let packages = file.packages(in: hub.id)
            let templates = packages.flatMap { pkg in pkg.journeyTemplates.map { (package: pkg, template: $0) } }
            Section("Start a journey") {
                if templates.isEmpty { Text("No journeys in this hub yet").font(.footnote).foregroundStyle(.secondary) }
                ForEach(templates, id: \.template.id) { pair in
                    NavigationLink {
                        StartJourneyView(package: pair.package, template: pair.template)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(pair.template.title).font(.headline)
                            Text("To \(pair.template.destinationTitle)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Airports (domains of expertise)") {
                ForEach(file.airports(in: hub.id)) { airport in
                    NavigationLink {
                        AirportDetailView(file: file, airport: airport)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(airport.name).font(.headline)
                            if let summary = airport.summary { Text(summary).font(.caption).foregroundStyle(.secondary) }
                            Text("\(airport.airlineIds.count) airline\(airport.airlineIds.count == 1 ? "" : "s")")
                                .font(.caption2).foregroundStyle(.tertiary)
                            if let brigadier = airport.brigadier {
                                NameLine(name: brigadier, text: "Brigadier: \(brigadier)", size: 18).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let card = hub.contact, !card.isEmpty {
                Section("Hub") { BusinessCardView(card: card, caption: "Hub") }
            }
        }
        .navigationTitle(hub.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { AirportsMapView(file: file, hub: hub) } label: { Label("Airports map", systemImage: "map") }
            }
        }
    }
}

/// One airport: its Brigadier, its airlines and their flights.
struct AirportDetailView: View {
    let file: HubFile
    let airport: Airport

    var body: some View {
        List {
            let airlines = file.airlines(in: airport)
            if let brigadier = airport.brigadier {
                Section {
                    LabeledContent("Brigadier") { NameLine(name: brigadier) }
                } footer: {
                    Text("Owns this airport and answers for the whole journey, across its airlines.")
                }
            }
            Section {
                NavigationLink { UpcomingFlightsView(airport: airport) } label: { Label("Upcoming flights", systemImage: "calendar") }
                NavigationLink { FlightListEditorView(file: file, airport: airport) } label: { Label("Flights on your website", systemImage: "globe") }
            } footer: {
                Text("\"Flights on your website\" is for whoever runs this airport.")
            }
            if airlines.isEmpty {
                Text("No airlines in this airport yet.").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(airlines) { airline in
                Section {
                    ForEach(file.flights(of: airline.id)) { flight in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(flight.title).font(.subheadline.bold())
                            Text(flight.description).font(.caption).foregroundStyle(.secondary)
                            if let stages = flight.waypoints, !stages.isEmpty {
                                Text(stages.map(\.title).joined(separator: " → ")).font(.caption).foregroundStyle(.secondary)
                            }
                            if let link = flight.url, let url = URL(string: link) {
                                Link("Open where it's delivered", destination: url).font(.caption)
                            }
                        }
                    }
                    if let card = airline.contact, !card.isEmpty { BusinessCardView(card: card, caption: airline.displayName) }
                } header: {
                    NameLine(name: airline.displayName, text: "\(airline.displayName) · \(airline.type)")
                }
            }
        }
        .navigationTitle(airport.name)
    }
}

// MARK: - Manage hubs: import, export, remove, restore, demo reset

/// Import, export, remove and restore hub files, and load or reset the demo.
struct ManageHubsView: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    @State private var shareItem: ShareItem?
    @State private var removing: HubFile?
    @State private var confirmReset = false

    var body: some View {
        List {
            Section {
                Button { importing = true } label: { Label("Import hub file (YAML)", systemImage: "square.and.arrow.down") }
            } footer: {
                Text("One file per identity. A file with the same identity replaces the one installed. Example: samples/hubs/community-sample.yaml in the repo.")
            }
            Section("Installed") {
                ForEach(model.hubs.files) { file in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(file.identity.name).font(.headline)
                            if file.isVerified { WingsPin().frame(width: 30, height: 14) }
                        }
                        Text("\(file.identity.isShared ? "Shared" : "Identity \(file.identity.id)") · version \(file.version) · \(file.hubs.count) hubs")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Fingerprint \(file.fingerprint.prefix(16))…").font(.caption2.monospaced()).foregroundStyle(.tertiary)
                            .textSelection(.enabled)
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) { removing = file }
                        Button("Export") {
                            do { shareItem = ShareItem(url: try model.hubs.exportFile(file)) } catch { model.errorMessage = error.localizedDescription }
                        }.tint(.blue)
                    }
                }
                Button("Restore sample hubs") { model.hubs.restoreSamples() }
            }
            if !model.hubs.approved.isEmpty {
                Section {
                    ForEach(model.hubs.approved, id: \.draft.id) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.draft.title).font(.headline)
                            Text("By \(a.draft.author) · approved \(a.approvedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) { model.hubs.removeApproved(a.draft.id) }
                        }
                    }
                } header: {
                    Text("Approved flights")
                } footer: {
                    Text("Flights you approved from the Flight Builder. Swipe to remove one from the hub; journeys already started keep running.")
                }
            }
            Section {
                Button("Load demo journeys") { model.loadDemoJourneys() }
                Button("Reset demo", role: .destructive) { confirmReset = true }
            } header: {
                Text("Demo")
            } footer: {
                Text("Load demo journeys adds five fictional journeys in different states (flown, under way, delayed, waiting on you, an airline or an outside provider). Reset demo deletes every journey, the Passport and the Atlas on this device. Hubs stay.")
            }
        }
        .navigationTitle("Manage hubs")
        .sheet(item: $shareItem) { item in ShareSheetView(url: item.url, note: "A hub file (YAML). Edit it in any editor, then import it again from Manage hubs.") }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.yaml, UTType(filenameExtension: "yml") ?? .yaml, .plainText]) { result in
            guard case .success(let url) = result else { return }
            do {
                let file = try model.hubs.readFile(at: url)
                let member = model.actingMemberId
                model.confirm(.importHub(file, by: member)) { proof in
                    do {
                        model.infoMessage = try model.hubs.install(file, by: member, proof: proof, gate: model.human)
                    } catch { model.errorMessage = error.localizedDescription }
                }
            } catch { model.errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Remove \(removing?.identity.name ?? "")? Journeys already started keep running.",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let file = removing { model.hubs.remove(file.id) }
                removing = nil
            }
        }
        .confirmationDialog("Reset the demo? This deletes all journeys and the Passport.", isPresented: $confirmReset,
                            titleVisibility: .visible) {
            Button("Reset demo", role: .destructive) { model.resetDemo() }
        }
    }
}
