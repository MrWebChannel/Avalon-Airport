import XCTest
@testable import Model
@testable import JetStream

// Build 36: what Jet-Stream stores can't be read, changed or passed off as someone else's.
final class SealTests: XCTestCase {
    let kole = DeviceKey(), phone = DeviceKey(), pad = DeviceKey(), stranger = DeviceKey()
    let sender = "AAAA-1", recipient = "BBBB-2"

    func package(_ text: String = "Meet at the trailhead at 9") throws -> JetStreamPackage {
        try .lounge(text: text, from: "Kole", thread: "J-HIKE", threadTitle: "Sunday hike", at: Date(timeIntervalSince1970: 1_800_000_000))
    }

    func sealed(_ text: String = "Meet at the trailhead at 9") throws -> String {
        try JetStreamSeal.seal(package(text), from: kole, sender: sender, recipient: recipient,
                               recipientKeys: [phone.publicKey, pad.publicKey])
    }

    func open(_ text: String, _ device: DeviceKey, sender: String? = nil, recipient: String? = nil,
              keys: [String]? = nil) throws -> JetStreamPackage {
        try JetStreamSeal.open(text, with: device, sender: sender ?? self.sender, recipient: recipient ?? self.recipient,
                               senderKeys: keys ?? [kole.publicKey])
    }

    func testEachOfTheRecipientsDevicesCanOpenIt() throws {
        // One package, so both devices see the same number inside it (build 43).
        let sent = try package()
        let text = try JetStreamSeal.seal(sent, from: kole, sender: sender, recipient: recipient,
                                          recipientKeys: [phone.publicKey, pad.publicKey])
        XCTAssertEqual(try open(text, phone), sent)
        XCTAssertEqual(try open(text, pad), sent)
        let again = try DeviceKey(data: phone.data)
        XCTAssertEqual(try open(text, again).text, "Meet at the trailhead at 9", "The Keychain copy is the same key")
    }

    func testNothingReadableIsStored() throws {
        let text = try sealed()
        XCTAssertTrue(JetStreamSeal.isSealed(text))
        // The same shape the database insists on (spec/supabase/build-36-device-keys.sql).
        XCTAssertNotNil(text.range(of: #"^sealed: 1\nbox: [A-Za-z0-9+/=]+\n$"#, options: .regularExpression))
        let inside = Data(base64Encoded: text.dropFirst("sealed: 1\nbox: ".count).trimmingCharacters(in: .whitespacesAndNewlines)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        XCTAssertTrue(inside.contains("slots"), "The box itself was opened for this check")
        for word in ["trailhead", "Kole", "Sunday", "J-HIKE", "lounge"] {
            XCTAssertFalse(text.contains(word)); XCTAssertFalse(inside.contains(word), word)
        }
        XCTAssertEqual(try sealed("Hi").utf8.count, try sealed("Hello there").utf8.count, "Short messages look the same size")
        XCTAssertNotEqual(try sealed(), try sealed(), "The same text never looks the same twice")
    }

    func testOnlyTheRightDeviceAndPeople() throws {
        let text = try sealed()
        XCTAssertThrowsError(try open(text, stranger)) { XCTAssertEqual($0 as? SealError, .notForThisDevice) }
        XCTAssertThrowsError(try open(text, phone, keys: [stranger.publicKey])) { XCTAssertEqual($0 as? SealError, .unknownSender) }
        XCTAssertThrowsError(try open(text, phone, sender: "CCCC-3")) { XCTAssertEqual($0 as? SealError, .cannotOpen) }
        XCTAssertThrowsError(try open(text, phone, recipient: "CCCC-3")) { XCTAssertEqual($0 as? SealError, .cannotOpen) }
    }

    func testAChangedMessageIsRefused() throws {
        let text = try sealed()
        var data = try XCTUnwrap(Data(base64Encoded: text.dropFirst("sealed: 1\nbox: ".count).trimmingCharacters(in: .whitespacesAndNewlines)))
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var body = Data(base64Encoded: json["body"] as! String)!
        body[body.count / 2] ^= 1
        json["body"] = body.base64EncodedString()
        data = try JSONSerialization.data(withJSONObject: json)
        XCTAssertThrowsError(try open("sealed: 1\nbox: \(data.base64EncodedString())\n", phone)) { XCTAssertEqual($0 as? SealError, .cannotOpen) }
        XCTAssertThrowsError(try open(try package().yaml(), phone), "A readable package is never accepted")
    }

    func testNoKeysMeansNothingIsSent() throws {
        XCTAssertThrowsError(try JetStreamSeal.seal(package(), from: kole, sender: sender, recipient: recipient, recipientKeys: [])) {
            XCTAssertEqual($0 as? SealError, .noKeys)
        }
        XCTAssertThrowsError(try JetStreamSeal.seal(package(), from: kole, sender: sender, recipient: recipient, recipientKeys: ["not a key"]))
        XCTAssertThrowsError(try sealed(String(repeating: "a", count: 200_000)))
    }

    func testSecurityCodeChangesWithTheKeys() {
        let code = JetStreamSeal.securityCode(for: [phone.publicKey, pad.publicKey])
        XCTAssertEqual(code.count, 14)
        XCTAssertEqual(code, JetStreamSeal.securityCode(for: [pad.publicKey, phone.publicKey]))
        XCTAssertNotEqual(code, JetStreamSeal.securityCode(for: [phone.publicKey, stranger.publicKey]))
    }
}
