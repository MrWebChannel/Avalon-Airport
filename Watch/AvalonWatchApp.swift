// Map
// Does: The Apple Watch app: next legs, waiting actions, and saying yes to a Form.
// Domain: WatchSnapshot, WatchSignature
// Interactions: I-34

import SwiftUI
import AVFoundation
import AVKit
import Model
import Visuals

// Build 23: the Apple Watch app. Views and signs only: no Engines, no YAML, no Jet-Stream (see "Device
// roles" in spec/domain-model.md). It reads a WatchSnapshot from the iPhone; until the watch app is paired
// with the iPhone app it shows WatchSnapshot.sample. A yes given here is kept as a WatchSignature, to be
// sent to the iPhone, which records the Stamp.
//
// Four pages, turned with the Digital Crown: Next legs · Sign · Orbit · Your actions.

/// Where the watch app starts.
@main
struct AvalonWatchApp: App {
    @State private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
        }
    }
}

/// What the watch shows, and the Forms answered on it.
@Observable
final class WatchStore {
    private(set) var snapshot: WatchSnapshot
    private(set) var signatures: [WatchSignature] = []
    private let key = "avalon.watch.signatures"

    init() {
        snapshot = .sample()
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([WatchSignature].self, from: data) {
            signatures = saved
        }
    }

    /// Forms still waiting for a yes (ones signed here drop out until the iPhone confirms them).
    var pendingForms: [PassportForm] {
        let signed = Set(signatures.map(\.formId))
        return snapshot.forms.filter { !signed.contains($0.id) }
    }

    /// Waiting on the Captain: Inner-ring actions across journeys.
    var yourActions: [(letter: String, journey: String, item: WatchWaiting)] {
        snapshot.journeys.enumerated().flatMap { index, journey in
            journey.waiting.filter { $0.ring == .inner }.map { (letter: WatchSnapshot.letter(index), journey: journey.title, item: $0) }
        }
    }

    /// Keeps a yes given on the watch. It becomes a Stamp once pairing with the iPhone is built.
    /// Interaction I-34: Sign a Form on the watch.
    func sign(_ form: PassportForm, answers: [String: String], mediaPlayed: Bool) {
        signatures.append(WatchSignature(formId: form.id, answers: answers, mediaPlayed: mediaPlayed, signedAt: Date()))
        save()
    }

    /// Demo only: bring the sample Forms back.
    func resetDemo() {
        signatures.removeAll()
        snapshot = .sample()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(signatures) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// The watch's pages.
struct WatchRootView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        NavigationStack {
            TabView {
                NextLegsPage()
                SignPage()
                OrbitGlancePage()
                YourActionsPage()
            }
            .tabViewStyle(.verticalPage)
        }
    }
}

// MARK: - Next legs

/// The next leg of each journey.
struct NextLegsPage: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            ForEach(Array(store.snapshot.journeys.enumerated()), id: \.element.id) { index, journey in
                NavigationLink {
                    JourneyDetailView(journey: journey, index: index)
                } label: {
                    LegRow(journey: journey, index: index)
                }
            }
        }
        .navigationTitle("Next legs")
    }
}

