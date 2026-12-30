// Map
// Does: The Captain reads a flight someone built, then approves it into a hub or rejects it with a reason.
// Domain: FlightDraft, FlightReply, RejectionReason
// Interactions: I-03

import SwiftUI
import Model
import YAML
import Engine

// Build 19: the Captain reviews a flight a Pilot or Brigadier built, then approves it into a hub (the HCS
// hub in the MVP) or rejects it with a reason. Nothing joins a hub without the Captain's yes.


/// The review screen.
struct FlightReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let draft: FlightDraft
    @State private var hubId = ""
    @State private var airportId = ""
    @State private var rejecting = false
    /// Build 30: the reason picked, then a note and the reply file to send back.
    @State private var replyReason: RejectionReason?
    @State private var replyNote = ""
    @State private var replyFile: ShareItem?

    private var hcs: HubFile? { model.hubs.files.first { $0.id == SampleCatalog.hcsIdentity.id } ?? model.hubs.files.first }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.title).font(.title2.bold())
                    NameLine(name: draft.author, text: "Built by \(draft.author) · \(draft.waypoints.count) waypoints · \(draft.actionCount) actions")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if draft.openDetails > 0 {
                    Label("\(draft.openDetails) tile\(draft.openDetails == 1 ? "" : "s") still need details", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if !draft.emptyWaypoints.isEmpty {
                    Label("\(draft.emptyWaypoints.count) waypoint\(draft.emptyWaypoints.count == 1 ? " has" : "s have") no deliverable. Every waypoint must deliver something, so this flight can't be approved; reject it as unclear purpose.",
                          systemImage: "xmark.octagon")
                        .foregroundStyle(.red)
                }
            }
            ForEach(Array(draft.waypoints.enumerated()), id: \.element.id) { i, wp in
                Section(wp.title.isEmpty ? "Waypoint \(i + 1)" : wp.title) {
                    if wp.actions.isEmpty { Text("No deliverable").foregroundStyle(.red) }
                    ForEach(wp.actions) { a in
                        HStack(alignment: .top, spacing: 12) {
                            ActionTile(kind: a.kind, size: 32, needsDetails: a.needsDetails)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.kind.name).font(.subheadline.bold())
                                Text(summary(a)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let file = hcs {
                Section {
                    Picker("Hub", selection: $hubId) {
                        ForEach(file.hubs) { Text($0.name).tag($0.id) }
                    }
                    Picker("Airport", selection: $airportId) {
                        ForEach(file.airports(in: hubId)) { Text($0.name).tag($0.id) }
                    }
                } header: {
                    Text("Approve into \(file.identity.name)")
                } footer: {
                    Text("The flight becomes bookable in this hub, operated by \(draft.author) as a pilot airline. Every tile becomes a deliverable on the flight; a Request authorization tile becomes a request the Captain or Co-Captain answers.")
                }
            }
        }
        .navigationTitle("Review flight")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Later") { dismiss() } }
            ToolbarItem(placement: .bottomBar) {
                HStack {
                    Button("Reject", role: .destructive) { rejecting = true }
                    Spacer()
                    Button {
                        guard let file = hcs else { return }
                        let member = model.actingMemberId
                        let (hub, airport) = (hubId, airportId)
                        model.confirm(.approveFlight(draft, hubId: hub, airportId: airport, by: member)) { proof in
                            do {
                                model.infoMessage = try model.hubs.approve(draft, fileId: file.id, hubId: hub, airportId: airport,
                                                                           by: member, proof: proof, gate: model.human)
                                // Build 30: let the builder know.
                                sendReply(FlightReply(draftId: draft.id, flightTitle: draft.title, decision: .approved,
                                                      answeredBy: captainName, answeredAt: Date()))
                            } catch { model.errorMessage = error.localizedDescription }
                        }
                    } label: { Label("Approve", systemImage: "checkmark.seal.fill").bold() }
                    .disabled(hubId.isEmpty || airportId.isEmpty || !draft.emptyWaypoints.isEmpty)
                }
            }
        }
        .confirmationDialog("Why are you rejecting this flight?", isPresented: $rejecting, titleVisibility: .visible) {
            ForEach(RejectionReason.allCases) { reason in
                Button(reason.rawValue) { replyReason = reason }
            }
        }
        // Build 30: a rejection goes back to the builder with its reason and an optional note.
        .sheet(item: $replyReason) { reason in
            NavigationStack {
                Form {
                    Section {
                        Text(reason.rawValue).font(.headline)
                        Text(reason.meaning).font(.callout).foregroundStyle(.secondary)
                    } header: { Text("Reason") }
                    Section {
                        TextField("What would make it work? (optional)", text: $replyNote, axis: .vertical)
                            .lineLimit(3...6)
                    } header: { Text("Note to \(draft.author)") } footer: {
                        Text("Avalon makes a small reply file; send it to \(draft.author) the way the flight came (Messages, email, AirDrop). Opening it marks their draft so they can fix it and send it again.")
                    }
                }
                .navigationTitle("Reject flight")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Back") { replyReason = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Reject and reply") {
                            let note = replyNote.trimmingCharacters(in: .whitespacesAndNewlines)
                            model.infoMessage = "\(draft.title) rejected: \(reason.rawValue.lowercased())"
                            replyReason = nil
                            sendReply(FlightReply(draftId: draft.id, flightTitle: draft.title, decision: .rejected,
                                                  reason: reason, note: note.isEmpty ? nil : note,
                                                  answeredBy: captainName, answeredAt: Date()))
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $replyFile, onDismiss: { dismiss() }) { item in
            ShareSheetView(url: item.url, note: "Send this reply to \(draft.author) the way the flight came (Messages, email or AirDrop). Opening it marks their draft.")
        }
        .onAppear {
            guard hubId.isEmpty, let file = hcs, let first = file.hubs.first else { return }
            hubId = first.id
            airportId = file.airports(in: first.id).first?.id ?? ""
        }
        .onChange(of: hubId) { _, new in
            if let file = hcs, !file.airports(in: new).contains(where: { $0.id == airportId }) {
                airportId = file.airports(in: new).first?.id ?? ""
            }
        }
    }

    private var captainName: String {
        model.journey?.members.first { $0.role == .captain }?.displayName ?? "Captain"
    }

    /// Writes the reply file and opens the share sheet; closing it closes the review.
    private func sendReply(_ reply: FlightReply) {
        do {
            let safe = draft.title.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
            let url = URL.temporaryDirectory.appending(path: "\(safe.isEmpty ? "flight" : safe)-reply.avreply.yaml")
            try reply.yaml().write(to: url, atomically: true, encoding: .utf8)
            replyFile = ShareItem(url: url)
        } catch {
            model.errorMessage = "Couldn't make the reply file: \(error.localizedDescription)"
            dismiss()
        }
    }

    private func summary(_ a: DraftAction) -> String {
        switch a.kind {
        case .media: return [a.media?.title, a.media?.url, a.media.map { "require: \($0.effectiveRequirement.rawValue)" }].compactMap { $0 }.joined(separator: " · ")
        case .document: return a.documentURL ?? "No link yet"
        case .quiz:
            guard let q = a.quiz else { return "" }
            return "\(q.askCount) of \(q.bank.count) questions · pass \(q.passCount) · \(q.retry == .newQuestions ? "new questions" : "reshuffle") on retry · notify after \(q.notifyAfterFails) fails"
        case .authorize: return "\(a.prompt ?? "") · answered by the \(AuthorityRequest.label(for: a.authorizer ?? "Captain"))"
        case .arrive:
            guard let p = a.arrival else { return "No place yet" }
            return "\(p.address.isEmpty ? "No address yet" : p.address) · within \(p.radiusMeters) m · \(ArrivalSpec.windowLabel(p.windowMinutes)) either side of the appointment"
        default: return a.prompt?.isEmpty == false ? a.prompt! : "No text yet"
        }
    }
}
