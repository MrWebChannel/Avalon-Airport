import SwiftUI
import UniformTypeIdentifiers
import Model
import YAML
import Engine
import JetStream
import Passport

// MARK: - Passport tab: Forms, Stamps, Badges, Credentials, Manifest

/// Verification of actions completed in journeys. Atlas (in the Tower) is the history of journeys;
/// the Passport is proof of the actions inside them.
struct PassportView: View {
    @Environment(AppModel.self) private var model
    @State private var addingLink = false
    @State private var verifying = false

    var body: some View {
        let passport = model.passport
        List {
            Section {
                HStack(spacing: 0) {
                    PassportCount(value: passport.pendingForms.count, label: "Forms", symbol: "checklist")
                    PassportCount(value: passport.stamps.count, label: "Stamps", symbol: "seal")
                    PassportCount(value: passport.badges.count, label: "Badges", symbol: "rosette")
                    PassportCount(value: passport.credentials.count, label: "Credentials", symbol: "graduationcap")
                    PassportCount(value: passport.manifest.count, label: "Manifest", symbol: "link")
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 4, bottom: 10, trailing: 4))
            } footer: {
                Text("Your Passport stays on this iPhone. Nothing in it is sent through Jet-Stream.")
            }

            Section {
                Button { verifying = true } label: { Label("Verify an action", systemImage: "checkmark.seal") }
            } footer: {
                Text("Say you completed something, such as attending a call. Only your yes creates a stamp.")
            }

            Section("Forms") {
                if passport.pendingForms.isEmpty {
                    Text("When an engine needs you to confirm something you did, such as attending a call, a form appears here.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(passport.pendingForms) { form in
                    Button { model.presentedFormId = form.id } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Label(form.title, systemImage: "checklist").font(.headline)
                            Text(form.prompt).font(.subheadline).foregroundStyle(.primary)
                            if let ref = form.ref { Text(ref.label).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }

            Section("Stamps") {
                if passport.stamps.isEmpty {
                    Text("Each finished action gets a stamp with the date and time.").font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(passport.stamps.reversed()) { stamp in
                    StampRow(stamp: stamp, links: passport.links(attachedTo: stamp.id))
                }
                if !passport.stamps.isEmpty {
                    let broken = passport.verifyStamps()
                    Label(broken == nil ? "Stamp trail intact" : "Stamp trail broken at \(broken!)",
                          systemImage: broken == nil ? "lock.shield" : "exclamationmark.octagon")
                        .font(.caption)
                        .foregroundStyle(broken == nil ? Color.green : Color.red)
                }
            }

            Section("Badges") {
                if passport.badges.isEmpty {
                    Text("Badges collect completed actions. Engines award them when the right stamps are in.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(passport.badges) { badge in
                    VStack(alignment: .leading, spacing: 3) {
                        Label(badge.title, systemImage: "rosette").font(.headline).foregroundStyle(.yellow)
                        if let summary = badge.summary { Text(summary).font(.subheadline) }
                        Text("Earned \(shortDate.string(from: badge.awardedAt)) · \(badge.stampIds.count) stamps")
                            .font(.caption).foregroundStyle(.secondary)
                        LinkList(links: passport.links(attachedTo: badge.id))
                    }
                }
            }

            Section("Credentials") {
                if passport.credentials.isEmpty {
                    Text("Credentials are levels reached by completing badges.").font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(passport.credentials) { credential in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(credential.title, systemImage: "graduationcap").font(.headline)
                            Spacer()
                            Text(credential.levelTitle).font(.subheadline.bold()).foregroundStyle(.tint)
                        }
                        ProgressView(value: Double(credential.level), total: Double(max(credential.maxLevel, 1)))
                        Text("Level \(credential.level) of \(credential.maxLevel) · \(credential.badgeIds.count) badges")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                if passport.manifest.isEmpty {
                    Text("Link recordings, certificates or notes. Files stay on this iPhone or where you keep them; the Manifest only links to them.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(passport.manifest) { link in
                    ManifestLinkRow(link: link)
                        .swipeActions {
                            Button("Remove", role: .destructive) { model.removeManifestLink(link) }
                        }
                }
                Button { addingLink = true } label: { Label("Add a link or file", systemImage: "plus") }
            } header: {
                Text("Manifest")
            }
        }
        .navigationTitle("Passport")
        .sheet(isPresented: $addingLink) { AddManifestLinkView() }
        .sheet(isPresented: $verifying) { VerifyActionView(journeyId: model.journey?.id) }
    }
}

private struct PassportCount: View {
    let value: Int
    let label: String
    let symbol: String

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.footnote).foregroundStyle(.tint)
            Text("\(value)").font(.headline.monospacedDigit())
            Text(label).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StampRow: View {
    let stamp: PassportStamp
    let links: [ManifestLink]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label(stamp.title, systemImage: "seal.fill").font(.subheadline.bold())
                Spacer()
                Text(stamp.id).font(.caption2.monospaced()).foregroundStyle(.tertiary)
            }
            Text(stamp.at.formatted(date: .abbreviated, time: .shortened)).font(.caption)
            if let ref = stamp.ref { Text(ref.label).font(.caption).foregroundStyle(.secondary) }
            Text(stamp.source == .person ? "Verified by you" : "Placed by an engine (before build 9)")
                .font(.caption2).foregroundStyle(.secondary)
            if let note = stamp.note { Text(note).font(.caption).italic() }
            LinkList(links: links)
        }
    }
}

private struct LinkList: View {
    let links: [ManifestLink]
    var body: some View {
        ForEach(links) { link in ManifestLinkRow(link: link).font(.caption) }
    }
}

extension ManifestVisibility {
    var symbol: String {
        switch self {
        case .personal: return "lock"
        case .shared: return "person.2"
        case .public: return "globe"
        }
    }
}

private struct ManifestLinkRow: View {
    @Environment(AppModel.self) private var model
    let link: ManifestLink

    var body: some View {
        HStack {
            Image(systemName: link.isLocalFile ? "doc" : "link").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                if let url = model.openURL(for: link) {
                    if link.isLocalFile {
                        ShareLink(item: url) { Text(link.title) }
                    } else {
                        Link(link.title, destination: url)
                    }
                } else {
                    Text(link.title)
                }
                Label(link.visibility.label, systemImage: link.visibility.symbol)
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Add to the Manifest

struct AddManifestLinkView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var url = "https://"
    @State private var visibility: ManifestVisibility = .personal
    @State private var attachedTo = ""
    @State private var pickingFile = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Link") {
                    TextField("Title", text: $title)
                    TextField("https://", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Picker("Who can see it", selection: $visibility) {
                        ForEach(ManifestVisibility.allCases, id: \.self) { v in
                            Label(v.label, systemImage: v.symbol).tag(v)
                        }
                    }
                    Picker("Belongs to", selection: $attachedTo) {
                        Text("Nothing in particular").tag("")
                        ForEach(model.passport.stamps.reversed()) { s in Text("Stamp: \(s.title)").tag(s.id) }
                        ForEach(model.passport.badges) { b in Text("Badge: \(b.title)").tag(b.id) }
                    }
                } footer: {
                    Text("Personal: only you. Privately shared: people you give the link to. Public: anyone. A file on this iPhone can be personal or privately shared.")
                }
                Section {
                    Button {
                        pickingFile = true
                    } label: {
                        Label("Choose a file on this iPhone instead", systemImage: "doc.badge.plus")
                    }
                }
            }
            .navigationTitle("Add to Manifest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if model.addManifestLink(title: title, url: url, visibility: visibility,
                                                 attachedTo: attachedTo.isEmpty ? nil : attachedTo) { dismiss() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || url.count <= "https://".count)
                }
            }
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.item]) { result in
                guard case .success(let file) = result else { return }
                let fileVisibility: ManifestVisibility = visibility == .public ? .shared : visibility
                if model.addManifestFile(from: file, title: title, visibility: fileVisibility,
                                         attachedTo: attachedTo.isEmpty ? nil : attachedTo) { dismiss() }
            }
        }
    }
}

