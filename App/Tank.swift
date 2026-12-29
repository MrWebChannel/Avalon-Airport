// Map
// Does: Tank: the Captain's private budget for a journey. Never shared or sent.
// Domain: TankBudget
// Interactions: I-19

import SwiftUI
import Model
import Visuals

// Build 33: Tank, the Captain's own budget for a journey. Display only: Avalon doesn't pay anyone, give
// financial advice, or send these numbers anywhere. They are kept in a file on this device, outside the
// journey, so they never travel in a .avj snapshot, Jet-Stream package, Watch snapshot or widget.

/// What the Captain plans to spend on one journey, and has spent.
struct TankBudget: Codable, Hashable {
    var journeyId: String
    var total: Double
    var currencyCode: String
    /// Spent so far, per leg (boarding pass id).
    var spent: [String: Double] = [:]

    var spentTotal: Double { spent.values.reduce(0, +) }
    var left: Double { total - spentTotal }
    var fraction: Double { total > 0 ? max(min(left / total, 1), 0) : 0 }
}

/// Keeps the budgets in a file on this device.
@Observable
final class TankStore {
    private(set) var budgets: [String: TankBudget] = [:]
    private let url = URL.documentsDirectory.appending(path: "avalon-tank.json")

    init() {
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([String: TankBudget].self, from: data) {
            budgets = saved
        }
    }

    /// One journey's budget.
    func budget(for journeyId: String) -> TankBudget? { budgets[journeyId] }

    /// Saves a budget.
    func save(_ budget: TankBudget) {
        budgets[budget.journeyId] = budget
        persist()
    }

    /// Deletes a budget.
    func remove(_ journeyId: String) {
        budgets[journeyId] = nil
        persist()
    }

    private func persist() {
        // Complete file protection: readable only while the device is unlocked.
        if let data = try? JSONEncoder().encode(budgets) { try? data.write(to: url, options: [.atomic, .completeFileProtection]) }
    }

    /// The Tank dial's reading.
    static func reading(_ b: TankBudget) -> DialReading {
        let f = FloatingPointFormatStyle<Double>.Currency(code: b.currencyCode).precision(.fractionLength(0))
        return DialReading(fraction: b.fraction,
                           value: "\(b.left.formatted(f)) left",
                           detail: "\(b.spentTotal.formatted(f)) spent of \(b.total.formatted(f)) · on this device only")
    }
}

/// Set the budget and what's been spent on each leg. Nothing here is shared.
struct TankEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let journey: Journey
    @State private var total: Double = 0
    @State private var spent: [String: Double] = [:]
    @State private var confirmRemove = false
    private var currency: String { Locale.current.currency?.identifier ?? "USD" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Budget", value: $total, format: .currency(code: currency))
                        .keyboardType(.decimalPad)
                } header: {
                    Text("Your budget for \(journey.title)")
                } footer: {
                    Text("Display only. Avalon doesn't pay anyone, give financial advice, or share these numbers: they stay in a file on this device, never in what providers, the Watch or widgets see.")
                }
                Section("Spent so far, per leg") {
                    ForEach(journey.boardingPasses.filter { $0.status != .cancelled }) { bp in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(bp.title).font(.subheadline)
                                Text(bp.code).font(.caption2.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            TextField("0", value: Binding(get: { spent[bp.id] ?? 0 }, set: { spent[bp.id] = $0 }),
                                      format: .currency(code: currency))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 140)
                        }
                    }
                }
                if model.tank.budget(for: journey.id) != nil {
                    Section {
                        Button("Remove Tank from this journey", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .navigationTitle("Tank")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.tank.save(TankBudget(journeyId: journey.id, total: max(total, 0), currencyCode: currency,
                                                   spent: spent.filter { $0.value > 0 }))
                        dismiss()
                    }
                    .disabled(total <= 0)
                }
            }
            .confirmationDialog("Remove Tank?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove the budget and amounts", role: .destructive) {
                    model.tank.remove(journey.id)
                    dismiss()
                }
            } message: {
                Text("This deletes the budget and spent amounts for this journey from this device.")
            }
            .onAppear {
                if let b = model.tank.budget(for: journey.id) { total = b.total; spent = b.spent }
            }
        }
    }
}
