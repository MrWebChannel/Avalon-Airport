// Map
// Does: The "Confirm it's you" screen: drag the item, then Face ID, Touch ID or passcode signs it.
// Domain: HumanRequest, HumanProof
// Interactions: I-24

import CryptoKit
import LocalAuthentication
import SwiftUI
import UIKit
import Model
import Engine
import Visuals

// Build 35, the verified human, app side. The person drags the item onto the seal (attention), then Face ID,
// Touch ID or the device passcode unlocks this device's key, which signs that exact item (security). The
// tower checks the signature (see HumanGate in AvalonKit).

/// This device's confirmation key. On a real device it lives in the Secure Enclave: it can't be copied out,
/// and it signs only after Face ID, Touch ID or the passcode.
enum HumanKey {
    /// Why a confirmation couldn't be made.
    enum Problem: LocalizedError {
        case noPasscode, notConfirmed
        var errorDescription: String? {
            switch self {
            case .noPasscode:
                #if targetEnvironment(simulator)
                return "Turn on Face ID or Touch ID in the simulator first: Device menu, Face ID or Touch ID, Enrolled."
                #else
                return "Set a passcode on this device first, in the Settings app. Face ID or Touch ID is best."
                #endif
            case .notConfirmed: return "Not confirmed, so nothing was changed."
            }
        }
    }

    private static let account = "human-key"

    typealias Signed = (proof: HumanProof, publicKey: Data)

    #if targetEnvironment(simulator)
    static let inSimulator = true
    #else
    static let inSimulator = false
    #endif

    /// This device's public key, if it has made one. The tower checks signatures with it.
    static func publicKey() -> Data? {
        inSimulator ? simulatorKey()?.publicKey.x963Representation : enclaveKey(nil)?.publicKey.x963Representation
    }

    /// Asks for Face ID, Touch ID or the passcode, then signs exactly this request.
    /// Interaction I-24: Confirm it's you.
    static func sign(_ request: HumanRequest) async throws -> Signed {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { throw Problem.noPasscode }
        if inSimulator { return try await signInSimulator(request, context) }
        // Signing shows the Face ID or passcode prompt and waits for it, so it runs off the main thread.
        return try await Task.detached(priority: .userInitiated) { try HumanKey.signInEnclave(request) }.value
    }

    // Both versions are always compiled, so the automatic builds (simulator only) check the device one too.

    // MARK: Real devices

    /// Loads the key from the Secure Enclave. The key itself can't be read out.
    private static func enclaveKey(_ context: LAContext?) -> SecureEnclave.P256.Signing.PrivateKey? {
        Keychain.load(account: account).flatMap {
            try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: $0, authenticationContext: context)
        }
    }

    /// Makes the key, set so it only works after Face ID, Touch ID or the passcode.
    private static func createEnclaveKey(_ context: LAContext) throws -> SecureEnclave.P256.Signing.PrivateKey {
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                           [.privateKeyUsage, .userPresence], nil),
              let key = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: access, authenticationContext: context)
        else { throw Problem.noPasscode }
        try Keychain.store(key.dataRepresentation, account: account)
        return key
    }

    /// Signs on a real device. The system shows its own prompt.
    private static func signInEnclave(_ request: HumanRequest) throws -> Signed {
        let context = LAContext()
        context.localizedReason = request.item
        // A key that is there but can't be read right now isn't replaced.
        let key = try Keychain.read(account: account) == nil ? createEnclaveKey(context) : enclaveKey(context) ?? createEnclaveKey(context)
        do {
            let proof = try HumanProof.make(for: request) { try key.signature(for: $0).derRepresentation }
            return (proof, key.publicKey.x963Representation)
        } catch {
            // Turning the passcode off destroys the key for good. Forget it when it isn't a plain cancel, so the
            // next try makes a new one (which again needs the passcode).
            if (error as NSError).domain != LAError.errorDomain { Keychain.delete(account: account) }
            throw Problem.notConfirmed
        }
    }

    // MARK: Simulator (testing only: its key can't be tied to Face ID, so it asks first)

    /// The simulator's stand-in key. Testing only.
    private static func simulatorKey() -> P256.Signing.PrivateKey? {
        Keychain.load(account: account).flatMap { try? P256.Signing.PrivateKey(rawRepresentation: $0) }
    }

    /// Asks first, then signs with the stand-in key. Testing only.
    private static func signInSimulator(_ request: HumanRequest, _ context: LAContext) async throws -> Signed {
        do {
            _ = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: request.item)
        } catch { throw Problem.notConfirmed }
        let key = simulatorKey() ?? P256.Signing.PrivateKey()
        try Keychain.store(key.rawRepresentation, account: account)
        let proof = try HumanProof.make(for: request) { try key.signature(for: $0).derRepresentation }
        return (proof, key.publicKey.x963Representation)
    }
}