/// One journey's next leg.
struct LegRow: View {
    let journey: WatchJourney
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(WatchSnapshot.letter(index))
                    .font(.caption2.bold()).foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(OrbitColors.journey(index), in: Circle())
                Text(journey.title).font(.caption.bold()).lineLimit(1)
            }
            if let leg = journey.nextLeg {
                Text(leg.title).font(.headline).lineLimit(2)
                HStack(spacing: 4) {
                    StatusPill(status: leg.status)
                    if let eta = leg.eta {
                        Text(eta, format: .dateTime.month(.abbreviated).day()).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if let holding = leg.holdingParty {
                    Text(holding).font(.caption2).foregroundStyle(AvalonPalette.gold).lineLimit(2)
                }
            } else {
                Text("Landed").font(.headline).foregroundStyle(AvalonPalette.teal)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A small status label.
struct StatusPill: View {
    let status: FlightStatus

    private var label: (String, Color) {
        switch status {
        case .delayed: return ("DELAYED", AvalonPalette.red)
        case .holding: return ("HOLDING", AvalonPalette.red)
        case .boarding: return ("BOARDING", AvalonPalette.gold)
        case .departed, .inFlight: return ("IN FLIGHT", AvalonPalette.teal)
        case .landed, .closed: return ("LANDED", .gray)
        case .cancelled: return ("CANCELLED", .gray)
        case .proposed, .scheduled: return ("SCHEDULED", .white.opacity(0.7))
        }
    }

    var body: some View {
        Text(label.0)
            .font(.system(size: 10, weight: .heavy)).kerning(0.5)
            .foregroundStyle(label.1)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(Capsule().stroke(label.1.opacity(0.6), lineWidth: 1))
    }
}

/// One journey: what each leg waits on.
struct JourneyDetailView: View {
    let journey: WatchJourney
    let index: Int

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(journey.destination).font(.caption).foregroundStyle(.secondary)
                    ProgressView(value: journey.completion) {
                        Text("\(Int(journey.completion * 100))% · \(journey.legsLeft) leg\(journey.legsLeft == 1 ? "" : "s") to land")
                            .font(.caption2)
                    }
                    .tint(OrbitColors.journey(index))
                }
            }
            if let leg = journey.nextLeg {
                Section("Next leg") {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(leg.code) · \(leg.title)").font(.headline)
                        Text(leg.operatedBy).font(.caption2).foregroundStyle(.secondary)
                        StatusPill(status: leg.status)
                    }
                }
            }
            if !journey.waiting.isEmpty {
                Section("Waiting on") {
                    ForEach(journey.waiting) { WaitingRow(item: $0) }
                }
            }
        }
        .navigationTitle(journey.title)
    }
}

/// One waiting action.
struct WaitingRow: View {
    let item: WatchWaiting

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title).font(.caption.bold()).lineLimit(2)
            Text(item.who).font(.caption2).foregroundStyle(OrbitColors.ring(item.ring))
            if let since = item.since {
                let days = max(Calendar.current.dateComponents([.day], from: since, to: Date()).day ?? 0, 0)
                Text(days == 0 ? "since today" : "\(days) day\(days == 1 ? "" : "s") waiting")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Sign

/// Forms waiting for a yes.
struct SignPage: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            if store.pendingForms.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("All signed", systemImage: "checkmark.seal.fill").foregroundStyle(AvalonPalette.teal)
                    Text("\(store.signatures.count) yes\(store.signatures.count == 1 ? "" : "es") waiting to reach your iPhone.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Button("Reset demo Forms") { store.resetDemo() }
            }
            ForEach(store.pendingForms) { form in
                NavigationLink {
                    FormSignView(form: form)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if let media = form.media { Image(systemName: media.symbol).foregroundStyle(AvalonPalette.gold) }
                            Text(form.title).font(.headline).lineLimit(2)
                        }
                        Text(form.ref?.journeyTitle ?? form.stampTitle).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Sign · \(store.pendingForms.count)")
    }
}

extension FormMedia {
    var symbol: String {
        switch type {
        case .image: return "photo"
        case .audio: return "waveform"
        case .video, .preroll: return "play.rectangle.fill"
        case .lesson: return "book"
        }
    }

    /// What the watch itself can show: playable audio/video, and pictures. Lessons and other web pages
    /// need the iPhone (no web views on the watch).
    var openableOnWatch: Bool { isPlayable || type == .image }
}

