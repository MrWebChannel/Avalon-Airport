// Map
// Does: The Stops map: a pin for each leg whose airline has a public address.
// Domain: BusinessAddress, ArrivalSpec, BoardingPass
// Interactions: I-19

import SwiftUI
import MapKit
import Model
import Engine
import Visuals

// Build 27: the Stops map. A pin for each leg whose airline has a business address, numbered by leg and
// coloured by status; legs at the same address share a pin ("1·4"). Arrive places (build 26) show with
// their circle. Provider addresses only: never the Captain's location, and no pin for legs without an
// address (your decisions, outside parties). Addresses without coordinates are looked up on the device.

/// The map.
struct ProviderMapView: View {
    let journey: Journey
    let rows: [FlightBoardRow]
    let arrivals: [ArrivalSpec]
    @Binding var selectedId: String?
    @State private var looked: [String: CLLocationCoordinate2D] = [:]
    @State private var camera: MapCameraPosition = .automatic

    /// One pin. Legs at the same address share it.
    struct Pin: Identifiable {
        var id: String { legIds.joined(separator: "+") }
        var coordinate: CLLocationCoordinate2D
        var legIds: [String]
        var label: String
        var name: String
        var street: String
        var status: FlightStatus
    }

    private var pins: [Pin] {
        var out: [Pin] = []
        for (i, row) in rows.enumerated() {
            guard let bp = journey.boardingPasses.first(where: { $0.id == row.id }),
                  let airline = journey.airline(bp.airlineId), let address = airline.address,
                  let c = coordinate(address) else { continue }
            if let k = out.firstIndex(where: { abs($0.coordinate.latitude - c.latitude) < 0.0002 && abs($0.coordinate.longitude - c.longitude) < 0.0002 }) {
                out[k].legIds.append(row.id)
                out[k].label += "·\(i + 1)"
                if !row.status.isTerminal && out[k].status.isTerminal { out[k].status = row.status }
            } else {
                out.append(Pin(coordinate: c, legIds: [row.id], label: "\(i + 1)", name: airline.displayName,
                               street: address.street, status: row.status))
            }
        }
        return out
    }

    /// A place a Form checks, with its circle.
    struct ArrivalPlace: Identifiable {
        var id: Int
        var coordinate: CLLocationCoordinate2D
        var radius: CLLocationDistance
    }

    private var arrivalPlaces: [ArrivalPlace] {
        arrivals.enumerated().compactMap { i, a in
            guard let lat = a.latitude, let lon = a.longitude else { return nil }
            return ArrivalPlace(id: i, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                                radius: CLLocationDistance(a.radiusMeters))
        }
    }

    private func coordinate(_ a: BusinessAddress) -> CLLocationCoordinate2D? {
        if let lat = a.latitude, let lon = a.longitude { return CLLocationCoordinate2D(latitude: lat, longitude: lon) }
        return looked[a.street]
    }

    var body: some View {
        let pins = pins
        VStack(alignment: .leading, spacing: 6) {
            Label("Providers on this journey · tap a pin", systemImage: "map").font(.caption.bold()).foregroundStyle(.secondary)
            if pins.isEmpty && arrivals.isEmpty {
                Text("No provider addresses yet. Addresses come from each airline's business card in the hub.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
            } else {
                Map(position: $camera) {
                    ForEach(pins) { pin in
                        Annotation(pin.name, coordinate: pin.coordinate, anchor: .bottom) {
                            pinView(pin, selected: pin.legIds.contains(selectedId ?? ""))
                                .onTapGesture { withAnimation { selectedId = pin.legIds.first } }
                        }
                    }
                    ForEach(arrivalPlaces) { place in
                        MapCircle(center: place.coordinate, radius: place.radius)
                            .foregroundStyle(AvalonPalette.gold.opacity(0.18))
                            .stroke(AvalonPalette.gold, lineWidth: 1.5)
                        Annotation("Arrive", coordinate: place.coordinate) {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(AvalonPalette.gold)
                        }
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                if let id = selectedId, let pin = pins.first(where: { $0.legIds.contains(id) }) {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.circle.fill").foregroundStyle(color(pin.status))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pin.name).font(.caption.bold())
                            Text(pin.street).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .task(id: journey.id) { await lookUpMissing() }
    }

    private func pinView(_ pin: Pin, selected: Bool) -> some View {
        Text(pin.label)
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(color(pin.status), in: Capsule())
            .overlay(Capsule().stroke(.white, lineWidth: selected ? 3 : 1.5))
            .scaleEffect(selected ? 1.25 : 1)
            .shadow(radius: selected ? 4 : 1)
            .accessibilityLabel("Leg \(pin.label), \(pin.name)")
    }

    private func color(_ status: FlightStatus) -> Color {
        switch status {
        case .landed, .closed: return AvalonPalette.teal
        case .delayed, .holding: return AvalonPalette.red
        case .departed, .inFlight, .boarding: return Color(red: 0.24, green: 0.55, blue: 0.99)
        default: return .gray
        }
    }

    /// Addresses typed without coordinates are found on the device (once per address).
    private func lookUpMissing() async {
        let missing = Set(journey.airlines.compactMap { a -> String? in
            guard let addr = a.address, addr.latitude == nil, looked[addr.street] == nil else { return nil }
            return addr.street
        })
        for street in missing {
            if let found = try? await CLGeocoder().geocodeAddressString(street), let loc = found.first?.location {
                looked[street] = loc.coordinate
            }
        }
    }
}
