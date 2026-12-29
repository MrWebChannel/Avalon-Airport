// Map
// Does: Screens for asking a human for permission, and for answering.
// Domain: AuthorityRequest
// Interactions: I-20, I-21

import SwiftUI
import Model
import Engine
import Visuals

// Build 31: authority requests in the app. Initiated → Requested → Granted | Rejected | Expired.
// Only a Captain or Co-Captain answers (the tower enforces it). Shown in Tower → Inbox and on leg cards.

extension AuthorityState {
    var color: Color {
        switch self {
        case .initiated: return .gray
        case .requested: return AvalonPalette.gold
        case .granted: return AvalonPalette.teal
        case .rejected: return AvalonPalette.red
        case .expired: return .orange
        }
    }
    var symbol: String {
        switch self {
        case .initiated: return "pencil.circle"
        case .requested: return "hourglass"
        case .granted: return "checkmark.seal.fill"
        case .rejected: return "xmark.seal.fill"
        case .expired: return "clock.badge.xmark"
        }
    }
}

/// A small label with a request's state, such as Requested or Granted.
struct AuthorityStateChip: View {
    let state: AuthorityState
    var body: some View {
        Label(state.title.uppercased(), systemImage: state.symbol)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(state.color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .overlay(Capsule().stroke(state.color.opacity(0.7), lineWidth: 1))
    }
}

/// One request with what it unlocks, who asked, its deadline, and the actions its state allows.
struct AuthorityRow: View {
    @Environment(AppModel.self) private var model
    let journeyId: String
    let pass: BoardingPass
    let request: AuthorityRequest
    @State private var rejecting = false

