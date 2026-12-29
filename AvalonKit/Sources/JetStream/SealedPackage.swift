// Map
// Does: Seals each message so only the recipient's devices can open it.
// Domain: DeviceKey, JetStreamPackage
// Interactions: I-26, I-27

import CryptoKit
import Foundation
import Model

// Build 36: Jet-Stream packages are sealed on the sender's device and opened on the recipient's. The server
// stores and carries them but holds no key that opens them.
//
// Each package gets its own random key. That key is sealed once for each of the recipient's devices with HPKE
// (RFC 9180, Curve25519, authenticated by the sender's device key), all from Apple's CryptoKit.

/// This device's key pair for one Jet-Stream account. The private half stays in the Keychain.
public struct DeviceKey {
    let privateKey: Curve25519.KeyAgreement.PrivateKey
    public init() { privateKey = Curve25519.KeyAgreement.PrivateKey() }
    public init(data: Data) throws { privateKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data) }
    /// For the Keychain only. Never sent.
    public var data: Data { privateKey.rawRepresentation }
    /// Base64, as published to Jet-Stream.
    public var publicKey: String { privateKey.publicKey.rawRepresentation.base64EncodedString() }
}

/// Why a package couldn't be sealed or opened.
public enum SealError: Error, LocalizedError, Equatable {
    case noKeys, notForThisDevice, unknownSender, cannotOpen, tooLong, newerAvalon
    public var errorDescription: String? {
        switch self {
        case .noKeys: return "They haven't opened this version of Avalon yet, so nothing can be sealed for them."
        case .notForThisDevice: return "This message was sealed for another device."
        case .unknownSender: return "This message was sealed with a key its sender hasn't published."
        case .cannotOpen: return "This message was changed on the way or isn't genuine."
        case .newerAvalon: return "This message needs a newer version of Avalon."
        case .tooLong: return "Message is too long for Jet-Stream"
        }
    }
}

/// Sealing and opening.
public enum JetStreamSeal {
    /// The package's key, sealed for one device.
    private struct Slot: Codable { var to: String; var enc: Data; var key: Data }
    /// What the server stores: who sealed it, the sealed keys and the sealed message.
    private struct Box: Codable { var from: String; var slots: [Slot]; var body: Data }

    private static let suite = HPKE.Ciphersuite.Curve25519_SHA256_ChachaPoly
    private static let prefix = "sealed: 1\nbox: "

    /// Ties a package to its two accounts, so it can't be passed off as sent by, or to, someone else.
    private static func binding(_ sender: String, _ recipient: String) -> Data {
        Data("avalon-jet-stream-v1|\(sender.lowercased())|\(recipient.lowercased())".utf8)
    }

    /// True when text has the shape of a sealed package.
    public static func isSealed(_ text: String) -> Bool { text.hasPrefix(prefix) }

    /// Seals a package for every device of one recipient. The result is what Jet-Stream stores.
    /// Interaction I-26: Seal and send a package.
    public static func seal(_ package: JetStreamPackage, from device: DeviceKey, sender: String, recipient: String,
                            recipientKeys: [String]) throws -> String {
        let info = binding(sender, recipient)
        let packageKey = SymmetricKey(size: .bits256)
        let slots = try recipientKeys.compactMap { text -> Slot? in
            guard let raw = Data(base64Encoded: text),
                  let publicKey = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else { return nil }
            var hpke = try HPKE.Sender(recipientKey: publicKey, ciphersuite: suite, info: info, authenticatedBy: device.privateKey)
            let sealedKey = try hpke.seal(packageKey.withUnsafeBytes { Data($0) })
            return Slot(to: text, enc: hpke.encapsulatedKey, key: sealedKey)
        }
        guard !slots.isEmpty else { throw SealError.noKeys }
        let body = try ChaChaPoly.seal(pad(Data(try package.yaml().utf8)), using: packageKey, authenticating: info).combined
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]   // same size for the same length
        let box = try encoder.encode(Box(from: device.publicKey, slots: slots, body: body))
        let text = prefix + box.base64EncodedString() + "\n"
        guard text.utf8.count <= JetStreamPackage.maxBytes else { throw SealError.tooLong }
        return text
    }

    /// Opens a package sealed for this device. `sender` comes from the server's envelope; `senderKeys` are the
    /// keys known for that account.
    /// Interaction I-27: Check for packages and open them.
    public static func open(_ text: String, with device: DeviceKey, sender: String, recipient: String,
                            senderKeys: [String]) throws -> JetStreamPackage {
        guard let box = parse(text) else { throw SealError.cannotOpen }
        guard senderKeys.contains(box.from), let raw = Data(base64Encoded: box.from),
              let senderKey = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else { throw SealError.unknownSender }
        guard let slot = box.slots.first(where: { $0.to == device.publicKey }) else { throw SealError.notForThisDevice }
        let yaml: String
        do {
            let info = binding(sender, recipient)
            var hpke = try HPKE.Recipient(privateKey: device.privateKey, ciphersuite: suite, info: info,
                                          encapsulatedKey: slot.enc, authenticatedBy: senderKey)
            let packageKey = SymmetricKey(data: try hpke.open(slot.key))
            let padded = try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: box.body), using: packageKey, authenticating: info)
            yaml = String(decoding: try unpad(padded), as: UTF8.self)
        } catch {
            throw SealError.cannotOpen
        }
        // Opened and genuine, but of a kind this build doesn't know.
        do { return try JetStreamPackage.fromYAML(yaml) } catch { throw SealError.newerAvalon }
    }

    /// Two people compare this code (in person or on a call) to be sure nobody swapped a key on the server.
    public static func securityCode(for keys: [String]) -> String {
        let hash = Hashing.sha256("avalon-code|" + Set(keys).sorted().joined(separator: "|"))
        let number = (UInt64(hash.prefix(16), radix: 16) ?? 0) % 1_000_000_000_000
        let digits = String(repeating: "0", count: max(0, 12 - String(number).count)) + String(number)
        return stride(from: 0, to: 12, by: 4).map { i in String(digits.dropFirst(i).prefix(4)) }.joined(separator: " ")
    }

    /// Reads the outer box. Nothing in it is trusted yet.
    private static func parse(_ text: String) -> Box? {
        guard text.hasPrefix(prefix),
              let data = Data(base64Encoded: text.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return try? JSONDecoder().decode(Box.self, from: data)
    }

    /// Rounds the length up to 256 bytes, so the size on the server says little about the message.
    private static func pad(_ data: Data) -> Data {
        var out = data + Data([0x80])
        out.append(Data(count: (256 - out.count % 256) % 256))
        return out
    }

    /// Removes the padding that hid the length.
    private static func unpad(_ data: Data) throws -> Data {
        guard let end = data.lastIndex(where: { $0 != 0 }), data[end] == 0x80 else { throw SealError.cannotOpen }
        return Data(data[data.startIndex..<end])
    }
}
