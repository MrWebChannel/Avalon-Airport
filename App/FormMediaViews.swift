// Map
// Does: Plays the media on a Form and asks its questions.
// Domain: FormMedia, FormQuestion
// Interactions: I-14

import SwiftUI
import AVKit
import SafariServices
import Model

// Build 14: Forms that carry media and quiz questions. Media is linked, never sent through Jet-Stream.
// "played" (audio and video) unlocks signing only when Apple's player reaches the end; other links count
// once opened. Answers are recorded on the Form; scoring belongs to the Engine.

/// Plays a direct audio/video link and reports when it reaches the end.
struct MediaPlayerSheet: View {
    let media: FormMedia
    let onFinished: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            Group {
                if let player {
                    VideoPlayer(player: player)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(media.title ?? "Media")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .onAppear {
            guard player == nil, let url = URL(string: media.url) else { return }
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { note in
            if let item = note.object as? AVPlayerItem, item === player?.currentItem {
                onFinished()
            }
        }
        .onDisappear { player?.pause() }
    }
}

/// In-app browser for lesson pages and links that can't be played here.
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// The media button on a Form, with its requirement status.
struct FormMediaButton: View {
    let media: FormMedia
    @Binding var opened: Bool
    @Binding var played: Bool
    @State private var showPlayer = false
    @State private var showBrowser = false

    private var icon: String {
        switch media.type {
        case .image: return "photo"
        case .audio: return "waveform"
        case .video, .preroll: return "play.rectangle.fill"
        case .lesson: return "book"
        }
    }

    private var status: String {
        switch media.effectiveRequirement {
        case .none: return "Optional"
        case .opened: return opened ? "Opened" : "Open it before answering"
        case .played: return played ? "Played to the end" : "Play it to the end before answering"
        }
    }

    private var met: Bool {
        switch media.effectiveRequirement {
        case .none: return true
        case .opened: return opened
        case .played: return played
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                opened = true
                if media.isPlayable { showPlayer = true } else { showBrowser = true }
            } label: {
                HStack {
                    Image(systemName: icon)
                    Text(media.title ?? media.type.rawValue.capitalized)
                    Spacer()
                    Image(systemName: met ? "checkmark.circle.fill" : "circle").foregroundStyle(met ? .green : .secondary)
                }
                .padding(12)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            Text(status).font(.caption).foregroundStyle(met ? Color.secondary : Color.orange)
            if let warning = media.warning {
                Label(warning, systemImage: "exclamationmark.triangle").font(.caption2).foregroundStyle(.orange)
            }
        }
        .sheet(isPresented: $showPlayer) {
            MediaPlayerSheet(media: media) { played = true }
        }
        .sheet(isPresented: $showBrowser) {
            if let url = URL(string: media.url) { SafariView(url: url).ignoresSafeArea() }
        }
    }
}

/// Quiz questions on a Form: one choice each.
struct FormQuestionsView: View {
    let questions: [FormQuestion]
    @Binding var answers: [String: String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(questions) { q in
                VStack(alignment: .leading, spacing: 6) {
                    Text(q.ask).font(.subheadline.bold())
                    ForEach(q.choices, id: \.self) { choice in
                        Button { answers[q.id] = choice } label: {
                            HStack {
                                Image(systemName: answers[q.id] == choice ? "largecircle.fill.circle" : "circle")
                                Text(choice)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

extension PassportForm {
    /// Signing unlocks once the media requirement is met and every question has an answer.
    func ready(opened: Bool, played: Bool, answers: [String: String]) -> Bool {
        if let media {
            switch media.effectiveRequirement {
            case .none: break
            case .opened: if !opened { return false }
            case .played: if !played { return false }
            }
        }
        for q in questions ?? [] where answers[q.id] == nil { return false }
        return true
    }
}
