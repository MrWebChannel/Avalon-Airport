// Map
// Does: The Orbit screen: every waiting action, on the ring of whoever must act next.
// Domain: WaitingAction, BTS3Ring
// Interactions: I-19

import SwiftUI
import Model
import Visuals

// Build 14: the Orbit view (BTS3). Pick All journeys, the ones you choose, or One; see which ring holds
// most of the waiting, and tap a dot for who has to act.

/// Which journeys to show: all, some or one.
enum OrbitScope: String, CaseIterable, Identifiable {
    case all = "All", chosen = "Chosen", one = "One"
    var id: String { rawValue }
}

/// The screen.
struct OrbitScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var scope: OrbitScope = .all
    @State private var chosen: Set<String> = []
    @State private var selectedId: String?

    private func letter(_ index: Int) -> String { OrbitEntry.letter(index) }

    private var visibleJourneyIds: Set<String> {
        let all = model.journeys.map(\.id)
        switch scope {
        case .all: return Set(all)
        case .chosen: return chosen.isEmpty ? Set(all) : chosen
        case .one: return Set([model.journey?.id ?? all.first].compactMap { $0 })
        }
    }

    private var entries: [OrbitEntry] { OrbitEntry.make(journeys: model.journeys, visible: visibleJourneyIds) }

    var body: some View {
        let entries = entries
        let captain = model.journey?.members.first { $0.role == .captain }?.displayName ?? "You"
        Group {
            if model.journeys.isEmpty {
                NoJourneyView()
            } else if sizeClass == .regular {
                HStack(alignment: .top, spacing: 20) {
                    orbit(entries, captain: captain)
                    ScrollView { panel(entries).frame(width: 340) }
                }
                .padding()
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        orbit(entries, captain: captain).frame(height: 360)
                        panel(entries)
                    }
                    .padding()
                }
            }
        }
    }

    private func orbit(_ entries: [OrbitEntry], captain: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            OrbitView(dots: entries.map(\.dot), captain: captain, selectedId: selectedId) { id in
                selectedId = (selectedId == id) ? nil : id
            }
            .padding(8)
            if let id = selectedId, let entry = entries.first(where: { $0.id == id }) {
                card(entry)
                    .padding(12)
            }
        }
        .frame(maxWidth: .infinity)
        .instrumentPanel()
    }

    private func card(_ entry: OrbitEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(entry.dot.label) · \(entry.journeyTitle) · \(entry.action.ring.title)")
                .font(.caption.bold())
                .foregroundStyle(OrbitColors.ring(entry.action.ring))
            Text(entry.action.title).font(.headline)
            NameLine(name: entry.action.who, text: "Waiting on \(entry.action.who)").font(.subheadline)
            Text(entry.action.waitingLine).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: 300, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func panel(_ entries: [OrbitEntry]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Show", selection: $scope) {
                ForEach(OrbitScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if scope == .chosen {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(model.journeys.enumerated()), id: \.element.id) { index, journey in
                        Button {
                            if chosen.contains(journey.id) { chosen.remove(journey.id) } else { chosen.insert(journey.id) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: chosen.contains(journey.id) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(OrbitColors.journey(index))
                                Text("\(letter(index)) · \(journey.title)").lineLimit(1)
                                Spacer()
                                Text("\(journey.waitingActions().count) waiting").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if chosen.isEmpty {
                        Text("Nothing ticked yet, so all journeys show.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else if scope == .one, let journey = model.journey {
                Text("Showing \(journey.title). Swipe journeys in another view to change it.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            bottlenecks(entries)

            VStack(alignment: .leading, spacing: 8) {
                Text("Waiting now").font(.caption.bold()).textCase(.uppercase).foregroundStyle(.secondary)
                ForEach(BTS3Ring.allCases.reversed(), id: \.self) { ring in
                    ForEach(entries.filter { $0.action.ring == ring }) { entry in
                        Button { selectedId = entry.id } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(entry.dot.label)
                                    .font(.caption2.bold()).foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(OrbitColors.journey(entry.dot.journeyIndex), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.action.title).font(.subheadline.bold())
                                    NameLine(name: entry.action.who, text: "\(entry.action.who) · \(ring.title)", size: 20).font(.caption)
                                        .foregroundStyle(OrbitColors.ring(ring))
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if entries.isEmpty {
                    Text("Nothing is waiting. Every open leg is still ahead.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func bottlenecks(_ entries: [OrbitEntry]) -> some View {
        let counts = Dictionary(grouping: entries, by: { $0.action.ring }).mapValues(\.count)
        let top = counts.values.max() ?? 0
        let busiest = BTS3Ring.allCases.first { (counts[$0] ?? 0) == top && top > 0 }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Waiting by ring · \(entries.count)").font(.caption.bold()).textCase(.uppercase).foregroundStyle(.secondary)
            ForEach(BTS3Ring.allCases.reversed(), id: \.self) { ring in
                let n = counts[ring] ?? 0
                HStack(spacing: 10) {
                    Text(ring.title).font(.caption.bold()).foregroundStyle(OrbitColors.ring(ring))
                        .frame(width: 150, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Color.secondary.opacity(0.2))
                            .overlay(alignment: .leading) {
                                Capsule().fill(OrbitColors.ring(ring))
                                    .frame(width: top == 0 ? 0 : g.size.width * CGFloat(n) / CGFloat(top))
                            }
                    }
                    .frame(height: 10)
                    Text("\(n)").font(.caption.bold()).frame(width: 24, alignment: .trailing)
                }
            }
            if let busiest {
                Text(busiest.callout).font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(OrbitColors.ring(busiest).opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}
