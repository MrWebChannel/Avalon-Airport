// Map
// Does: Messages between people: the account, this device's sealing key, Lounges, sending, and checking for new packages.
// Domain: JetStreamPackage, LoungeBook, LoungeRoom, LoungeMember, LoungeNotice, DeviceKey, DeviceTrust, CrewCalls, CrewCall, FlightList, FlightTicket
// Interactions: I-25, I-26, I-27, I-28, I-29, I-30, I-31, I-32, I-33, I-40, I-41, I-43, I-44, I-45, I-46, I-47, I-48, I-49, I-51, I-54, I-55

import Foundation
import Observation
import Security
import Model
import YAML
import Engine
import JetStream
import Passport

/// Where Jet-Stream lives. The publishable key is meant to ship inside the app: the database rules
/// (sender can't be faked, only the addressee can read) protect the data, not the key.
/// Never put the project's secret key in the app.
enum JetStreamConfig {
    static let url = URL(string: "https://tdelngumhgbmyfgzmeoi.supabase.co")!
    static let publishableKey = "sb_publishable_fDcLriIfjZYpDUlynULzhg_7dY6ZLxW"
    /// Background update check while the app is open. The Lounge checks every few seconds on its own.
    static let backgroundCheckSeconds: Double = 60
    static let loungeCheckSeconds: Double = 4
}

/// What can go wrong with the server, in words for the person.
enum JetStreamError: LocalizedError {
    case notSignedIn
    case server(String)
    /// Build 43: someone signed out or switched accounts while this was on its way, so its result is dropped.
    case accountChanged
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in to Jet-Stream first"
        case .server(let message): return message
        case .accountChanged: return "You signed out before this finished, so nothing was changed."
        }
    }
}

/// One line in a conversation, kept on this device: a message, or a note such as "Ana joined".
struct LoungeChatMessage: Codable, Identifiable, Hashable {
    var id: String
    var thread: String
    var threadTitle: String?
    var fromId: String
    var fromName: String
    var text: String
    var at: Date
    var mine: Bool
    /// For messages I sent: one Jet-Stream row per recipient, and how many have been applied (received).
    var rowIds: [String] = []
    var deliveredCount: Int = 0
    /// Build 37: a line about the Lounge itself, such as "Ana joined".
    var system: Bool? = nil
    /// Build 42: who this message couldn't be sent to.
    var missed: [String]? = nil
}

