// Map
// Does: Where the app starts: the splash, first-run setup, the five tabs and app-wide alerts.
// Domain: none
// Interactions: none

import SwiftUI
import Model
import YAML
import Engine
import JetStream
import Passport

/// The app itself. Creates the two long-lived objects: AppModel (journeys) and JetStream (messages).
@main
struct AvalonApp: App {
    @State private var model = AppModel()
    @State private var jet = JetStream()
    @State private var addressBook = AddressBook()
    /// Build 30: follows the system's light or dark appearance unless the Captain picks one.
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environment(model)
                .environment(jet)
                .environment(addressBook)
                .preferredColorScheme((AppAppearance(rawValue: appearance) ?? .system).scheme)
        }
    }
}

/// Shows the splash (with the build number) over the app on every launch.
struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    /// Set when the person taps "Not now" on first-run setup. The Lounge still offers setup later.
    @AppStorage("avalon.onboardingSkipped") private var onboardingSkipped = false
    /// Launch argument used by the GitHub screenshot check to keep the splash on screen.
    private let holdSplash = ProcessInfo.processInfo.arguments.contains("-holdSplash")

    var body: some View {
        ZStack {
            RootView()
                .onOpenURL { url in model.importManifest(from: url) }
                // First-run setup after the splash, until this device has a Jet-Stream account.
                .fullScreenCover(isPresented: Binding(get: { !showSplash && !jet.isSignedIn && !onboardingSkipped && !holdSplash },
                                                      set: { _ in })) {
                    OnboardingView(onSkip: { onboardingSkipped = true })
                }
                // Passport Form pop-up: an engine asked the person to verify an action (for example
                // "Did you attend the Zoom call?"). Waits until the splash and first-run setup are gone.
                .sheet(item: Binding(get: { formsCanShow ? model.presentedFormId.map(FormSheetID.init) : nil },
                                     set: { model.presentedFormId = $0?.id })) { item in
                    PassportFormSheet(formId: item.id)
                }
                .task { model.appOpened() }
                // The default update check: pulls Jet-Stream packages once a minute while the app is active.
                // The Lounge tab checks every few seconds on its own while it is open.
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    // Build 26: opened from an arrival notification? Bring up that Form.
                    model.presentArrivedForm()
                    while !Task.isCancelled {
                        await jet.check()
                        do { try await Task.sleep(for: .seconds(JetStreamConfig.backgroundCheckSeconds)) } catch { return }
                    }
                }
            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
                    .onTapGesture { hideSplash() }
                    // Counts only while the app is actually on screen and active. If the app goes
                    // inactive (launching under Xcode, a system prompt), the countdown starts over.
                    .task(id: scenePhase) {
                        guard scenePhase == .active, !holdSplash else { return }
                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                        hideSplash()
                    }
            }
        }
    }

    private var formsCanShow: Bool {
        !showSplash && !holdSplash && (jet.isSignedIn || onboardingSkipped)
    }

    private func hideSplash() {
        withAnimation(.easeOut(duration: 0.4)) { showSplash = false }
    }
}

/// The five tabs: Hub, Tower, Journey, Lounge and Passport.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @State private var showFind = false

    var body: some View {
        TabView {
            NavigationStack { HubView() }
                .tabItem { Label("Hub", systemImage: "building.2") }
            NavigationStack { FlightTowerView() }
                .tabItem { Label("Tower", systemImage: "antenna.radiowaves.left.and.right") }
                .badge(model.pendingCount)
            NavigationStack { JourneysView() }
                .tabItem { Label("Journey", systemImage: "map") }
            NavigationStack { LoungeView() }
                .tabItem { Label("Lounge", systemImage: "cup.and.saucer") }
                .badge(jet.unread)
            NavigationStack { PassportView() }
                .tabItem { Label("Passport", systemImage: "person.text.rectangle") }
                .badge(model.passport.pendingForms.count)
        }
        .modifier(SidebarOnIPad())
        // Build 19: a flight a Pilot or Brigadier sent for approval.
        .sheet(item: Binding(get: { model.flightToReview }, set: { model.flightToReview = $0 })) { draft in
            NavigationStack { FlightReviewView(draft: draft) }
        }
        // ⌘K opens Find from anywhere (iPad with a keyboard).
        .background {
            Button("Find") { showFind = true }
                .keyboardShortcut("k", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .sheet(isPresented: $showFind) {
            NavigationStack { FindView() }
        }
        .alert("Avalon", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
        .overlay(alignment: .bottom) {
            if let info = model.infoMessage {
                Text(info)
                    .font(.footnote)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 60)
                    .onTapGesture { model.infoMessage = nil }
                    .task(id: info) {
                        try? await Task.sleep(for: .seconds(3))
                        if model.infoMessage == info { model.infoMessage = nil }
                    }
            }
        }
    }
}

/// iPad shows the tabs as a sidebar (iOS 18 and later); iPhone keeps the tab bar.
struct SidebarOnIPad: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.tabViewStyle(.sidebarAdaptable)
        } else {
            content
        }
    }
}

// MARK: - Shared bits

extension FlightStatus {
    var color: Color {
        switch self {
        case .delayed, .holding: return .red
        case .departed, .inFlight, .boarding: return .blue
        case .landed, .closed: return .green
        case .cancelled: return .gray
        case .proposed, .scheduled: return .secondary
        }
    }
}

extension FindingSeverity {
    var symbol: String {
        switch self {
        case .info: return "info.circle"
        case .warning: return "exclamationmark.triangle"
        case .block: return "hand.raised"
        }
    }
    var color: Color {
        switch self {
        case .info: return .secondary
        case .warning: return .orange
        case .block: return .red
        }
    }
}

/// Shown where a journey is needed and there isn't one yet.
struct NoJourneyView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("No journey yet", systemImage: "airplane")
        } description: {
            Text("Open the Hub, choose a journey template, and approve it to start. Or load demo journeys to look around.")
        } actions: {
            Button("Load demo journeys") { model.loadDemoJourneys() }
                .buttonStyle(.borderedProminent)
        }
    }
}

let shortDate: DateFormatter = {
    let f = DateFormatter()
    f.dateStyle = .medium
    return f
}()
