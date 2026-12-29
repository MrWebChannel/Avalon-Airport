// Map
// Does: The Altitude screen: how complex the journey is, its dials, and plain advisories.
// Domain: JourneyInstruments, Advisory, TankBudget
// Interactions: I-19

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
    /// Build 27: rule-based advisories for a journey (see Shared/JourneyAdvisories.swift).
    func advisories(for journeyId: String, instruments: JourneyInstruments? = nil) -> [Advisory] {
        guard let journey = journeys.first(where: { $0.id == journeyId }),
              let inst = instruments ?? self.instruments(for: journeyId) else { return [] }
        return JourneyAdvisor.advisories(journey: journey, instruments: inst,
                                         forms: passport.forms.filter { $0.ref?.journeyId == journeyId })
    }

    /// The dials and flight levels for one journey, worked out from what it already recorded.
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
    @State private var editingTank = false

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
                tankRow
                // Build 27: the briefing under the instruments: advisories, fog and hands, always visible.
                let advisories = model.advisories(for: journeyId, instruments: inst)
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 14) {
                        AdvisoriesPanel(advisories: Array(advisories.prefix(3)))
                        VStack(spacing: 14) { FogPanel(legs: inst.legs); HandsPanel(legs: inst.legs) }
                    }
                } else {
                    AdvisoriesPanel(advisories: Array(advisories.prefix(3)))
                    FogPanel(legs: inst.legs)
                    HandsPanel(legs: inst.legs)
                }
                Text("Altitude: how many hands are on each leg. Fog: what's going wrong. Fuel: schedule buffer left. Airspeed: everyone else's pace. Tachometer: yours. Tank: your own budget, if you set one (display only, on this device). Advisories come from fixed rules on complexity and dates, never from AI.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .sheet(isPresented: $editingTank) {
                if let journey = model.journeys.first(where: { $0.id == journeyId }) { TankEditor(journey: journey) }
            }
        }
    }

    /// Build 33: the Tank dial when the Captain has set a budget; otherwise an offer to set one.
    @ViewBuilder private var tankRow: some View {
        if let budget = model.tank.budget(for: journeyId) {
            Button { editingTank = true } label: {
                DialView(kind: .tank, reading: TankStore.reading(budget))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit your budget")
        } else {
            Button { editingTank = true } label: {
                Label("Add Tank: track your own budget for this journey (display only, stays on this device)",
                      systemImage: "fuelpump")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder private func dials(_ inst: JourneyInstruments) -> some View {
        DialView(kind: .fuel, reading: inst.fuel)
        DialView(kind: .airspeed, reading: inst.airspeed)
        DialView(kind: .tachometer, reading: inst.tachometer)
    }
}

// MARK: - Build 27: the briefing panels

/// A titled panel on the briefing.
private struct BriefingBox<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).font(.caption.bold()).kerning(1).foregroundStyle(.secondary)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The advisories, most pressing first.
struct AdvisoriesPanel: View {
    let advisories: [Advisory]
    var body: some View {
        BriefingBox(title: "FLIGHT ADVISORIES", symbol: "exclamationmark.bubble") {
            if advisories.isEmpty {
                Text("No advisories: nothing complex is due soon and nothing has slipped.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(advisories) { a in
                VStack(alignment: .leading, spacing: 3) {
                    Text(a.rule.rawValue).font(.caption2.bold()).foregroundStyle(AvalonPalette.gold)
                    Text(a.text).font(.callout)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AvalonPalette.navy.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.white)
            }
        }
    }
}

/// Legs where the view ahead is unclear, and why.
struct FogPanel: View {
    let legs: [InstrumentLeg]
    var body: some View {
        let foggy = legs.filter { !$0.fog.isEmpty }
        BriefingBox(title: "FOG · WHAT'S GOING WRONG", symbol: "cloud.fog") {
            if foggy.isEmpty { Text("Clear skies on every leg.").font(.callout).foregroundStyle(.secondary) }
            ForEach(foggy) { leg in
                VStack(alignment: .leading, spacing: 2) {
                    Text(leg.title).font(.callout.bold())
                    ForEach(leg.fog, id: \.self) { Text("· \($0)").font(.caption) }
                }
            }
        }
    }
}

/// Who has to coordinate on each open leg: what its flight level is made of.
struct HandsPanel: View {
    let legs: [InstrumentLeg]
    var body: some View {
        BriefingBox(title: "HANDS ON EACH LEG", symbol: "person.3") {
            ForEach(legs.filter { $0.state != .flown }) { leg in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("FL\(leg.level)").font(.caption.bold().monospacedDigit())
                        .foregroundStyle(FlightLevelColors.color(leg.level))
                        .frame(width: 34, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(leg.title).font(.callout.bold())
                        Text(leg.hands).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