extension AppModel {
    /// Asks the person to confirm one exact item, then hands over their proof. If they cancel, nothing happens.
    /// Interaction I-24: Confirm it's you.
    @MainActor
    func confirm(_ request: HumanRequest, then act: @escaping @MainActor (HumanProof) -> Void) {
        HumanCheckWindow.shared.show(request) { [self] result in
            switch result {
            case .success(let signed):
                human.policy = .key(signed.publicKey)   // the first confirmation creates the key
                act(signed.proof)
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Shows the check in its own window, above whatever sheet is open or closing.
@MainActor
final class HumanCheckWindow {
    static let shared = HumanCheckWindow()
    private var window: UIWindow?

    /// Shows the confirmation for one request and returns the person's answer.
    func show(_ request: HumanRequest, done: @escaping @MainActor (Result<HumanKey.Signed, Error>) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard window == nil, let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.backgroundColor = .clear
        let view = HumanCheckView(request: request) { [weak self] result in
            self?.close()
            if let result { done(result) }
        }
        let host = UIHostingController(rootView: view)
        host.view.backgroundColor = .clear
        window.rootViewController = host
        self.window = window
        window.makeKeyAndVisible()
    }

    /// Takes the window away.
    private func close() {
        window?.isHidden = true
        window = nil
    }
}

/// Drag the item down onto the seal. The "without dragging" button is for anyone who can't drag; Face ID or
/// the passcode follows either way.
struct HumanCheckView: View {
    let request: HumanRequest
    /// nil when the person cancels.
    let onDone: @MainActor (Result<HumanKey.Signed, Error>?) -> Void
    @State private var drag: CGSize = .zero
    @State private var signing = false
    @State private var sealFrame: CGRect = .zero
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let space = "humanCheck"

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 22) {
                Text("Confirm it's you").font(.title3.bold())
                card
                    .offset(drag)
                    .zIndex(1)
                    .gesture(dragGesture)
                    .accessibilityHidden(true)
                Image(systemName: "chevron.compact.down").font(.title).foregroundStyle(.secondary).accessibilityHidden(true)
                seal
                Text("Drag the card onto the seal, then confirm with Face ID, Touch ID or your passcode.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .accessibilityLabel("Confirm: \(request.item)")
                Button("Confirm without dragging") { sign() }.font(.footnote)
                Button("Cancel", role: .cancel) { onDone(nil) }.buttonStyle(.bordered)
            }
            .disabled(signing)
            .padding(24)
            .frame(maxWidth: 380)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .padding(20)
        }
        .coordinateSpace(name: space)
        .accessibilityAddTraits(.isModal)
    }

    private var card: some View {
        HStack(spacing: 12) {
            Image(systemName: request.action.symbol).font(.title2).foregroundStyle(AvalonPalette.teal)
            Text(request.item).font(.callout.weight(.medium)).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.25), radius: drag == .zero ? 3 : 10, y: 3)
        .scaleEffect(over ? 0.92 : 1)
    }

    private var seal: some View {
        ZStack {
            Circle().fill(over || signing ? AvalonPalette.teal.opacity(0.3) : Color.secondary.opacity(0.12))
            Circle().strokeBorder(AvalonPalette.teal, style: StrokeStyle(lineWidth: 2, dash: over || signing ? [] : [6, 5]))
            if signing { ProgressView() } else { Image(systemName: "checkmark.seal").font(.system(size: 34)).foregroundStyle(AvalonPalette.teal) }
        }
        .frame(width: 96, height: 96)
        .background(GeometryReader { geo in
            Color.clear.onAppear { sealFrame = geo.frame(in: .named(space)) }
                .onChange(of: geo.frame(in: .named(space))) { _, new in sealFrame = new }
        })
        .accessibilityHidden(true)
    }

    private var dragGesture: some Gesture {
        DragGesture(coordinateSpace: .named(space))
            .onChanged { value in
                drag = value.translation
                over = sealFrame.contains(value.location)
            }
            .onEnded { value in
                if sealFrame.contains(value.location) { sign() }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { drag = .zero; over = false }
            }
    }

    /// Runs after the drag, or the button that replaces it.
    private func sign() {
        guard !signing else { return }
        signing = true
        Task { @MainActor in
            do { onDone(.success(try await HumanKey.sign(request))) } catch { onDone(.failure(error)) }
        }
    }
}

private extension HumanAction {
    var symbol: String {
        switch self {
        case .installEngine: return "gearshape.2"
        case .addCrew: return "person.badge.key"
        case .shareAccess: return "folder.badge.person.crop"
        case .changeAutoApprove: return "checkmark.circle.badge.questionmark"
        case .importHub: return "square.and.arrow.down"
        case .approveFlight: return "airplane.departure"
        case .inviteToLounge: return "person.crop.circle.badge.plus"
        case .joinLounge: return "cup.and.saucer"
        case .publishFlights: return "globe"
        case .decidePublisher: return "checkmark.shield"
        }
    }
}
