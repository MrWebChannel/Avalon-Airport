// Map
// Does: The different pictures of a journey, and the departures board.
// Domain: Journey, BoardingPass
// Interactions: I-19

import SwiftUI
import Model
import Engine
import Visuals

// Build 12: more ways to see a journey than the list of stops. The pictures themselves live in AvalonKit
// (Visuals) so the Apple TV app can use them too; this file turns the flight board into what they need.

/// Which picture of the journey to show.
enum JourneyStyle: String, CaseIterable, Identifiable {
    case stops = "Stops", route = "Route", altitude = "Altitude", orbit = "Orbit"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .stops: return "list.bullet"
        case .route: return "point.topleft.down.to.point.bottomright.curvepath"
        case .altitude: return "chart.xyaxis.line"
        case .orbit: return "circle.circle"
        }
    }
}

extension AppModel {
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
}

/// The picture for one journey in the chosen style (everything except the list of stops).
struct JourneyPictureView: View {
    @Environment(AppModel.self) private var model
    let journeyId: String
    let style: JourneyStyle
    var position: String?

    var body: some View {
        if let journey = model.journeys.first(where: { $0.id == journeyId }) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let position { Text(position).font(.caption.bold()).foregroundStyle(.secondary) }
                    Text(journey.title).font(.title2.bold())
                    Text("\(Int(journey.completion * 100))% of the way to \(journey.destination.title)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                switch style {
                case .route:
                    // Build 24/25: tap a leg and its card (what it delivers, by waypoint) comes up underneath.
                    RouteWithCardsView(journey: journey)
                case .altitude:
                    // Build 20: the instrument panel (complexity, fog, fuel, airspeed, tachometer).
                    AltitudePanelView(journeyId: journeyId, destination: journey.destination.title)
                case .orbit, .stops:
                    EmptyView()  // Orbit spans journeys, so JourneysView shows OrbitScreen instead.
                }
            }
            .padding()
            .padding(.bottom, 30)
        }
    }
}

/// Every leg across all journeys, like an airport departures board.
struct DeparturesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ScrollView {
            DeparturesBoardView(rows: model.departures, compact: sizeClass == .compact)
                .padding()
        }
        .navigationTitle("Departures")
    }
}
