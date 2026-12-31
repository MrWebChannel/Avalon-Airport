// Map
// Does: The call button in a Lounge, and what the crew sees in Crew Bay: open calls, whose turn it is, answering.
// Domain: CrewCall, CallAnswer, CallRung, LoungeRoom
// Interactions: I-43, I-44, I-45, I-46, I-47

import SwiftUI
import UserNotifications
import Model
import JetStream

// Build 47: Crew Bay. The rules are in AvalonKit, CrewCalls.swift.

/// Reminders on this device when it is my turn to answer. No names or text on the Lock Screen.
enum CallAlerts {
    /// Asks to send notifications, when a Crew Bay is opened or joined.
    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Reminds me at this moment, or now if it has passed.
    static func schedule(_ callId: String, at date: Date, urgent: Bool) {
        let content = UNMutableNotificationContent()
        content.title = urgent ? "Urgent call from a passenger" : "A passenger is calling the crew"
        content.body = "It's your turn to answer. Open Crew Bay."
        content.sound = .default
        let wait = date.timeIntervalSinceNow
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "crew-call-\(callId)", content: content,
            trigger: wait > 1 ? UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false) : nil))
    }

    /// Someone answered, or it was cancelled.
    static func cancel(_ callId: String) {
        let ids = ["crew-call-\(callId)"]
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// Opens the Crew Bay of one of my Lounges.
struct OpenCrewBayView: View {
    @Environment(JetStream.self) private var jet
    @Environment(\.dismiss) private var dismiss
    let lounges: [LoungeRoom]
    @State private var loungeId = ""
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("For the Lounge", selection: $loungeId) { ForEach(lounges) { Text($0.name).tag($0.id) } }
                        .onChange(of: loungeId) { old, _ in if name.isEmpty || name == suggested(old) { name = suggested(loungeId) } }
                    TextField("Crew Bay name", text: $name)
                } footer: {
                    Text("You are its Captain. Invite the crew by @username and give each a place: Crew, Pilot, Co-Pilot, Co-Captain or Brigadier.")
                }
                Section("When a passenger calls") {
                    ForEach([CrewDuty.crew, .pilot, .coCaptain, .captain], id: \.self) { duty in
                        LabeledContent(duty == .pilot ? "Pilot and Co-Pilot" : duty.title, value: "1 hour")
                    }
                    Text("The call starts at the top and moves down. A step nobody holds is skipped. The Brigadier can take over at any time, with a reason.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Open a Crew Bay")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Open") {
                        if let lounge = lounges.first(where: { $0.id == loungeId }), jet.openCrewBay(name: name, for: lounge) != nil {
                            Task { await jet.check() }   // the passengers' call button appears
                            dismiss()
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || loungeId.isEmpty)
                }
            }
            .onAppear { if loungeId.isEmpty, let first = lounges.first { loungeId = first.id; name = suggested(first.id) } }
        }
    }

    private func suggested(_ id: String) -> String { lounges.first { $0.id == id }.map { "\($0.name) crew" } ?? "" }
}

// MARK: The passenger's side

/// In a Lounge: the call button, or how my call is going.
struct CallCrewBar: View {
    @Environment(JetStream.self) private var jet
    let room: LoungeRoom
    @State private var calling = false