// MARK: - Form pop-up (one-step verification)

struct FormSheetID: Identifiable, Hashable { let id: String }

struct PassportFormSheet: View {
    @Environment(AppModel.self) private var model
    let formId: String
    @State private var note = ""
    @State private var opened = false
    @State private var played = false
    @State private var answers: [String: String] = [:]

    var body: some View {
        NavigationStack {
            if let form = model.passport.form(formId) {
                let ready = form.ready(opened: opened, played: played, answers: answers)
                ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Label("Passport", systemImage: "person.text.rectangle")
                        .font(.caption.bold()).foregroundStyle(.secondary)
                    Text(form.prompt).font(.title2.bold())
                    if let ref = form.ref {
                        Label(ref.label, systemImage: "airplane").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let media = form.media {
                        FormMediaButton(media: media, opened: $opened, played: $played)
                    }
                    if let questions = form.questions, !questions.isEmpty {
                        FormQuestionsView(questions: questions, answers: $answers)
                    }
                    TextField("Note (optional)", text: $note, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    Text("Saying yes places a stamp with today's date and time: \(form.stampTitle).")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        model.verifyForm(form.id, note: note, answers: answers)
                    } label: {
                        Label("Yes, I did this", systemImage: "checkmark.seal.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!ready)
                    if !ready {
                        Text("Finish the steps above to sign.").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("It didn't happen", role: .destructive) { model.declineForm(form.id, note: note) }
                        Spacer()
                        Button("Later") { model.postponeForm() }
                    }
                }
                .padding()
                }
                .navigationTitle(form.title)
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView("Form answered", systemImage: "checkmark.seal")
            }
        }
        .presentationDetents([.medium, .large])
    }
}