/// One Form: its media, its questions, then yes.
struct FormSignView: View {
    @Environment(WatchStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let form: PassportForm
    @State private var mediaOpened = false
    @State private var mediaPlayed = false
    @State private var showMedia = false
    @State private var answers: [String: String] = [:]

    private var mediaDone: Bool {
        guard let media = form.media else { return true }
        switch media.effectiveRequirement {
        case .none: return true
        case .opened: return mediaOpened || mediaPlayed
        case .played: return mediaPlayed
        }
    }

    private var answered: Bool { (form.questions ?? []).allSatisfy { answers[$0.id] != nil } }
    private var needsPhone: Bool {
        guard let media = form.media else { return false }
        return media.effectiveRequirement != .none && !media.openableOnWatch
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(form.title).font(.headline)
                Text(form.prompt).font(.caption)
                if let media = form.media { mediaSection(media) }
                ForEach(form.questions ?? []) { question in questionSection(question) }
                if needsPhone {
                    Label("Sign this one on your iPhone: its link can't open on the watch.", systemImage: "iphone")
                        .font(.caption2).foregroundStyle(.secondary)
                } else {
                    Button {
                        store.sign(form, answers: answers, mediaPlayed: mediaPlayed)
                        dismiss()
                    } label: {
                        Label("Yes, done", systemImage: "checkmark.seal.fill").frame(maxWidth: .infinity)
                    }
                    .tint(AvalonPalette.teal)
                    .disabled(!mediaDone || !answered)
                    if !mediaDone {
                        Text(form.media?.effectiveRequirement == .played ? "Play it to the end first." : "Open it first.")
                            .font(.caption2).foregroundStyle(.secondary)
                    } else if !answered {
                        Text("Answer the question first.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(form.stampTitle)
        .sheet(isPresented: $showMedia) {
            if let media = form.media {
                WatchMediaView(media: media, onEnded: { mediaPlayed = true })
            }
        }
    }

    @ViewBuilder private func mediaSection(_ media: FormMedia) -> some View {
        if media.openableOnWatch {
            Button {
                mediaOpened = true
                showMedia = true
            } label: {
                HStack {
                    Image(systemName: mediaPlayed ? "checkmark.circle.fill" : media.symbol)
                    Text(media.title ?? "Open").lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .tint(AvalonPalette.gold)
        } else {
            Label(media.title ?? "Linked page", systemImage: media.symbol)
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func questionSection(_ question: FormQuestion) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(question.ask).font(.caption.bold())
            ForEach(question.choices, id: \.self) { choice in
                Button {
                    answers[question.id] = choice
                } label: {
                    HStack {
                        Image(systemName: answers[question.id] == choice ? "largecircle.fill.circle" : "circle")
                        Text(choice).font(.caption)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}

/// Plays audio or video (and reports the end), or shows a picture.
struct WatchMediaView: View {
    let media: FormMedia
    let onEnded: () -> Void
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if media.isPlayable, let player {
                VideoPlayer(player: player)
                    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime,
                                                                    object: player.currentItem)) { _ in onEnded() }
            } else if media.type == .image, let url = URL(string: media.url) {
                ScrollView {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        ProgressView()
                    }
                }
            } else {
                Text("Can't open this here.").font(.caption)
            }
        }
        .onAppear {
            if media.isPlayable, player == nil, let url = URL(string: media.url) {
                let p = AVPlayer(url: url)
                player = p
                p.play()
            }
        }
        .onDisappear { player?.pause() }
    }
}

// MARK: - Orbit glance

/// Orbit on the watch, with a count for each ring.
struct OrbitGlancePage: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        let all = store.snapshot.allWaiting
        let dots = all.map {
            OrbitDot(id: "\($0.letter)-\($0.item.id)", label: "\($0.letter)\($0.item.code.split(separator: "-").last.map(String.init) ?? "")",
                     ring: $0.item.ring, legsToLand: $0.item.legsToLand, journeyIndex: $0.journeyIndex,
                     waitingDays: $0.item.since.map { max(Date().timeIntervalSince($0) / 86_400, 0) } ?? 0)
        }
        ScrollView {
            VStack(spacing: 8) {
                OrbitView(dots: dots, captain: store.snapshot.captainName)
                    .frame(height: 150)
                ForEach(BTS3Ring.allCases.reversed(), id: \.self) { ring in
                    let n = all.filter { $0.item.ring == ring }.count
                    HStack {
                        Circle().fill(OrbitColors.ring(ring)).frame(width: 8, height: 8)
                        Text(ring.title).font(.caption2)
                        Spacer()
                        Text("\(n)").font(.caption.bold())
                    }
                }
            }
        }
        .navigationTitle("Orbit")
    }
}

// MARK: - Your actions

/// Forms to sign, and what else waits on you.
struct YourActionsPage: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            Section("Forms to sign") {
                if store.pendingForms.isEmpty {
                    Text("None").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(store.pendingForms) { form in
                        NavigationLink(form.title) { FormSignView(form: form) }
                    }
                }
            }
            Section("Waiting on you") {
                if store.yourActions.isEmpty {
                    Text("Nothing. The next moves are other people's.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(store.yourActions, id: \.item.id) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.letter) · \(entry.journey)").font(.caption2).foregroundStyle(.secondary)
                        WaitingRow(item: entry.item)
                    }
                }
            }
            Section {
                BuildBadge(compact: true)
            }
        }
        .navigationTitle("Your actions")
    }
}
