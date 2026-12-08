import SwiftUI
import Model
import Engine
import Visuals

// Build 12: more ways to see a journey than the list of stops. The pictures themselves live in AvalonKit
// (Visuals) so the Apple TV app can use them too; this file turns the flight board into what they need.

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

extension FlightBoardRow {
    func leg(currentId: String?) -> JourneyLeg {
        let state: JourneyLeg.State
        if status.isTerminal {
            state = .flown
        } else if status == .delayed || status == .holding {
            state = .delayed
        } else if id == currentId {
            state = .current
        } else {
            state = .scheduled
        }
        return JourneyLeg(id: id, code: code, title: title, detail: operatedBy, state: state,
                          holdingParty: holdingParty)
    }

    func departure(journeyTitle: String) -> DepartureRow {
        let tone: DepartureRow.Tone
        let label: String
        switch status {
        case .landed, .closed: tone = .landed; label = "LANDED"
        case .cancelled: tone = .landed; label = "CANCELLED"
        case .delayed, .holding: tone = .delayed; label = status == .holding ? "HOLDING" : "DELAYED"
        case .boarding: tone = .boarding; label = "BOARDING"
        case .departed, .inFlight: tone = .onTime; label = "IN FLIGHT"
        case .proposed, .scheduled: tone = .scheduled; label = "SCHEDULED"
        }
        let time = eta.map { departureTime.string(from: $0).uppercased() } ?? "--"
        return DepartureRow(id: id, time: time, code: code, leg: title, airline: operatedBy,
                            journey: journeyTitle, status: label, tone: tone,
                            bottleneck: tone == .delayed ? holdingParty : nil)
    }
}

let departureTime: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "MMM d"
    return f
}()

extension AppModel {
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
                    RouteMapView(legs: model.legs(for: journeyId), destination: journey.destination.title)
                        .frame(minHeight: 320)
                case .altitude:
                    AltitudeProfileView(legs: model.legs(for: journeyId), destination: journey.destination.title)
                        .frame(minHeight: 320)
                        .padding()
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20))
                case .orbit:
                    ContentUnavailableView("Orbit arrives in Build 13", systemImage: "circle.circle",
                                           description: Text("Each waiting action placed on the BTS3 ring of who has to act next."))
                case .stops:
                    EmptyView()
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
