import SwiftUI
import Model
import Engine
import Visuals

// Build 20: computing the journey instruments from data the journey already records (no status reports).
// MVP measures, kept simple and explainable:
//  Altitude  = distinct parties on the leg (airline, assigned crew, an outside provider, you) + open deliverables.
//  Fog       = ETA slipped (rescheduled), delayed or holding, a failed or locked quiz on the leg.
//  Fuel      = planned journey length minus the slip of the projected landing ("4 of 16 days").
//  Airspeed  = how long the current waits on others (Middle and Outer rings) have been waiting, on average.
//  Tachometer= the Captain's average response to Passport Forms on this journey (answered, plus any still open).

extension AppModel {
    func instruments(for journeyId: String, now: Date = Date()) -> JourneyInstruments? {
        guard let journey = journeys.first(where: { $0.id == journeyId }) else { return nil }
        return JourneyInstruments.make(journey: journey,
                                       forms: passport.forms.filter { $0.ref?.journeyId == journeyId }, now: now)
    }
}

/// The Altitude view: complexity chart with fog, and the three dials.
struct AltitudePanelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let journeyId: String
    let destination: String

    var body: some View {
        if let inst = model.instruments(for: journeyId) {
            VStack(spacing: 16) {
                ComplexityChartView(legs: inst.legs, destination: destination)
                    .frame(minHeight: 360)
                    .padding(12)
                    .background(AvalonPalette.navy, in: RoundedRectangle(cornerRadius: 20))
                    .foregroundStyle(.white)
                if sizeClass == .regular {
                    HStack(spacing: 14) { dials(inst) }
                } else {
                    VStack(spacing: 10) { dials(inst) }
                }
                Text("Altitude: how many hands are on each leg. Fog: what's going wrong (tap it). Fuel: schedule buffer left. Airspeed: everyone else's pace. Tachometer: yours.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func dials(_ inst: JourneyInstruments) -> some View {
        DialView(kind: .fuel, reading: inst.fuel)
        DialView(kind: .airspeed, reading: inst.airspeed)
        DialView(kind: .tachometer, reading: inst.tachometer)
    }
}
