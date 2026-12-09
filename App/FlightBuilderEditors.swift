import SwiftUI
import Model

// Build 16: tap a placed tile to fill in its details. The only typing in the Flight Builder happens here.

struct ActionEditor: View {
    @Binding var action: DraftAction
    /// Removes this action from its waypoint (build 21).
    var onRemove: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            switch action.kind {
            case .ask:
                Section("Question to ask") { TextField("e.g. What outcome matters most to you?", text: text(\.prompt), axis: .vertical) }
            case .answers:
                Section("Answers to collect") { TextField("e.g. Your top three goals for this quarter", text: text(\.prompt), axis: .vertical) }
            case .verify:
                Section("Stamp") { TextField("e.g. Attended the coaching call", text: text(\.prompt)) }
                Section { Text("The traveler confirms they did this; their yes places the Stamp.").font(.footnote).foregroundStyle(.secondary) }
            case .document:
                Section("Document link") {
                    TextField("https://", text: text(\.documentURL)).keyboardType(.URL).textInputAutocapitalization(.never)
                }
                Section { Text("Linked, never sent through Jet-Stream.").font(.footnote).foregroundStyle(.secondary) }
            case .media:
                mediaSection
            case .authorize:
                Section("What is being authorized") { TextField("Approve the next step", text: text(\.prompt)) }
                Section("Who must answer") {
                    Picker("Answered by", selection: Binding(get: { action.authorizer ?? "Captain" }, set: { action.authorizer = $0 })) {
                        ForEach(["Captain", "Co-Captain"], id: \.self) { Text($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Anyone verified may ask; only a human grants or rejects.").font(.footnote).foregroundStyle(.secondary)
                }
            case .quiz:
                QuizEditor(quiz: Binding(get: { action.quiz ?? QuizSpec() }, set: { action.quiz = $0 }))
            }
            if let onRemove {
                Section {
                    Button(role: .destructive) {
                        onRemove()
                        dismiss()
                    } label: {
                        Label("Remove from waypoint", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle(action.kind.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func text(_ key: WritableKeyPath<DraftAction, String?>) -> Binding<String> {
        Binding(get: { action[keyPath: key] ?? "" }, set: { action[keyPath: key] = $0 })
    }

    @ViewBuilder private var mediaSection: some View {
        let media = Binding(get: { action.media ?? FormMedia(type: .video, url: "https://") }, set: { action.media = $0 })
        Section("Media") {
            Picker("Type", selection: media.type) {
                ForEach(FormMediaType.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            TextField("https://", text: media.url).keyboardType(.URL).textInputAutocapitalization(.never)
            TextField("Title (optional)", text: Binding(get: { media.wrappedValue.title ?? "" },
                                                        set: { media.wrappedValue.title = $0.isEmpty ? nil : $0 }))
        }
        Section {
            Picker("Before answering", selection: media.require) {
                Text("Optional").tag(MediaRequirement.none)
                Text("Opened").tag(MediaRequirement.opened)
                Text("Played to the end").tag(MediaRequirement.played)
            }
            if let warning = media.wrappedValue.warning {
                Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
            }
        } footer: {
            Text("\"Played to the end\" works for audio and video files Apple's player can play (mp4, m4a, mp3, m3u8...). Other links count once opened.")
        }
    }
}

struct QuizEditor: View {
    @Binding var quiz: QuizSpec

    var body: some View {
        Section {
            Stepper("Ask per attempt: \(quiz.askCount)", value: $quiz.askCount, in: 1...max(quiz.bank.count, 1))
            Stepper("Pass mark: \(quiz.passCount) of \(quiz.askCount)", value: $quiz.passCount, in: 1...max(quiz.askCount, 1))
            Picker("On retry", selection: $quiz.retry) {
                Text("New questions").tag(QuizRetry.newQuestions)
                Text("Reshuffle").tag(QuizRetry.reshuffle)
            }
            .pickerStyle(.segmented)
            Stepper("Notify the pilot after \(quiz.notifyAfterFails) fails", value: $quiz.notifyAfterFails, in: 1...10)
        } header: {
            Text("Rules")
        } footer: {
            Text("A fail blocks the flight. After the set number of fails the pilot can reset attempts, edit the quiz, or ask the Captain to grant \"mark passed\". The answer key stays in the Engine; travelers never see it.")
        }
        .onChange(of: quiz.bank.count) { _, count in
            quiz.askCount = min(quiz.askCount, max(count, 1))
            quiz.passCount = min(quiz.passCount, quiz.askCount)
        }
        .onChange(of: quiz.askCount) { _, ask in quiz.passCount = min(quiz.passCount, ask) }

        Section("Question bank · \(quiz.bank.count)") {
            ForEach($quiz.bank) { $q in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Question", text: $q.ask, axis: .vertical).font(.headline)
                    ForEach(q.choices.indices, id: \.self) { i in
                        HStack {
                            Button { q.correct = i } label: {
                                Image(systemName: q.correct == i ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(q.correct == i ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            TextField("Choice \(i + 1)", text: $q.choices[i])
                        }
                    }
                    Button("Add a choice") { q.choices.append("") }.font(.caption)
                }
                .padding(.vertical, 4)
            }
            .onDelete { quiz.bank.remove(atOffsets: $0) }
            Button { quiz.bank.append(QuizQuestion()) } label: { Label("Add a question", systemImage: "plus") }
        }
    }
}