    private var tower: FlightTower? { model.towers.first { $0.journey.id == journeyId } }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(pass.code).font(.caption.bold().monospaced())
                Text(request.title).font(.subheadline.bold())
                Spacer(minLength: 6)
                AuthorityStateChip(state: request.state)
            }
            if let prompt = request.prompt, !prompt.isEmpty { Text(prompt).font(.caption) }
            Text(detailLine).font(.caption2).foregroundStyle(.secondary)
            if request.state == .rejected, let reason = request.reason {
                Text("Rejected: \(reason.rawValue)\(request.note.map { " · \($0)" } ?? "")").font(.caption).foregroundStyle(AvalonPalette.red)
            } else if let note = request.note, !note.isEmpty {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            actions
        }
        .sheet(isPresented: $rejecting) {
            RejectAuthorityView(request: request) { reason, note in
                act("Rejected") { try $0.rejectAuthority(request.id, reason: reason, note: note, by: model.actingMemberId) }
            }
        }
    }

    private var detailLine: String {
        var parts = ["Asked by \(request.requestedBy)\(request.requestedByAgent ? " (agent)" : "")",
                     "answered by a human \(request.answerer)"]
        if let unlocks = request.unlocksLine { parts.append("unlocks \(unlocks)") }
        switch request.state {
        case .requested:
            if let e = request.expiresAt { parts.append("expires \(e.formatted(date: .abbreviated, time: .shortened))") }
        case .granted, .rejected:
            if let by = request.answeredBy, let at = request.answeredAt {
                parts.append("\(by), \(at.formatted(date: .abbreviated, time: .shortened))")
            }
        case .expired:
            if let e = request.expiresAt { parts.append("expired \(e.formatted(date: .abbreviated, time: .shortened))") }
        case .initiated:
            parts.append("not sent yet")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var actions: some View {
        switch request.state {
        case .requested:
            HStack {
                Button("Grant") { act("Granted") { try $0.grantAuthority(request.id, by: model.actingMemberId) } }
                    .buttonStyle(.borderedProminent).tint(AvalonPalette.teal)
                Button("Reject", role: .destructive) { rejecting = true }
                    .buttonStyle(.bordered)
            }
            .font(.caption.bold())
        case .initiated:
            HStack {
                Button("Send for an answer") { act("Sent") { try $0.sendAuthority(request.id) } }
                    .buttonStyle(.borderedProminent)
                Button("Discard", role: .destructive) { act(nil) { try $0.discardAuthority(request.id) } }
                    .buttonStyle(.bordered)
            }
            .font(.caption.bold())
        default:
            EmptyView()
        }
    }

    private func act(_ message: String?, _ body: @escaping (FlightTower) throws -> Void) {
        guard let tower else { return }
        model.perform(message, on: tower, body)
    }
}

/// Pick one of the three reasons (they count differently toward Trust) and add an optional note.
struct RejectAuthorityView: View {
    @Environment(\.dismiss) private var dismiss
    let request: AuthorityRequest
    let onReject: (RejectionReason, String?) -> Void
    @State private var reason: RejectionReason = .resourceConflict
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(request.title).font(.headline) }
                Section {
                    Picker("Reason", selection: $reason) {
                        ForEach(RejectionReason.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Text(reason.meaning).font(.caption).foregroundStyle(.secondary)
                } header: { Text("Why") }
                Section("Note (optional)") {
                    TextField("What would make it a yes?", text: $note, axis: .vertical).lineLimit(2...5)
                }
            }
            .navigationTitle("Reject request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Reject", role: .destructive) {
                        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        onReject(reason, trimmed.isEmpty ? nil : trimmed)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Start a request on a leg of the selected journey. It can be kept as Initiated or sent at once.
struct NewAuthorityRequestView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var legId = ""
    @State private var title = ""
    @State private var prompt = ""
    @State private var unlock = true
    @State private var from: MotionState = .authorize
    @State private var to: MotionState = .execute
    @State private var answerer = "Captain"
    @State private var days = AuthorityRequest.defaultDaysToAnswer

    var body: some View {
        NavigationStack {
            Form {
                if let journey = model.journey {
                    Section("Leg") {
                        Picker("Leg", selection: $legId) {
                            ForEach(journey.boardingPasses.filter { !$0.status.isTerminal }) { Text("\($0.code) · \($0.title)").tag($0.id) }
                        }
                    }
                    Section("What needs a yes") {
                        TextField("e.g. Pay the county filing fee", text: $title)
                        TextField("Details (optional)", text: $prompt, axis: .vertical).lineLimit(2...4)
                    }
                    Section("The move it unlocks") {
                        Toggle("Name the move", isOn: $unlock)
                        if unlock {
                            Picker("From", selection: $from) { ForEach(MotionState.allCases, id: \.self) { Text($0.title).tag($0) } }
                            Picker("To", selection: $to) { ForEach(MotionState.allCases, id: \.self) { Text($0.title).tag($0) } }
                        }
                    }
                    Section {
                        TextField("Who answers", text: $answerer)
                        Stepper("Answer within \(days) day\(days == 1 ? "" : "s")", value: $days, in: 1...14)
                    } footer: {
                        Text("Only a human answers: a Captain or Co-Captain. If nobody does by the deadline, the request expires.")
                    }
                }
            }
            .navigationTitle("Request authority")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .bottomBar) {
                    HStack {
                        Button("Keep as initiated") { save(send: false) }
                        Spacer()
                        Button("Send now") { save(send: true) }.bold()
                    }
                    .disabled(legId.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if legId.isEmpty { legId = model.journey?.boardingPasses.first { !$0.status.isTerminal }?.id ?? "" }
            }
        }
    }

    private func save(send: Bool) {
        let who = model.journey?.member(model.actingMemberId)?.displayName ?? "Captain"
        let days = days, legId = legId, title = title, prompt = prompt, answerer = answerer
        let unlocks: (MotionState, MotionState)? = unlock ? (from, to) : nil
        model.perform(send ? "Request sent" : "Request saved") { t in
            let r = try t.initiateAuthority(on: legId, title: title, prompt: prompt.isEmpty ? nil : prompt,
                                            unlocks: unlocks, requestedBy: who,
                                            answerer: answerer.isEmpty ? "Captain" : answerer)
            if send { try t.sendAuthority(r.id, expiresInDays: days) }
        }
        dismiss()
    }
}

/// Tower → Inbox: authority waiting for you, ones not yet sent, and the record.
struct AuthorityInboxSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let journey = model.journey {
            let all = journey.authorityRequests
            let waiting = all.filter { $0.request.state == .requested }
            let drafts = all.filter { $0.request.state == .initiated }
            let done = all.filter { !$0.request.state.isOpen }
                .sorted { ($0.request.answeredAt ?? $0.request.expiresAt ?? .distantPast) > ($1.request.answeredAt ?? $1.request.expiresAt ?? .distantPast) }
            Section {
                if waiting.isEmpty { Text("No authority waiting for you").foregroundStyle(.secondary) }
                ForEach(waiting, id: \.request.id) { AuthorityRow(journeyId: journey.id, pass: $0.boardingPass, request: $0.request) }
            } header: {
                Text("Authority waiting for you")
            } footer: {
                Text("Anyone may ask, person or agent; only a human grants or rejects. Unanswered requests expire at their deadline.")
            }
            if !drafts.isEmpty {
                Section("Initiated, not sent") {
                    ForEach(drafts, id: \.request.id) { AuthorityRow(journeyId: journey.id, pass: $0.boardingPass, request: $0.request) }
                }
            }
            if !done.isEmpty {
                Section("Authority record") {
                    ForEach(done.prefix(20), id: \.request.id) { AuthorityRow(journeyId: journey.id, pass: $0.boardingPass, request: $0.request) }
                }
            }
        }
    }
}
