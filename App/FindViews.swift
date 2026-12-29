// Map
// Does: Find (Command-K) across hubs and journeys, and a hub's map of airports.
// Domain: Airport, Airline, Flight, Journey
// Interactions: I-19

import SwiftUI
import Model
import Visuals

// Build 12: Find (⌘K on iPad with a keyboard) and the airports map of a hub.
// Shapes stay the same everywhere: square = airport, circle = airline, triangle = flight.

/// One search hit.
struct FindHit: Identifiable, Hashable {
    /// What was found.
    enum Kind: String { case airport = "Airports", airline = "Airlines", flight = "Flights", journey = "Journeys" }
    var id: String
    var kind: Kind
    var title: String
    var detail: String
    var fileId: String
    var airportId: String?
}

/// Splits "a: anti" into the kind filter and the words. Prefixes: a: airports, l: airlines, f: flights, # journeys.
struct FindQuery {
    var kind: FindHit.Kind?
    var text: String

    init(_ raw: String) {
        var t = raw.trimmingCharacters(in: .whitespaces)
        kind = nil
        let prefixes: [(String, FindHit.Kind)] = [("a:", .airport), ("l:", .airline), ("f:", .flight), ("#", .journey)]
        for (prefix, k) in prefixes where t.lowercased().hasPrefix(prefix) {
            kind = k
            t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        text = t
    }

    /// True when the text contains what was typed. An empty search matches everything.
    func matches(_ s: String) -> Bool {
        text.isEmpty || s.localizedCaseInsensitiveContains(text)
    }
}

extension AppModel {
    /// Searches airports, airlines, flights and journeys on this device.
    func find(_ raw: String) -> [FindHit] {
        let q = FindQuery(raw)
        var hits: [FindHit] = []
        for file in hubs.files {
            for package in file.packages {
                if q.kind == nil || q.kind == .airport {
                    for a in package.airports where q.matches(a.name) || q.matches(a.summary ?? "") {
                        hits.append(FindHit(id: "a-\(file.id)-\(a.id)", kind: .airport, title: a.name,
                                            detail: "\(file.identity.name) · \(a.airlineIds.count) airlines",
                                            fileId: file.id, airportId: a.id))
                    }
                }
                if q.kind == nil || q.kind == .airline {
                    for l in package.airlines where q.matches(l.displayName) || q.matches(l.type) {
                        let airport = package.airports.first { $0.airlineIds.contains(l.id) }
                        hits.append(FindHit(id: "l-\(file.id)-\(l.id)", kind: .airline, title: l.displayName,
                                            detail: [l.type, airport?.name].compactMap { $0 }.joined(separator: " · "),
                                            fileId: file.id, airportId: airport?.id))
                    }
                }
                if q.kind == nil || q.kind == .flight {
                    for f in package.flights where q.matches(f.title) || q.matches(f.description) {
                        let airport = package.airports.first { $0.airlineIds.contains(f.airlineId) }
                        let airline = package.airlines.first { $0.id == f.airlineId }
                        hits.append(FindHit(id: "f-\(file.id)-\(f.id)", kind: .flight, title: f.title,
                                            detail: airline?.displayName ?? file.identity.name,
                                            fileId: file.id, airportId: airport?.id))
                    }
                }
            }
        }
        if q.kind == nil || q.kind == .journey {
            for j in journeys where q.matches(j.title) || q.matches(j.destination.title) {
                hits.append(FindHit(id: "j-\(j.id)", kind: .journey, title: j.title,
                                    detail: "To \(j.destination.title)", fileId: "", airportId: nil))
            }
        }
        // The same airport or airline can appear in more than one package.
        var seen = Set<String>()
        return hits.filter { seen.insert($0.id).inserted }
    }
}

/// The shape for each kind: square airport, circle airline, triangle flight.
struct FindShape: View {
    let kind: FindHit.Kind
    var body: some View {
        switch kind {
        case .airport: RoundedRectangle(cornerRadius: 3).fill(AvalonPalette.slate).frame(width: 12, height: 12)
        case .airline: Circle().fill(AvalonPalette.gold).frame(width: 12, height: 12)
        case .flight: Image(systemName: "triangle.fill").font(.system(size: 11)).foregroundStyle(AvalonPalette.teal)
        case .journey: Image(systemName: "airplane").font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

/// The search screen.
struct FindView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var text = ""
    @FocusState private var focused: Bool

    private let kinds: [FindHit.Kind] = [.airport, .airline, .flight, .journey]

    var body: some View {
        let hits = model.find(text)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Airport, airline, flight or journey", text: $text)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .font(.title3)
            .padding(12)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["a: airports", "l: airlines", "f: flights", "# journeys"], id: \.self) { hint in
                        Button(hint) { text = String(hint.prefix(while: { $0 != " " })) + " " }
                            .font(.caption.monospaced())
                            .buttonStyle(.bordered)
                    }
                }
            }