/// The Jet-Stream client: account, Lounges and messages, and the update check.
/// Plain HTTPS to Supabase (no SDK), so the app keeps a single third-party dependency.
@MainActor
@Observable
final class JetStream {
    /// Who is signed in, and the tokens that prove it. Kept in the Keychain.
    struct Session: Codable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Date
        var userId: String
        var email: String
        var displayName: String
        var username: String?
    }

    private(set) var session: Session?
    /// Build 37: this account's Lounges, invitations and blocked people (rules in AvalonKit, LoungeRooms.swift).
    private(set) var book = LoungeBook()
    /// Build 47: calls to the crew, and the Captain's lists of who answers them (rules in AvalonKit, CrewCalls.swift).
    private(set) var calls = CrewCalls()
    /// Which devices I accept per person (build 43). A new one gets nothing until I allow it.
    private(set) var trust = DeviceTrust()
    /// The devices signed in to my own account.
    private(set) var myDevices: [MyDevice] = []
    /// The Lounge on screen, so its messages don't count as unread.
    var openRoomId: String?
    private(set) var messages: [LoungeChatMessage] = []
    private(set) var lastCheck: Date?
    /// Optional profile photo. Kept on this device only: Avalon never sends images through Jet-Stream.
    private(set) var profilePhoto: Data?
    /// The Lounge tab's badge: unread messages plus unanswered invitations.
    var unread: Int { book.invitations.count + book.rooms.reduce(0) { $0 + $1.unread } }
    var errorMessage: String?
    var noticeMessage: String?
    /// A Lounge sheet is open and shows its own alerts.
    var sheetOpen = false

    var isSignedIn: Bool { session != nil }
    var myId: String? { session?.userId }
    var myName: String { session?.displayName ?? "Me" }
    var myUsername: String? { session?.username }

    private var checking = false
    private var sendingNotices = false
    /// Build 43: goes up whenever the account changes. Work begun under an older number stops.
    private var epoch = 0
    /// One renewal of the sign-in at a time.
    private var renewing: Task<String, Error>?
    /// Build 36: this device's sealing key for the signed-in account, and all of that account's device keys.
    private var deviceKey: DeviceKey?
    private(set) var myKeys: [String] = []
    private var keyPublished = false
    private var nameLoaded = false
    /// Waiting packages this device can't open, so they aren't tried again on every check.
    private var unopenable: Set<String> = []
    private let sessionAccount = "session"
    /// One file per account, so two accounts on one device don't mix.
    private var storeURL: URL? { myId.map { URL.documentsDirectory.appending(path: "avalon-lounge-\($0).json") } }
    /// Build 36 and earlier kept one conversation here.
    private var oldStoreURL: URL { URL.documentsDirectory.appending(path: "avalon-lounge.json") }
    private var photoURL: URL { URL.documentsDirectory.appending(path: "avalon-profile-photo.jpg") }

    init() {
        if let data = Keychain.load(account: sessionAccount) {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
        loadStore()
        profilePhoto = try? Data(contentsOf: photoURL)
    }

    // MARK: Account

    /// Creates the Jet-Stream account. Returns true when the account exists (signed in, or waiting on email confirmation).
    /// Interaction I-25: Create an account or sign in.
    @discardableResult
    func signUp(email: String, password: String, displayName: String, username: String = "") async -> Bool {
        do {
            let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let handle = Self.normalizedUsername(username)
            var meta: [String: String] = ["display_name": name.isEmpty ? email : name]
            if !handle.isEmpty { meta["username"] = handle }
            let payload: [String: Any] = [
                "email": email.trimmingCharacters(in: .whitespaces),
                "password": password,
                "data": meta
            ]
            let body = try JSONSerialization.data(withJSONObject: payload)
            let data = try await send("auth/v1/signup", method: "POST", body: body, auth: false)
            let reply = try JSONDecoder().decode(AuthReply.self, from: data)
            if reply.access_token != nil {
                try adopt(reply, fallbackName: name)
                session?.username = handle.isEmpty ? nil : handle
                saveSession()
                loadStore()
            } else {
                noticeMessage = "Account created. Confirm the email Supabase sent, then sign in."
            }
            return true
        } catch {
            errorMessage = Self.friendly(error)
            return false
        }
    }

    /// Lowercase letters, digits, dot and underscore, 3 to 20 characters (the server enforces the same rule).
    static func normalizedUsername(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
    }

    /// True for 3 to 20 letters, digits, dots or underscores.
    static func isValidUsername(_ text: String) -> Bool {
        let handle = normalizedUsername(text)
        return (3...20).contains(handle.count) && handle.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }
    }

    /// Asks Jet-Stream whether a username is free. nil when the check could not run (offline).
    func usernameAvailable(_ username: String) async -> Bool? {
        guard Self.isValidUsername(username),
              let body = try? JSONSerialization.data(withJSONObject: ["p_username": Self.normalizedUsername(username)]),
              let data = try? await send("rest/v1/rpc/jetstream_username_available", method: "POST", body: body, auth: false)
        else { return nil }
        return try? JSONDecoder().decode(Bool.self, from: data)
    }

    /// Supabase's own wording for a few common failures, in plain language.
    private static func friendly(_ error: Error) -> String {
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("already registered") { return "An account already uses that email. Sign in instead." }
        if text.localizedCaseInsensitiveContains("database error saving new user") { return "That username was just taken. Pick another." }
        return text
    }

    // MARK: Profile photo (on this device only)

    /// Keeps a profile photo on this device. It is never sent.
    func setProfilePhoto(_ data: Data?) {
        profilePhoto = data
        if let data { try? data.write(to: photoURL, options: [.atomic, .completeFileProtection]) }
        else { try? FileManager.default.removeItem(at: photoURL) }
    }

    /// Signs in to an existing account and loads that account's Lounges.
    /// Interaction I-25: Create an account or sign in.
    func signIn(email: String, password: String) async {
        do {
            let body = try JSONSerialization.data(withJSONObject: [
                "email": email.trimmingCharacters(in: .whitespaces), "password": password
            ])
            let data = try await send("auth/v1/token", method: "POST", query: [URLQueryItem(name: "grant_type", value: "password")],
                                      body: body, auth: false)
            try adopt(try JSONDecoder().decode(AuthReply.self, from: data), fallbackName: nil)
            loadStore()
            await loadMyName()
            await check()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Signs out. The Lounges and the sealing key stay on the device for the next sign-in.
    func signOut() {
        session = nil
        newEpoch()
        calls.calls.forEach { CallAlerts.cancel($0.id) }
        book = LoungeBook(); messages = []; trust = DeviceTrust(); calls = CrewCalls(); openRoomId = nil   // still on the device, for this account's next sign-in
        Keychain.delete(account: sessionAccount)
        setProfilePhoto(nil)
    }

    /// Nothing started before this may change anything after it.
    private func newEpoch() {
        epoch += 1
        checking = false; sendingNotices = false
        renewing?.cancel(); renewing = nil
        deviceKey = nil; keyPublished = false; nameLoaded = false; myKeys = []; myDevices = []; unopenable = []   // the key itself stays in the Keychain
    }

    /// Takes over a new session from the server's answer.
    private func adopt(_ reply: AuthReply, fallbackName: String?) throws {
        guard let access = reply.access_token, let refresh = reply.refresh_token, let user = reply.user else {
            throw JetStreamError.server("Jet-Stream did not return a session")
        }
        if session?.userId != user.id { newEpoch() }
        let name = user.user_metadata?.display_name ?? fallbackName ?? session?.displayName ?? user.email ?? "Me"
        session = Session(accessToken: access, refreshToken: refresh,
                          expiresAt: Date().addingTimeInterval(reply.expires_in ?? 3600),
                          userId: user.id, email: user.email ?? "", displayName: name,
                          username: session?.userId == user.id ? session?.username : nil)
        saveSession()
    }

    /// Reads this account's own name and @username.
    private func loadMyName() async {
        guard let me = myId else { return }
        if let data = try? await send("rest/v1/profiles", query: [
                URLQueryItem(name: "select", value: "display_name,username"), URLQueryItem(name: "id", value: "eq.\(me)")]),
           let row = try? JSONDecoder().decode([ProfileRow].self, from: data).first {
            if let name = row.display_name, !name.isEmpty { session?.displayName = name }
            session?.username = row.username
            saveSession()
        }
    }

    // MARK: Sealing keys (build 36)

    /// This device's key: made once per account, kept in the Keychain, its public half published to Jet-Stream.
    private func readyKey() async throws -> DeviceKey {
        guard let me = myId else { throw JetStreamError.notSignedIn }
        let account = "device-key-\(me)"
        let key: DeviceKey
        if let deviceKey { key = deviceKey }
        else if let saved = try Keychain.read(account: account) {
            // A failed read throws above. Only a key that is really gone is replaced, or messages waiting for it are lost.
            key = try DeviceKey(data: saved)
        } else {
            key = DeviceKey()
            try Keychain.store(key.data, account: account)
            guard try Keychain.read(account: account) == key.data else { throw Keychain.Failure(status: errSecIO) }
        }
        deviceKey = key
        if !keyPublished {
            let mine = try await publishedKeys(of: [me])[me] ?? []
            if !mine.contains(key.publicKey) {
                let body = try JSONSerialization.data(withJSONObject: [["user_id": me, "public_key": key.publicKey]])
                _ = try await send("rest/v1/device_keys", method: "POST", body: body, prefer: "return=minimal")
            }
            myKeys = mine.contains(key.publicKey) ? mine : mine + [key.publicKey]
            keyPublished = true
        }
        return key
    }

    /// The public keys of exactly these accounts. The server never lists accounts.
    private func publishedKeys(of ids: [String]) async throws -> [String: [String]] {
        guard !ids.isEmpty else { return [:] }
        let body = try JSONSerialization.data(withJSONObject: ["p_users": ids])
        let data = try await send("rest/v1/rpc/jetstream_device_keys", method: "POST", body: body)
        return Dictionary(grouping: try JSONDecoder().decode([DeviceKeyRow].self, from: data), by: \.user_id)
            .mapValues { $0.map(\.public_key) }
    }

    /// The devices to use for a person, out of the ones the server lists. A new one is set aside and pointed out.
    private func usableKeys(_ listed: [String], for id: String) -> [String] {
        let result = trust.use(listed, for: id)
        if result.isNew, let name = personName(id) {
            noticeMessage = "\(name) has a new device. It gets no messages until you allow it in the Lounge's people list."
        }
        return result.keys
    }

    /// Every key this person has now, accepted or waiting, for comparing security codes.
    func keys(of person: String) -> [String] { (trust.allowed[person] ?? []) + (trust.waiting[person] ?? []) }

    /// Allows a person's new device. What they missed since isn't sent again.
    /// Interaction I-40: Allow a person's new device.
    func allowDevices(of person: LoungeMember) async {
        do {
            let listed = try await publishedKeys(of: [person.id])[person.id] ?? []
            // Only what was on screen: something that appeared since needs its own yes.
            guard Set(listed).isSubset(of: Set(keys(of: person.id))) else {
                _ = usableKeys(listed, for: person.id)
                errorMessage = "\(person.shownName)'s devices just changed. Compare the new security code first."
                return
            }
            trust.allowNew(for: person.id, listed: listed)
            unopenable = []   // messages from the new device can be read now
            saveStore()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Reads the devices signed in to this account.
    func loadMyDevices() async {
        guard let me = myId, let mine = deviceKey?.publicKey else { return }
        guard let data = try? await send("rest/v1/device_keys", query: [
                  URLQueryItem(name: "select", value: "public_key,created_at"), URLQueryItem(name: "user_id", value: "eq.\(me)"),
                  URLQueryItem(name: "order", value: "created_at.asc")]),
              let rows = try? JSONDecoder().decode([MyDeviceRow].self, from: data) else { return }
        let dates = ISO8601DateFormatter(); dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        myDevices = rows.map { MyDevice(id: $0.public_key, since: dates.date(from: $0.created_at), isThis: $0.public_key == mine) }
        myKeys = rows.map(\.public_key)
    }

    /// Removes one of my other devices, for instance a lost phone. Nothing more is sealed for it.
    /// Interaction I-41: Remove one of your devices.
    func removeDevice(_ device: MyDevice) async {
        guard let me = myId, !device.isThis else { return }
        do {
            _ = try await send("rest/v1/device_keys", method: "DELETE", query: [
                URLQueryItem(name: "user_id", value: "eq.\(me)"), URLQueryItem(name: "public_key", value: "eq.\(device.id)")], prefer: "return=minimal")
            await loadMyDevices()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Someone's name and @username, if they are in one of my Lounges.
    private func personName(_ id: String) -> String? { book.rooms.lazy.compactMap { $0.member(id) }.first?.label }

    // MARK: People

    /// The account an exact @username belongs to, with the name on that account. Nil when there is none.
    private func account(username: String) async throws -> (id: String, name: String)? {
        let handle = Self.normalizedUsername(username)
        guard Self.isValidUsername(handle) else { return nil }
        let body = try JSONSerialization.data(withJSONObject: ["p_email": "@\(handle)"])
        let data = try await send("rest/v1/rpc/jetstream_find_user", method: "POST", body: body)
        guard let row = try JSONDecoder().decode([ProfileRow].self, from: data).first, let id = row.id else { return nil }
        return (id, row.display_name ?? handle)
    }

    /// Someone to invite, by exact @username. Nobody can browse a list of accounts.
    func findPerson(username: String) async -> LoungeMember? {
        do {
            guard let found = try await account(username: username) else {
                errorMessage = "No Avalon account has that @username. Check the spelling with them."
                return nil
            }
            guard found.id != myId else { errorMessage = "That's your own account"; return nil }
            return LoungeMember(id: found.id, name: found.name, username: Self.normalizedUsername(username), role: .passenger, checked: true)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Looks up people who appeared in a package: does the @username really belong to that account, and what
    /// name is on it? Until then their name is only the sender's word.
    private func checkPeople() async throws {
        for person in book.unchecked.prefix(20) {
            var name: String?
            if let username = person.username, let found = try await account(username: username), found.id == person.id { name = found.name }
            book.recordCheck(person.id, username: person.username, accountName: name)
        }
    }

    /// Build 42: looks up the people a package adds, before it is applied, so their names are never shown unchecked.
    /// Nothing is looked up for a package the rules will ignore anyway.
    private func lookUpPeople(in package: JetStreamPackage, from sender: String) async throws -> [String: String?] {
        guard let card = package.room else { return [:] }
        let room = book.room(package.thread)
        let people: [LoungeMember]
        switch package.kind {
        case .loungeInvite: people = card.members.filter { $0.id == sender }
        case .loungeRoster:
            guard let room, room.state == .joined, room.canManage(sender) || sender == room.hostId else { return [:] }
            people = card.members.filter { $0.id != myId && room.member($0.id)?.checked == nil }
        default: return [:]
        }
        var found: [String: String?] = [:]
        for person in people.prefix(LoungeBook.maxMembers) {
            var name: String?
            if let username = person.username, let account = try await account(username: username), account.id == person.id { name = account.name }
            found.updateValue(name, forKey: person.id)
        }
        return found
    }

    // MARK: Lounges (build 37)

    private var me: LoungeMember? {
        session.map { LoungeMember(id: $0.userId, name: $0.displayName, username: $0.username, role: .captain, joined: true, checked: true) }
    }

    /// Opens a Lounge with me as its Captain. Nobody else is in it until they accept an invitation.
    /// Interaction I-28: Open a Lounge.
    @discardableResult
    func openLounge(name: String, journeyTitle: String?, crewBayFor loungeId: String? = nil) -> String? {
        guard let me else { errorMessage = JetStreamError.notSignedIn.localizedDescription; return nil }
        guard me.username != nil else { errorMessage = "Your account needs an @username before you can invite people."; return nil }
        do {
            let room = try book.open(name: name, journeyTitle: journeyTitle, me: me, at: Date(), crewBayFor: loungeId)
            addLine("You opened this \(room.noun)", to: room.id)
            saveStore()
            return room.id
        } catch { errorMessage = error.localizedDescription; return nil }
    }

    /// What I'm asked to confirm before an invitation goes out.
    func inviteRequest(_ person: LoungeMember, as role: TowerRole, duty: CrewDuty? = nil, to room: LoungeRoom) -> HumanRequest {
        .inviteToLounge(person.id, person: person.label, role: role, roomId: room.id, room: room.name, by: myId ?? "", duty: duty)
    }

    /// Invites one person, once the person holding this device has confirmed it.
    /// Interaction I-29: Invite someone to a Lounge.
    func invite(_ person: LoungeMember, as role: TowerRole, duty: CrewDuty? = nil, to roomId: String, proof: HumanProof, gate: HumanGate) async {
        do {
            guard let me, let room = book.room(roomId) else { throw JetStreamError.notSignedIn }
            let others = room.presentMembers.map(\.id).filter { $0 != me.id }
            let listed = try book.inviting(person, as: role, to: roomId, by: me.id, duty: duty)
            try gate.check(proof, for: inviteRequest(person, as: role, duty: duty, to: room), now: Date())
            book.addInvited(listed, to: roomId)
            guard let updated = book.room(roomId) else { return }
            do {
                let sent = try await deliver(.invitation(to: listed, room: updated, by: me, at: Date()), to: [person.id])
                guard sent.missed.isEmpty else {
                    throw JetStreamError.server("\(person.label) needs to open the latest Avalon and sign in once before you can invite them.")
                }
            } catch {
                book.drop(person.id, from: roomId)   // the invitation never left
                throw error
            }
            addLine("You invited \(person.label) as \(listed.roleTitle)", to: roomId)
            book.add(LoungeNotice(roomId: roomId, kind: .loungeRoster, member: listed, to: others))
            saveStore()
            try? await sendNotices()   // kept and tried again if this fails
        } catch { errorMessage = error.localizedDescription }
    }

    /// What someone confirms before joining a Lounge.
    func joinRequest(_ room: LoungeRoom) -> HumanRequest {
        let mine = myId.flatMap(room.member)
        return .joinLounge(room.id, room: room.name, as: mine?.role ?? .passenger, invitation: mine?.invitation ?? "",
                           inviterId: room.inviterId ?? "", inviter: room.inviter?.label ?? "someone", by: myId ?? "", duty: mine?.duty)
    }

    /// Joins a Lounge, once confirmed. The inviter and the Captain are told; their list then brings the others, who
    /// are told on the next check. If the inviter can't be told, the invitation stays open.
    /// Interaction I-30: Join, decline or block.
    func accept(_ room: LoungeRoom, proof: HumanProof, gate: HumanGate) async {
        do {
            guard let me = myId, let current = book.room(room.id), let inviter = current.inviterId else { throw JetStreamError.notSignedIn }
            var trial = book
            try trial.join(room.id, me: me, at: Date())   // is it still open to me?
            // Against the invitation as it is now: if it changed while they were confirming, this refuses.
            try gate.check(proof, for: joinRequest(current), now: Date())
            try book.join(room.id, me: me, at: Date())
            do {
                let people = Array(Set([inviter, current.hostId]))
                let sent = try await deliver(.event(.loungeJoin, room: current, from: myName, member: current.member(me), at: Date()), to: people)
                guard !sent.missed.contains(inviter) else {
                    throw JetStreamError.server("\(current.inviter?.label ?? "The person who invited you") can't be reached yet. Try again when they've opened Avalon.")
                }
                book.markGreeted(people.filter { !sent.missed.contains($0) }, in: room.id)
            } catch {
                book.reopenInvitation(room.id, me: me)
                throw error
            }
            if current.isCrewBay { CallAlerts.askPermission() }
            addLine("You joined, invited by \(current.inviter?.label ?? "someone")", to: room.id)
            saveStore()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Declining (and blocking) needs no confirmation: saying no should always be easy.
    /// Interaction I-30: Join, decline or block.
    func decline(_ room: LoungeRoom, block: Bool = false) async {
        let people = Array(Set([room.inviterId, room.hostId].compactMap { $0 }))
        let mine = myId.flatMap(room.member)
        if block, let inviter = room.inviter { book.block(inviter) }
        book.forget(room.id)
        saveStore()
        // Blocking stays silent, so the person blocked isn't told.
        if !block { _ = try? await deliver(.event(.loungeDecline, room: room, from: myName, member: mine, at: Date()), to: people) }
    }

    /// Lets someone's invitations through again.
    func unblock(_ id: String) { book.unblock(id); saveStore() }

    /// Leaves a Lounge. If the Captain leaves, it closes for everyone.
    /// Interaction I-32: Leave, remove or close.
    func leave(_ roomId: String) async {
        guard let me = myId, let room = book.room(roomId), room.state == .joined else { return }
        do {
            // Closing also ends invitations nobody has answered yet.
            let people = (room.hostId == me ? room.members : room.presentMembers).map(\.id).filter { $0 != me }
            _ = try await deliver(.event(.loungeLeave, room: room, from: myName, member: room.member(me), at: Date()), to: people)
            book.leave(roomId, me: me)
            addLine(room.hostId == me ? "You closed this \(room.noun)" : "You left", to: roomId)
            saveStore()
            try? await sendNotices()   // passengers hear that nobody answers calls any more
        } catch { errorMessage = error.localizedDescription }
    }

    /// Removes someone. From that moment nothing more is sent to them. The others are told now, or as soon as this
    /// device is online again.
    /// Interaction I-32: Leave, remove or close.
    func remove(_ person: LoungeMember, from roomId: String) async {
        guard let me = myId, let room = book.room(roomId), room.canRemove(person.id, by: me) else { return }
        // Off this device's list first: from here on nothing more is sent to them.
        let everyone = Set(room.presentMembers.map(\.id)).union([person.id]).subtracting([me])
        book.drop(person.id, from: roomId)
        addLine("You removed \(person.label)", to: roomId)
        book.add(LoungeNotice(roomId: roomId, kind: .loungeRemove, member: person, to: Array(everyone)))
        saveStore()
        do { try await sendNotices() }
        catch { errorMessage = "\(person.shownName) was removed here. The others will be told as soon as this device is online." }
    }

    /// Asks the Captain and Co-Captains to invite someone.
    /// Interaction I-33: Suggest someone.
    func suggest(username: String, in roomId: String) async {
        guard let room = book.room(roomId), let person = await findPerson(username: username) else { return }
        do {
            _ = try await deliver(.event(.loungeSuggest, room: room, from: myName, member: person, at: Date()),
                                  to: room.joinedMembers.filter { $0.role.canCommit && $0.id != myId }.map(\.id))
            addLine("You suggested inviting \(person.label)", to: roomId)
            saveStore()
        } catch { errorMessage = error.localizedDescription }
    }

    // MARK: Crew Bay (build 47)

    /// Opens the Crew Bay of a Lounge I'm Captain of. The crew comes in by invitation, like anyone else.
    /// Interaction I-43: Open a Crew Bay.
    @discardableResult
    func openCrewBay(name: String, for lounge: LoungeRoom) -> String? {
        CallAlerts.askPermission()
        return openLounge(name: name, journeyTitle: lounge.journeyTitle, crewBayFor: lounge.id)
    }

    /// Calls the crew from a Lounge. Every crew device gets it now; each asks its person only when their turn comes.
    /// Interaction I-44: Call the crew.
    func callCrew(from loungeId: String, note: String, urgent: Bool) async -> Bool {
        do {
            guard let me = myId else { throw JetStreamError.notSignedIn }
            let call = try calls.calling(from: loungeId, note: note, urgent: urgent, me: me, name: myName, at: Date())
            var package = JetStreamPackage(kind: .crewCall, thread: call.bayId, fromName: myName, text: "", sentAt: call.openedAt)
            package.call = call
            let sent = try await deliver(package, to: call.rungs.map(\.id))
            guard !sent.rows.isEmpty else { throw JetStreamError.server("Nobody in the crew can be reached yet. They need to open the latest Avalon once.") }
            calls.add(call)
            addLine("You called the crew" + (urgent ? ", urgent" : "") + (call.note.isEmpty ? "" : ": \(call.note)"), to: loungeId)
            saveStore()
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    /// Answers a passenger's call. The passenger and the rest of the crew hear it.
    /// Interaction I-45: Answer a call.
    /// Interaction I-46: Take over a call.
    func answer(_ call: CrewCall, reply: CallReply, reason: String? = nil) async {
        do {
            guard let me = myId else { throw JetStreamError.notSignedIn }
            let answer = try calls.answering(call.id, reply: reply, reason: reason, me: me, at: Date())
            var package = JetStreamPackage(kind: .crewAnswer, thread: call.bayId, fromName: myName, text: "", sentAt: answer.at)
            package.callId = call.id; package.answer = answer
            let sent = try await deliver(package, to: ([call.callerId] + call.rungs.map(\.id)).filter { $0 != me })
            guard !sent.missed.contains(call.callerId) else { throw JetStreamError.server("\(call.callerName)'s device can't be reached right now. Try again in a moment.") }
            calls.record(answer, for: call.id)
            CallAlerts.cancel(call.id)
            addLine(answer.reason.map { "You took over \(call.callerName)'s call: \($0)" } ?? "You answered \(call.callerName): \(reply.title)", to: call.bayId)
            saveStore()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Cancels my own call.
    /// Interaction I-47: Cancel a call.
    func cancelCall(_ call: CrewCall) async {
        do {
            var package = JetStreamPackage(kind: .crewCancel, thread: call.bayId, fromName: myName, text: "", sentAt: Date())
            package.callId = call.id
            _ = try await deliver(package, to: call.rungs.map(\.id))
            calls.cancel(call.id, at: Date())
            addLine("You cancelled the call", to: call.loungeId)
            saveStore()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Sounds once for each open call when it is my turn, or sets a reminder for when my turn comes.
    private func soundForCalls() {
        guard let me = myId else { return }
        for call in calls.calls {
            guard call.isOpen, let turn = call.turn(of: me), call.callerId != me else {
                if calls.alerted.contains(call.id) { CallAlerts.cancel(call.id) }
                continue
            }
            guard !calls.alerted.contains(call.id) else { continue }
            CallAlerts.schedule(call.id, at: turn, urgent: call.urgent)
            calls.markAlerted(call.id)
            saveStore()
        }
    }

    /// Deletes a Lounge that is over, with its conversation, from this device.
    func forget(_ roomId: String) {
        book.forget(roomId)
        calls.forget(roomId)
        messages.removeAll { $0.thread == roomId }
        saveStore()
    }

    /// Clears a Lounge's unread count.
    func markRead(_ roomId: String) {
        guard (book.room(roomId)?.unread ?? 0) > 0 else { return }
        book.markRead(roomId)
        saveStore()
    }

    /// One Lounge's conversation.
    func messages(in roomId: String) -> [LoungeChatMessage] { messages.filter { $0.thread == roomId } }

    /// Messages from before Lounges had names. Read only.
    var earlierMessages: [LoungeChatMessage] { messages.filter { m in !book.rooms.contains { $0.id == m.thread } } }

    /// Build 42: sends what the others still have to be told. Whatever fails stays for the next check.
    private func sendNotices() async throws {
        guard !sendingNotices else { return }   // already on its way
        sendingNotices = true
        let started = epoch
        defer { if epoch == started { sendingNotices = false } }
        // Build 47: the Captain's lists for the call button follow who is in the two rooms.
        if let me = myId {
            let lists = calls.refreshBoards(book: book, me: me)
            if !lists.isEmpty { lists.forEach { book.add($0) }; saveStore() }
        }
        for notice in book.notices ?? [] {
            guard let room = book.room(notice.roomId) else { book.sent(notice.id); continue }
            var package = JetStreamPackage.event(notice.kind, room: room, from: myName, member: notice.member,
                                                 withCard: notice.kind == .loungeRoster, at: Date())
            if notice.kind == .callBoard { package.board = calls.board(toRoom: notice.roomId) }
            if let id = notice.messageId {
                guard let message = messages.first(where: { $0.id == id }) else { book.sent(notice.id); continue }
                package = try .lounge(text: message.text, from: myName, thread: room.id, threadTitle: room.name, at: message.at)
            }
            let sent = try await deliver(package, to: notice.to)
            if let i = messages.firstIndex(where: { $0.id == notice.messageId }) { messages[i].rowIds += sent.rows }
            book.sent(notice.id)
            saveStore()
        }
        // Newcomers and members introduce themselves, so each hears it from the person's own device.
        guard let me = myId else { return }
        for (room, people) in book.greetings(me: me) {
            let sent = try await deliver(.event(.loungeJoin, room: room, from: myName, member: room.member(me), at: Date()), to: people)
            book.markGreeted(people.filter { !sent.missed.contains($0) }, in: room.id)
            saveStore()
        }
    }

    /// Build 42: what follows from someone answering: the Captain shares the list, and messages they missed go out.
    private func followUp(_ package: JetStreamPackage, from sender: String, before: LoungeRoom?, me: String) {
        guard let before, before.state == .joined, let room = book.room(before.id) else { return }
        let was = before.member(sender), now = room.member(sender)
        if now?.joined == true, was?.joined != true {
            if let since = was?.listedAt {
                // Sent while they were listed but hadn't confirmed yet.
                for message in messages where message.thread == room.id && message.mine && message.system != true && message.at >= since {
                    book.add(LoungeNotice(roomId: room.id, kind: .lounge, to: [sender], messageId: message.id))
                }
            } else if package.kind == .loungeJoin, room.canManage(me) {
                book.add(LoungeNotice(roomId: room.id, kind: .loungeRoster, to: [sender]))
                if room.hostId == me {
                    book.add(LoungeNotice(roomId: room.id, kind: .loungeRoster, to: room.presentMembers.map(\.id).filter { $0 != me && $0 != sender }))
                }
            }
        }
        if package.kind == .loungeDecline, room.hostId == me, let was, now == nil {
            book.add(LoungeNotice(roomId: room.id, kind: .loungeDecline, member: was, to: room.presentMembers.map(\.id).filter { $0 != me }))
        }
    }

    /// Adds a note about the Lounge itself to the conversation.
    private func addLine(_ text: String, to roomId: String, id: String = UUID().uuidString, at: Date = Date()) {
        guard !messages.contains(where: { $0.id == id }) else { return }
        messages.append(LoungeChatMessage(id: id, thread: roomId, fromId: "", fromName: "", text: text, at: at, mine: false, system: true))
    }

    // MARK: Sending

    /// To the joined members of one Lounge and nobody else. False when nothing was sent, so the text can be kept.
    /// Interaction I-31: Talk in a Lounge.
    func sendLounge(_ text: String, to roomId: String) async -> Bool {
        do {
            guard let me = myId, let room = book.room(roomId) else { throw JetStreamError.notSignedIn }
            guard room.state == .joined else { return false }
            let people = room.joinedMembers.map(\.id).filter { $0 != me }
            // People the Captain lists as joined get it once their own device confirms (see followUp).
            guard room.presentMembers.count > 1 else { errorMessage = "Nobody else has joined \(room.name) yet."; return false }
            let package = try JetStreamPackage.lounge(text: text, from: myName, thread: room.id, threadTitle: room.name, at: Date())
            let sent = try await deliver(package, to: people)
            let missed = sent.missed.map { personName($0) ?? "someone" }
            if !missed.isEmpty { errorMessage = "Not sent to \(missed.joined(separator: ", ")). They need to open the latest Avalon once first, or you need to allow their new device in the people list." }
            guard !sent.rows.isEmpty || people.isEmpty else { return false }
            messages.append(LoungeChatMessage(id: UUID().uuidString, thread: room.id, threadTitle: room.name,
                                              fromId: me, fromName: myName, text: package.text, at: package.sentAt,
                                              mine: true, rowIds: sent.rows, missed: missed.isEmpty ? nil : missed))
            saveStore()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Seals one copy per person (build 36) and sends them in a single request. `missed` have no device key yet.
    /// Interaction I-26: Seal and send a package.
    private func deliver(_ package: JetStreamPackage, to people: [String]) async throws -> (rows: [String], missed: [String]) {
        guard let me = myId else { throw JetStreamError.notSignedIn }
        guard !people.isEmpty else { return ([], []) }
        let key = try await readyKey()
        let keys = try await publishedKeys(of: people)
        var rows: [[String: String]] = []
        var missed: [String] = []
        for person in people {
            let theirs = usableKeys(keys[person] ?? [], for: person)
            guard !theirs.isEmpty else { missed.append(person); continue }
            rows.append(["recipient_id": person,
                         "yaml_body": try JetStreamSeal.seal(package, from: key, sender: me, recipient: person, recipientKeys: theirs)])
            trust.meet(person, with: theirs)
        }
        guard !rows.isEmpty else { return ([], missed) }
        let data = try await send("rest/v1/messages", method: "POST", body: try JSONSerialization.data(withJSONObject: rows),
                                  prefer: "return=representation")
        return (try JSONDecoder().decode([IdRow].self, from: data).map(\.id), missed)
    }

    // MARK: Update check

    /// Pulls my unapplied packages, lets the LoungeBook decide what each may do, and refreshes delivery ticks.
    /// Packages of a kind this build does not know are left waiting for a newer build.
    /// Interaction I-27: Check for packages and open them.
    func check() async {
        guard let me = myId, !checking else { return }
        if storeLocked { loadStore() }
        guard !storeLocked else { return }   // the device was locked; nothing may be written over what is saved
        checking = true
        let started = epoch
        defer { if epoch == started { checking = false; lastCheck = Date() } }
        do {
            // Sessions saved by earlier builds could lose the @username; invitations need it.
            if session?.username == nil, !nameLoaded { nameLoaded = true; await loadMyName() }
            // Build 36: also publishes this device's key, so others can write to it.
            let key = try await readyKey()
            // Build 43: what this device hasn't dealt with, so each of an account's devices gets every message.
            let data = try await send("rest/v1/rpc/jetstream_waiting", method: "POST",
                                      body: try JSONSerialization.data(withJSONObject: ["p_device": key.publicKey]))
            let rows = try JSONDecoder().decode([MessageRow].self, from: data).filter { !unopenable.contains($0.id) }
            let senderKeys = try await publishedKeys(of: Array(Set(rows.map(\.sender_id))))
            var handled: [String] = []    // dealt with on this device
            var accepted: [String] = []   // and actually received, so the sender sees "delivered"
            for row in rows {
                let package: JetStreamPackage
                let listed = senderKeys[row.sender_id] ?? []
                do {
                    package = try JetStreamSeal.open(row.yaml_body, with: key, sender: row.sender_id, recipient: me,
                                                     senderKeys: usableKeys(listed, for: row.sender_id))
                } catch {
                    if error as? SealError == .notForThisDevice { handled.append(row.id); continue }
                    // From a device I haven't allowed yet: it waits, unread. usableKeys has said so.
                    if error as? SealError == .unknownSender, trust.waiting[row.sender_id] != nil { continue }
                    // Left on the server, for instance for a newer build.
                    unopenable.insert(row.id)
                    // Only about people I know: a stranger can't make alerts appear here.
                    if error as? SealError == .cannotOpen || error as? SealError == .unknownSender, let name = personName(row.sender_id) {
                        errorMessage = "A message from \(name) couldn't be opened. \(error.localizedDescription)"
                    }
                    continue
                }
                guard !messages.contains(where: { $0.id == row.id }) else { handled.append(row.id); accepted.append(row.id); continue }
                // The same sealed package under another number: someone replayed it.
                guard book.isNew(package, from: row.sender_id) else { handled.append(row.id); continue }
                // Without the lookups the names can't be trusted: stop here and try the rest on the next check.
                guard let verified = try? await lookUpPeople(in: package, from: row.sender_id) else { break }
                handled.append(row.id)
                book.remember(package, from: row.sender_id)
                let outcome: LoungeOutcome
                if package.isAboutCalls {
                    outcome = calls.receive(package, from: row.sender_id, me: me, book: book, at: Date())
                    if case .line(let room, _) = outcome, room != openRoomId { book.markUnread(room) }
                } else {
                    let before = book.room(package.thread)
                    outcome = book.receive(package, from: row.sender_id, me: me, at: Date(), verified: verified)
                    followUp(package, from: row.sender_id, before: before, me: me)
                }
                if outcome != .ignored { accepted.append(row.id); trust.meet(row.sender_id, with: listed) }
                switch outcome {
                case .message(let room):
                    messages.append(LoungeChatMessage(id: row.id, thread: room, threadTitle: package.threadTitle,
                                                      fromId: row.sender_id, fromName: book.room(room)?.member(row.sender_id)?.shownName ?? "Someone",
                                                      text: package.text, at: package.sentAt, mine: false))
                    if room == openRoomId { book.markRead(room) }
                case .line(let room, let text):
                    addLine(text, to: room, id: row.id, at: package.sentAt)
                case .invitation, .updated, .ignored:
                    break
                }
            }
            guard epoch == started else { return }
            if !handled.isEmpty {
                messages.sort { $0.at < $1.at }
                // Only what is safely on this device counts as received.
                guard saveStore() else { loadStore(); return }
                try await markReceived(handled, accepted: accepted, device: key.publicKey)
            }
            soundForCalls()
            try await sendNotices()
            if !book.unchecked.isEmpty {
                try await checkPeople()
                saveStore()
            }
            try await refreshDelivery()
        } catch {
            // A failed background check stays quiet; the next one retries. Only sign-in problems surface.
            if case JetStreamError.notSignedIn = error { errorMessage = error.localizedDescription }
        }
    }

    /// Tells the server this device has dealt with these packages, and which ones were really received.
    private func markReceived(_ ids: [String], accepted: [String], device: String) async throws {
        _ = try await send("rest/v1/message_receipts", method: "POST",
                           query: [URLQueryItem(name: "on_conflict", value: "message_id,device_key")],
                           body: try JSONSerialization.data(withJSONObject: ids.map { ["message_id": $0, "device_key": device] }),
                           prefer: "return=minimal,resolution=ignore-duplicates")
        guard !accepted.isEmpty else { return }
        let body = try JSONSerialization.data(withJSONObject: [
            "status": "applied", "applied_at": ISO8601DateFormatter().string(from: Date())
        ])
        _ = try await send("rest/v1/messages", method: "PATCH",
                           query: [URLQueryItem(name: "id", value: "in.(\(accepted.joined(separator: ",")))")],
                           body: body, prefer: "return=minimal")
    }

    /// For my own messages still waiting on someone: how many recipients have applied them.
    private func refreshDelivery() async throws {
        let waiting = messages.filter { $0.mine && $0.deliveredCount < $0.rowIds.count }
        let ids = waiting.flatMap(\.rowIds)
        guard !ids.isEmpty else { return }
        let data = try await send("rest/v1/messages", query: [
            URLQueryItem(name: "select", value: "id"),
            URLQueryItem(name: "status", value: "eq.applied"),
            URLQueryItem(name: "id", value: "in.(\(ids.joined(separator: ",")))")
        ])
        let applied = Set(try JSONDecoder().decode([IdRow].self, from: data).map(\.id))
        var changed = false
        for i in messages.indices where messages[i].mine {
            let count = messages[i].rowIds.filter { applied.contains($0) }.count
            if count > messages[i].deliveredCount { messages[i].deliveredCount = count; changed = true }
        }
        if changed { saveStore() }
    }

    // MARK: Public flight lists (build 48)

    /// Where a list can be read by anyone. Kept apart from messages.
    nonisolated static func flightListAddress(_ listId: String) -> URL {
        JetStreamConfig.url.appending(path: "storage/v1/object/public/flight-lists/\(listId).json")
    }

    /// Puts a list on the web. The server checks that this airport may publish and that every flight is public, and
    /// fills in the seats that are really left.
    /// Interaction I-48: Publish flights.
    func publishFlights(_ list: FlightList, listId: String, proof: HumanProof, gate: HumanGate) async throws {
        guard let me = myId else { throw JetStreamError.notSignedIn }
        guard let problem = list.problems().first else {
            // The confirmation covers exactly these words, at this address.
            try gate.check(proof, for: .publishFlights(list, to: Self.flightListAddress(listId).absoluteString, by: me), now: Date())
            let body = try JSONSerialization.jsonObject(with: try list.json())
            _ = try await publishing("functions/v1/flights", ["action": "publish", "list": listId, "body": body])
            return
        }
        throw TowerError.invalid(problem)
    }

    /// Takes a list off the web.
    /// Interaction I-49: Take flights off the web.
    func unpublishFlights(listId: String) async throws { _ = try await publishing("functions/v1/flights", ["action": "remove", "list": listId]) }

    /// Build 51: asks whether an airport may publish under this name. Answers with where the request stands.
    /// Interaction I-54: Ask to publish.
    func askToPublish(listId: String, name: String) async throws -> PublishStatus {
        let data = try await publishing("rest/v1/rpc/publish_ask", ["p_id": listId, "p_name": name])
        return try JSONDecoder().decode(PublishStatus.self, from: data)
    }

    /// Where my airport's request stands. Nil when it hasn't asked.
    func publishState(listId: String) async throws -> PublishState? {
        try JSONDecoder().decode([PublishState].self, from: try await publishing("rest/v1/rpc/publish_state", ["p_id": listId])).first
    }

    /// True when this account decides which airports may publish.
    func isPublishOperator() async -> Bool {
        (try? await publishing("rest/v1/rpc/is_publish_operator", [:])).flatMap { try? JSONDecoder().decode(Bool.self, from: $0) } ?? false
    }

    /// For operators: every airport that asked.
    func publishRequests() async throws -> [PublishRequest] {
        try JSONDecoder().decode([PublishRequest].self, from: try await publishing("rest/v1/rpc/publish_requests", [:]))
    }

    /// For operators: the decision. Stopping an airport takes its list off the web.
    /// Interaction I-55: Decide who may publish.
    func decidePublisher(_ request: PublishRequest, status: PublishStatus, proof: HumanProof, gate: HumanGate) async throws {
        guard let me = myId else { throw JetStreamError.notSignedIn }
        try gate.check(proof, for: .decidePublisher(request.id, name: request.airport_name, status: status.rawValue, by: me), now: Date())
        _ = try await publishing("functions/v1/flights", ["action": "decide", "list": request.id, "name": request.airport_name, "status": status.rawValue])
    }

    /// One request about publishing. The server makes the decision and says why when it refuses.
    private func publishing(_ path: String, _ body: [String: Any]) async throws -> Data {
        do { return try await send(path, method: "POST", body: try JSONSerialization.data(withJSONObject: body)) }
        catch JetStreamError.server(let message) {
            if ["could not find the function", "function was not found", "function not found"].contains(where: { message.localizedCaseInsensitiveContains($0) }) {
                throw JetStreamError.server("Publishing isn't switched on on the server yet.")
            }
            throw JetStreamError.server(message)
        }
    }

    // MARK: Payments (build 49)

    /// Where Stripe sends an airport's notices.
    nonisolated static func noticeAddress(_ accountId: String) -> URL {
        JetStreamConfig.url.appending(path: "functions/v1/stripe-webhook").appending(queryItems: [URLQueryItem(name: "account", value: accountId)])
    }

    /// One call to a payments function on the server.
    private func payments(_ name: String, _ body: [String: String], auth: Bool = true) async throws -> Data {
        do { return try await send("rest/v1/rpc/\(name)", method: "POST", body: try JSONSerialization.data(withJSONObject: body), auth: auth) }
        catch JetStreamError.server(let message) {
            if message.localizedCaseInsensitiveContains("could not find the function") { throw JetStreamError.server("Payments aren't switched on on the server yet.") }
            throw JetStreamError.server(message)
        }
    }

    /// Hands Stripe's signing secret to the server, which encrypts it. It isn't kept on this device.
    /// Interaction I-51: Connect Stripe.
    func connectPayments(_ accountId: String, signingSecret: String) async throws {
        _ = try await payments("payment_account_save", ["p_account": accountId, "p_secret": signingSecret.trimmingCharacters(in: .whitespacesAndNewlines)])
    }

    /// Whether an airport of mine is connected, and when Stripe last got through.
    func paymentsStatus(_ accountId: String) async throws -> (connected: Bool, lastNotice: Date?) {
        let row = try JSONDecoder().decode([PaymentAccountRow].self, from: try await payments("payment_account_status", ["p_account": accountId])).first
        let dates = ISO8601DateFormatter(); dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return (row?.connected == true, row?.last_notice_at.flatMap(dates.date(from:)))
    }

    /// Forgets the signing secret and this airport's tickets on the server.
    func disconnectPayments(_ accountId: String) async throws { _ = try await payments("payment_account_remove", ["p_account": accountId]) }

    /// Asks whether a ticket was paid. Only its fingerprint is sent, without an account.
    func ticketStatus(_ ticket: FlightTicket) async throws -> (status: String?, test: Bool) {
        let data = try await payments("ticket_status", ["p_account": ticket.account.id, "p_ticket": ticket.fingerprint], auth: false)
        let row = try JSONDecoder().decode([TicketAnswer].self, from: data).first
        return (row?.status, row?.test ?? ticket.isTest)
    }

    // MARK: HTTPS

    /// One HTTPS request to the server. Everything Jet-Stream does goes through here.
    private func send(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
                      auth: Bool = true, prefer: String? = nil, headers: [String: String] = [:]) async throws -> Data {
        var components = URLComponents(url: JetStreamConfig.url.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            components.queryItems = query
            // A plus sign would arrive as a space; device keys contain them.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue(JetStreamConfig.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        // Build 43: an answer that arrives after signing out or switching accounts belongs to nobody here.
        let started = epoch
        if auth { request.setValue("Bearer \(try await validAccessToken())", forHTTPHeaderField: "Authorization") }
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard !auth || epoch == started else { throw JetStreamError.accountChanged }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw JetStreamError.server(Self.serverMessage(data) ?? "Jet-Stream error \(code)")
        }
        return data
    }

    /// The sign-in token, renewed when it is about to expire.
    private func validAccessToken() async throws -> String {
        guard let current = session else { throw JetStreamError.notSignedIn }
        if current.expiresAt.timeIntervalSinceNow > 60 { return current.accessToken }
        // Several requests can need this at once; the renewal code works only once.
        if let renewing { return try await renewing.value }
        let started = epoch
        let task = Task { try await renew(current, started: started) }
        renewing = task
        defer { if epoch == started { renewing = nil } }
        return try await task.value
    }

    /// Renews one sign-in. Does nothing to an account that has been switched since.
    private func renew(_ current: Session, started: Int) async throws -> String {
        do {
            let body = try JSONSerialization.data(withJSONObject: ["refresh_token": current.refreshToken])
            let data = try await send("auth/v1/token", method: "POST",
                                      query: [URLQueryItem(name: "grant_type", value: "refresh_token")], body: body, auth: false)
            guard epoch == started else { throw JetStreamError.accountChanged }
            try adopt(try JSONDecoder().decode(AuthReply.self, from: data), fallbackName: current.displayName)
            return session?.accessToken ?? current.accessToken
        } catch JetStreamError.server(_) {
            guard epoch == started else { throw JetStreamError.accountChanged }
            // The refresh was refused (expired or revoked). A network blip just retries next check.
            signOut()
            throw JetStreamError.notSignedIn
        }
    }

    /// The server's own words for an error, if it gave any.
    private static func serverMessage(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["msg", "error_description", "message", "error"] {
            if let text = object[key] as? String, !text.isEmpty { return text }
        }
        return nil
    }

    // MARK: Local storage

    /// What is written to disk for one account.
    private struct Store: Codable {
        var book: LoungeBook
        /// Before build 43.
        var keys: [String: [String]]?
        var trust: DeviceTrust?
        var messages: [LoungeChatMessage]
        /// Build 47.
        var calls: CrewCalls?
    }

    /// How build 36 and earlier saved messages.
    private struct OldStore: Codable { var messages: [LoungeChatMessage] }

    /// Keeps the sign-in in the Keychain.
    private func saveSession() {
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        try? Keychain.store(data, account: sessionAccount)   // if this fails, they sign in again next time
    }

    /// The saved file exists but the device is locked, so it can't be opened yet.
    private var storeLocked: Bool { storeURL.map(SavedFile.isLocked) ?? false }

    /// Writes this account's Lounges and messages to its own protected file. False, with a message, if that failed.
    @discardableResult
    private func saveStore() -> Bool {
        guard let storeURL else { return false }
        do {
            try SavedFile.writeJSON(Store(book: book, trust: trust, messages: messages, calls: calls), to: storeURL, options: .completeFileProtection)
            return true
        } catch {
            errorMessage = "Your Lounges couldn't be saved on this device. \(error.localizedDescription)"
            return false
        }
    }

    /// Reads them back, moving messages from build 36 and earlier.
    private func loadStore() {
        book = LoungeBook(); messages = []; trust = DeviceTrust(); calls = CrewCalls()
        guard let storeURL else { return }
        if let store = SavedFile.loadJSON(Store.self, from: storeURL) {
            book = store.book; messages = store.messages
            trust = store.trust ?? DeviceTrust(allowed: store.keys ?? [:])
            calls = store.calls ?? CrewCalls()
            return
        }
        guard !storeLocked, !FileManager.default.fileExists(atPath: storeURL.path) else {
            if !storeLocked { errorMessage = "Your saved Lounges couldn't be read. A copy was kept on this device, and Avalon starts a new list." }
            return
        }
        // Build 36 and earlier kept one file for whoever was signed in. It goes only to the account that wrote it.
        guard let old = SavedFile.loadJSON(OldStore.self, from: oldStoreURL),
              old.messages.contains(where: { $0.mine && $0.fromId == myId }) else { return }
        messages = old.messages   // to read; everyone is invited afresh
        // The old file goes only once the new one is written and reads back.
        if saveStore(), SavedFile.loadJSON(Store.self, from: storeURL)?.messages.count == old.messages.count {
            try? FileManager.default.removeItem(at: oldStoreURL)
        }
    }
}

/// One device signed in to my account.
struct MyDevice: Identifiable, Hashable {
    /// Its public key.
    var id: String
    var since: Date?
    var isThis: Bool
}

// MARK: - Wire formats (Supabase field names)

/// The server's answer to signing up or in.
private struct AuthReply: Decodable {
    /// The account in that answer.
    struct User: Decodable {
        /// The name given at sign-up.
        struct Meta: Decodable { var display_name: String? }
        var id: String
        var email: String?
        var user_metadata: Meta?
    }
    var access_token: String?
    var refresh_token: String?
    var expires_in: Double?
    var user: User?
}

/// An account's public name, as the server sends it.
private struct ProfileRow: Decodable {
    var id: String?
    var display_name: String?
    var username: String?
}

/// One waiting package. `yaml_body` is sealed.
private struct MessageRow: Decodable {
    var id: String
    var sender_id: String
    var yaml_body: String
}

/// One device's public key.
private struct DeviceKeyRow: Decodable {
    var user_id: String
    var public_key: String
}

/// One of my own devices, as the server lists it.
private struct MyDeviceRow: Decodable {
    var public_key: String
    var created_at: String
}

/// Build 51: whether an airport may publish.
enum PublishStatus: String, Codable { case pending, approved, refused, suspended }

/// Where my own airport stands.
struct PublishState: Decodable, Equatable {
    var status: PublishStatus
    var airport_name: String
    var live: Bool
    /// Per flight: how many more seats were sold than there were.
    var oversold: [String: Int]
}

/// One airport that asked, for an operator.
struct PublishRequest: Decodable, Identifiable {
    var id: String
    var airport_name: String
    var status: PublishStatus
    var username: String?
    var live: Bool
}

/// Whether an airport's payments are connected.
private struct PaymentAccountRow: Decodable { var connected: Bool?; var last_notice_at: String? }

/// What the server knows about one ticket.
private struct TicketAnswer: Decodable { var status: String?; var test: Bool? }

/// The id of a stored package.
private struct IdRow: Decodable { var id: String }

// MARK: - Keychain (the Jet-Stream session never sits in plain files)

/// Apple's protected storage for the session and the private keys.
enum Keychain {
    private static let service = "studio.hcs.avalon.jetstream"

    /// What identifies one Keychain item.
    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// Why the Keychain couldn't be used. Not the same as an item that isn't there.
    struct Failure: LocalizedError {
        var status: OSStatus
        var errorDescription: String? { "This device's protected storage couldn't be used (\(status)). Unlock the device and try again." }
    }

    /// Stores or replaces an item. It never leaves this device. If this fails, what was there stays.
    static func store(_ data: Data, account: String) throws {
        let status = SecItemUpdate(base(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw Failure(status: status) }
        var item = base(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }

    /// Reads an item back. Nil only when there is none; anything else that goes wrong is an error.
    static func read(account: String) throws -> Data? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Failure(status: status) }
        return data
    }

    /// Reads an item when it doesn't matter why it isn't available.
    static func load(account: String) -> Data? { (try? read(account: account)) ?? nil }

    /// Removes an item.
    static func delete(account: String) {
        SecItemDelete(base(account) as CFDictionary)
    }
}
