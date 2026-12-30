// Map
// Does: "I did this": the person records something they completed without being asked.
// Domain: PassportStamp
// Interactions: I-15

import SwiftUI
import Model
import YAML
import Engine
import JetStream
import Passport

// MARK: - Verify an action: the person says "I did this" (no engine asking)

/// One screen: what you completed, when, an optional note, and an optional link to a photo or video in
/// your own cloud. "Yes, I did this" places a timed stamp. Picking a known action counts toward badges;
/// Other is recorded but counts toward nothing until an engine recognizes it.
struct VerifyActionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State var journeyId: String?
    @State var boardingPassId: String?
    @State private var choice = VerifyActionView.other
    @State private var otherTitle = ""
    @State private var happenedAt = Date()
    @State private var note = ""
    @State private var linkTitle = ""
    @State private var linkURL = ""
    @State private var visibility: ManifestVisibility = .personal

    static let other = "__other__"

    init(journeyId: String? = nil, boardingPassId: String? = nil) {
        _journeyId = State(initialValue: journeyId)
        _boardingPassId = State(initialValue: boardingPassId)
    }

    private var journey: Journey? { model.journeys.first { $0.id == journeyId } }
    private var boardingPass: BoardingPass? { boardingPassId.flatMap { journey?.boardingPass($0) } }
    private var actions: [KnownAction] {
        guard let bp = boardingPass else { return [] }
        let done = Set(model.passport.stamps.filter { $0.ref?.boardingPassId == bp.id && $0.ref?.journeyId == journeyId }.map(\.ruleId))
        return EngineRunner.knownActions(for: bp, engines: model.knownEngines).filter { !done.contains($0.stampId) }
    }
    private var chosen: KnownAction? { actions.first { $0.stampId == choice } }
    private var canSave: Bool { chosen != nil || !otherTitle.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                if !model.journeys.isEmpty {
                    Section("Where") {
                        Picker("Journey", selection: $journeyId) {
                            Text("Not part of a journey").tag(String?.none)
                            ForEach(model.journeys) { j in Text(j.title).tag(Optional(j.id)) }
                        }
                        if let journey {
                            Picker("Flight", selection: $boardingPassId) {
                                Text("The journey as a whole").tag(String?.none)
                                ForEach(journey.boardingPasses) { bp in Text("\(bp.code) \(bp.title)").tag(Optional(bp.id)) }
                            }
                        }
                    }
                }
                Section {
                    Picker("What did you complete?", selection: $choice) {
                        ForEach(actions) { a in Text(a.title).tag(a.stampId) }
                        Text("Other").tag(Self.other)
                    }
                    if chosen == nil {
                        TextField("Describe it, e.g. Attended the kickoff call", text: $otherTitle)
                    }
                } footer: {
                    Text(chosen != nil ? "This action counts toward badges, and the stamp says you reported it yourself. Approvals, quizzes and arrivals aren't listed: those need the real thing." : "Other actions are recorded with the time but count toward nothing yet.")
                }
                Section {
                    DatePicker("When", selection: $happenedAt, in: ...Date())
                    TextField("Note (optional)", text: $note, axis: .vertical)
                }
                Section {
                    TextField("Link title (optional)", text: $linkTitle)
                    TextField("https:// photo or video link (optional)", text: $linkURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Picker("Who can see it", selection: $visibility) {
                        ForEach(ManifestVisibility.allCases, id: \.self) { v in Label(v.label, systemImage: v.symbol).tag(v) }
                    }
                } header: {
                    Text("Photo or video")
                } footer: {
                    Text("Keep media where it lives (Instagram, Google Photos, Amazon Photos). The Passport only links to it.")
                }
                Section {
                    Button {
                        if model.verifyAction(chosen, otherTitle: otherTitle, journeyId: journeyId, boardingPassId: boardingPassId,
                                              happenedAt: happenedAt, note: note, linkTitle: linkTitle, linkURL: linkURL,
                                              linkVisibility: visibility) {
                            dismiss()
                        }
                    } label: {
                        Label("Yes, I did this", systemImage: "checkmark.seal.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
                }
            }
            .navigationTitle("Verify an action")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { if let first = actions.first { choice = first.stampId } }
            .onChange(of: boardingPassId) { choice = actions.first?.stampId ?? Self.other }
            .onChange(of: journeyId) { boardingPassId = nil }
        }
    }
}