            if hits.isEmpty {
                ContentUnavailableView.search(text: text)
            } else if sizeClass == .regular {
                ScrollView {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(kinds, id: \.self) { kind in
                            let group = hits.filter { $0.kind == kind }
                            if !group.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    header(kind, count: group.count)
                                    ForEach(group) { hit in row(hit) }
                                }
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }
                    }
                }
            } else {
                List {
                    ForEach(kinds, id: \.self) { kind in
                        let group = hits.filter { $0.kind == kind }
                        if !group.isEmpty {
                            Section { ForEach(group) { hit in row(hit) } } header: { header(kind, count: group.count) }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .padding()
        .navigationTitle("Find")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
        }
        .onAppear { focused = true }
    }

    private func header(_ kind: FindHit.Kind, count: Int) -> some View {
        HStack(spacing: 6) {
            FindShape(kind: kind)
            Text("\(kind.rawValue) · \(count)").font(.caption.bold()).textCase(.uppercase).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func row(_ hit: FindHit) -> some View {
        if hit.kind == .journey {
            Button {
                model.selectJourney(String(hit.id.dropFirst(2)))
                dismiss()
            } label: { label(hit) }
            .buttonStyle(.plain)
        } else if let file = model.hubs.files.first(where: { $0.id == hit.fileId }),
                  let airportId = hit.airportId,
                  let airport = file.packages.flatMap(\.airports).first(where: { $0.id == airportId }) {
            NavigationLink { AirportDetailView(file: file, airport: airport) } label: { label(hit) }
                .buttonStyle(.plain)
        } else {
            label(hit)
        }
    }

    private func label(_ hit: FindHit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hit.title).font(.subheadline.bold())
            Text(hit.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}

// MARK: - Airports map: a hub's airports, bigger = more airlines

/// A hub's airports drawn as a map.
struct AirportsMapView: View {
    let file: HubFile
    let hub: Hub
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedId: String?

    var body: some View {
        let airports = file.airports(in: hub.id)
        let selected = airports.first { $0.id == selectedId } ?? airports.first
        Group {
            if airports.isEmpty {
                ContentUnavailableView("No airports yet", systemImage: "building.2")
            } else if sizeClass == .regular {
                HStack(spacing: 0) {
                    map(airports, selected: selected).padding()
                    Divider()
                    if let selected {
                        AirportDetailView(file: file, airport: selected)
                            .frame(width: 380)
                            .id(selected.id)
                    }
                }
            } else {
                ScrollView { map(airports, selected: nil).frame(height: 460).padding() }
            }
        }
        .navigationTitle(hub.name)
    }

    private func map(_ airports: [Airport], selected: Airport?) -> some View {
        GeometryReader { geo in
            let size = geo.size
            let maxCount = max(airports.map(\.airlineIds.count).max() ?? 1, 1)
            ZStack {
                RoundedRectangle(cornerRadius: 20).fill(.background.secondary)
                ForEach(Array(airports.enumerated()), id: \.element.id) { i, airport in
                    let p = spot(i, of: airports.count, in: size)
                    let side = 56 + 48 * CGFloat(airport.airlineIds.count) / CGFloat(maxCount)
                    let isSelected = airport.id == selected?.id
                    Group {
                        if sizeClass == .regular {
                            Button { selectedId = airport.id } label: { tile(airport, side: side, selected: isSelected) }
                        } else {
                            NavigationLink { AirportDetailView(file: file, airport: airport) } label: {
                                tile(airport, side: side, selected: false)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .position(p)
                }
            }
        }
    }

    /// Airports on a loose ring so the map reads like an airfield, not a list.
    private func spot(_ i: Int, of n: Int, in size: CGSize) -> CGPoint {
        guard n > 1 else { return CGPoint(x: size.width / 2, y: size.height / 2) }
        let angle = (Double(i) / Double(n)) * 2 * .pi - .pi / 2
        let rx = size.width * 0.32, ry = size.height * 0.30
        return CGPoint(x: size.width / 2 + rx * CGFloat(cos(angle)), y: size.height / 2 + ry * CGFloat(sin(angle)))
    }

    private func tile(_ airport: Airport, side: CGFloat, selected: Bool) -> some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: side * 0.2)
                .fill(selected ? AvalonPalette.slate : AvalonPalette.slate.opacity(0.35))
                .frame(width: side, height: side)
                .overlay(
                    RoundedRectangle(cornerRadius: side * 0.24)
                        .stroke(selected ? AvalonPalette.gold : Color.clear, lineWidth: 3)
                        .padding(-5)
                )
            Text(airport.name).font(.caption.bold()).multilineTextAlignment(.center).lineLimit(2).frame(width: 130)
            Text("\(airport.airlineIds.count) airline\(airport.airlineIds.count == 1 ? "" : "s")")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