    var body: some View {
        if room.state == .joined, let me = jet.myId, jet.calls.canCall(from: room.id, me: me) || jet.calls.myCall(from: room.id, me: me)?.isOpen == true {
            Group {
                if let call = jet.calls.myCall(from: room.id, me: me), call.isOpen || isRecent(call) {
                    TimelineView(.periodic(from: .now, by: 15)) { context in status(call, now: context.date) }
                } else {
                    Button { calling = true } label: {
                        Label("Call the crew", systemImage: "bell").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .sheet(isPresented: $calling) { CallCrewView(room: room) }
        }
    }

    /// An answer stays on screen for a while; then the button comes back.
    private func isRecent(_ call: CrewCall) -> Bool { call.answer.map { Date().timeIntervalSince($0.at) < 900 } ?? false }

    private func status(_ call: CrewCall, now: Date) -> some View {
        HStack(alignment: .top) {
            switch call.stage(at: now) {
            case .asking(let people, let until, let next):
                VStack(alignment: .leading, spacing: 2) {
                    Label("Calling \(duties(people))", systemImage: "bell.badge").font(.subheadline.bold())
                    Text(next.isEmpty ? "They have until \(until.formatted(date: .omitted, time: .shortened))."
                         : "If nobody answers by \(until.formatted(date: .omitted, time: .shortened)), it goes to \(duties(next)).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { Task { await jet.cancelCall(call) } }.font(.caption).buttonStyle(.bordered)
            case .unanswered:
                VStack(alignment: .leading, spacing: 2) {
                    Label("Nobody has answered yet", systemImage: "bell.slash").font(.subheadline.bold())
                    Text("Everyone was asked and can still answer. You can also write in the Lounge.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { Task { await jet.cancelCall(call) } }.font(.caption).buttonStyle(.bordered)
            case .answered(let answer):
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(answer.name), \(answer.duty.title)", systemImage: "checkmark.circle.fill").font(.subheadline.bold()).foregroundStyle(.green)
                    Text(answer.reply.title).font(.caption)
                }
                Spacer()
                Button("Call again") { calling = true }.font(.caption).buttonStyle(.bordered)
            case .cancelled:
                EmptyView()
            }
        }
        .padding(10)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
    }

    private func duties(_ people: [CallRung]) -> String { CrewWords.duties(people) }
}

/// "the crew", "the pilots" and so on.
enum CrewWords {
    /// The roles of these people, once each.
    static func duties(_ people: [CallRung]) -> String {
        var seen: [CrewDuty] = []
        for p in people where !seen.contains(p.duty) { seen.append(p.duty) }
        return seen.map { "the \($0.title)" }.formatted(.list(type: .and))
    }
}

/// What do you need? Then the call goes out.
struct CallCrewView: View {
    @Environment(JetStream.self) private var jet
    @Environment(\.dismiss) private var dismiss
    let room: LoungeRoom
    @State private var note = ""
    @State private var urgent = false
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What do you need? (optional)", text: $note, axis: .vertical).lineLimit(2...5)
                        .onChange(of: note) { if note.count > CrewCall.maxNote { note = String(note.prefix(CrewCall.maxNote)) } }
                    Toggle("Urgent: ask everyone at once", isOn: $urgent)
                } footer: {
                    Text("The crew sees your name and this note. Crew only see calls while Avalon is open on their device, or by a reminder it set earlier. In an emergency, call your local emergency number first.")
                }
                if let board = jet.calls.board(forLounge: room.id) {
                    Section("Who can answer") {
                        ForEach(board.rungs.sorted { ($0.duty.level ?? 0) > ($1.duty.level ?? 0) }) { person in
                            HStack(spacing: 10) {
                                LoungeAvatar(name: person.name, size: 30)
                                Text(person.name)
                                Spacer()
                                Text(person.duty.title).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Call the crew")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Call") {
                        sending = true
                        Task {
                            if await jet.callCrew(from: room.id, note: note, urgent: urgent) { dismiss() }
                            sending = false
                        }
                    }
                    .bold().disabled(sending)
                }
            }
            .onAppear { jet.sheetOpen = true }
            .onDisappear { jet.sheetOpen = false }
            .alert("Crew", isPresented: Binding(get: { jet.errorMessage != nil }, set: { if !$0 { jet.errorMessage = nil } })) {
                Button("OK") { jet.errorMessage = nil }
            } message: { Text(jet.errorMessage ?? "") }
        }
    }
}

// MARK: The crew's side

/// Under a Crew Bay in the list: how many calls are open.
struct CrewCallsWaiting: View {
    @Environment(JetStream.self) private var jet
    let bayId: String
    var body: some View {
        let open = jet.calls.calls(inBay: bayId).filter(\.isOpen).count
        if open > 0 { Label("\(open) open call\(open == 1 ? "" : "s")", systemImage: "bell.badge").font(.caption.bold()).foregroundStyle(.orange) }
    }
}

/// Open calls at the top of Crew Bay, and the ones someone is handling.
struct CrewBayCallList: View {
    @Environment(JetStream.self) private var jet
    let bayId: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            // Handled calls stay for a day, so the Brigadier can step in.
            let shown = jet.calls.calls(inBay: bayId).filter { $0.isOpen || ($0.cancelledAt == nil && context.date.timeIntervalSince($0.openedAt) < 86_400) }
            VStack(spacing: 8) { ForEach(shown.prefix(3)) { CrewCallCard(call: $0, now: context.date) } }
        }
    }
}

/// One call: who, what, whose turn, and the replies.
struct CrewCallCard: View {
    @Environment(JetStream.self) private var jet
    let call: CrewCall
    let now: Date
    @State private var takingOver = false
    @State private var reason = ""

    private var mine: CallRung? { call.rungs.first { $0.id == jet.myId } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                LoungeAvatar(name: call.callerName, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(call.callerName).font(.subheadline.bold())
                    Text(call.openedAt, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
                }
                if call.urgent { Text("Urgent").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 2).background(.red, in: Capsule()).foregroundStyle(.white) }
                Spacer()
                actions
            }
            if !call.note.isEmpty { Text(call.note).font(.subheadline) }
            Text(state).font(.caption).foregroundStyle(.secondary)
            let missed = call.missed(at: now)
            if !missed.isEmpty { Label("Missed by \(missed.map(\.name).formatted(.list(type: .and)))", systemImage: "clock.badge.exclamationmark").font(.caption).foregroundStyle(.orange) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .overlay { if isMyTurn { RoundedRectangle(cornerRadius: 12).stroke(.orange, lineWidth: 2) } }
        .alert("Take over this call?", isPresented: $takingOver) {
            TextField("Why", text: $reason)
            Button("Take over") { Task { await jet.answer(call, reply: .onIt, reason: reason); reason = "" } }
            Button("Cancel", role: .cancel) { reason = "" }
        } message: { Text("The crew will see your reason. The passenger sees that you answered.") }
    }

    private var isMyTurn: Bool { mine.map { call.isAsking($0.id, at: now) } ?? false }

    @ViewBuilder private var actions: some View {
        if call.isOpen, mine != nil {
            Menu {
                ForEach(CallReply.allCases, id: \.self) { reply in Button(reply.title) { Task { await jet.answer(call, reply: reply) } } }
            } label: { Text("Answer").bold() }
                .buttonStyle(.bordered).tint(isMyTurn ? .orange : nil)
        } else if mine?.duty == .brigadier, let answer = call.answer, answer.personId != jet.myId {
            Button("Take over") { takingOver = true }.buttonStyle(.bordered)
        }
    }

    private var state: String {
        switch call.stage(at: now) {
        case .asking(let people, let until, let next):
            let who = isMyTurn ? "Your turn" : "Asking \(people.map(\.name).formatted(.list(type: .and)))"
            return "\(who) until \(until.formatted(date: .omitted, time: .shortened))" + (next.isEmpty ? "" : ", then \(CrewWords.duties(next))")
        case .unanswered: return "Everyone's hour has passed. Anyone can still answer."
        case .answered(let answer): return "\(answer.name) (\(answer.duty.title)): \(answer.reply.title)" + (answer.reason.map { ". Took over: \($0)" } ?? "")
        case .cancelled: return "Cancelled"
        }
    }
}

/// In Crew Bay's people list: how someone does with calls. A tier, never a score, with the number of calls.
struct CrewRecordLabel: View {
    @Environment(JetStream.self) private var jet
    let personId: String
    var body: some View {
        let record = jet.calls.record(of: personId, at: Date())
        if record.calls > 0 {
            Label("Answering: \(record.tier.title) · \(record.calls) call\(record.calls == 1 ? "" : "s")", systemImage: "bell").font(.caption).foregroundStyle(.secondary)
        }
    }
}
