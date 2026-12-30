// Map
// Does: Messages between people: the account, this device's sealing key, Lounges, sending, and checking for new packages.
// Domain: JetStreamPackage, LoungeBook, LoungeRoom, LoungeMember, LoungeNotice, DeviceKey
// Interactions: I-25, I-26, I-27, I-28, I-29, I-30, I-31, I-32, I-33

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
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in to Jet-Stream first"
        case .server(let message): return message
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
    /// The device keys seen per person (build 36). A change is pointed out, since it could be a swapped key.
    private(set) var knownKeys: [String: [String]] = [:]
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
        deviceKey = nil; keyPublished = false; nameLoaded = false; myKeys = []; unopenable = []   // the key itself stays in the Keychain
        book = LoungeBook(); messages = []; knownKeys = [:]; openRoomId = nil   // still on the device, for this account's next sign-in
        Keychain.delete(account: sessionAccount)
        setProfilePhoto(nil)
    }

    /// Takes over a new session from the server's answer.
    private func adopt(_ reply: AuthReply, fallbackName: String?) throws {
        guard let access = reply.access_token, let refresh = reply.refresh_token, let user = reply.user else {
            throw JetStreamError.server("Jet-Stream did not return a session")
        }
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
        let key = deviceKey ?? Keychain.load(account: account).flatMap { try? DeviceKey(data: $0) } ?? DeviceKey()
        if deviceKey == nil {
            Keychain.save(key.data, account: account)
            deviceKey = key
        }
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

    /// Remembers a person's keys and says so when they changed.
    private func noteKeys(_ keys: [String], for id: String) {
        guard !keys.isEmpty, Set(knownKeys[id] ?? []) != Set(keys) else { return }
        if let known = knownKeys[id], !Set(keys).subtracting(known).isEmpty, let name = personName(id) {
            noticeMessage = "\(name) is using a new device. If you didn't expect that, compare security codes in the Lounge's people list."
        }
        knownKeys[id] = keys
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
    func openLounge(name: String, journeyTitle: String?) -> String? {
        guard let me else { errorMessage = JetStreamError.notSignedIn.localizedDescription; return nil }
        guard me.username != nil else { errorMessage = "Your account needs an @username before you can invite people."; return nil }
        do {
            let room = try book.open(name: name, journeyTitle: journeyTitle, me: me, at: Date())
            addLine("You opened this Lounge", to: room.id)
            saveStore()
            return room.id
        } catch { errorMessage = error.localizedDescription; return nil }
    }

    /// What I'm asked to confirm before an invitation goes out.
    func inviteRequest(_ person: LoungeMember, as role: TowerRole, to room: LoungeRoom) -> HumanRequest {
        .inviteToLounge(person.id, person: person.label, role: role, roomId: room.id, room: room.name, by: myId ?? "")
    }

    /// Invites one person, once the person holding this device has confirmed it.
    /// Interaction I-29: Invite someone to a Lounge.
    func invite(_ person: LoungeMember, as role: TowerRole, to roomId: String, proof: HumanProof, gate: HumanGate) async {
        do {
            guard let me, let room = book.room(roomId) else { throw JetStreamError.notSignedIn }
            let others = room.presentMembers.map(\.id).filter { $0 != me.id }
            let listed = try book.inviting(person, as: role, to: roomId, by: me.id)
            try gate.check(proof, for: inviteRequest(person, as: role, to: room), now: Date())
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
            addLine("You invited \(person.label) as \(role.title)", to: roomId)
            book.add(LoungeNotice(roomId: roomId, kind: .loungeRoster, member: listed, to: others))
            saveStore()
            try? await sendNotices()   // kept and tried again if this fails
        } catch { errorMessage = error.localizedDescription }
    }

    /// What someone confirms before joining a Lounge.
    func joinRequest(_ room: LoungeRoom) -> HumanRequest {
        let mine = myId.flatMap(room.member)
        return .joinLounge(room.id, room: room.name, as: mine?.role ?? .passenger, invitation: mine?.invitation ?? "",
                           inviterId: room.inviterId ?? "", inviter: room.inviter?.label ?? "someone", by: myId ?? "")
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
            addLine(room.hostId == me ? "You closed this Lounge" : "You left", to: roomId)
            saveStore()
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

    /// Deletes a Lounge that is over, with its conversation, from this device.
    func forget(_ roomId: String) {
        book.forget(roomId)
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
        defer { sendingNotices = false }
        for notice in book.notices ?? [] {
            guard let room = book.room(notice.roomId) else { book.sent(notice.id); continue }
            var package = JetStreamPackage.event(notice.kind, room: room, from: myName, member: notice.member,
                                                 withCard: notice.kind == .loungeRoster, at: Date())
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
            if !missed.isEmpty { errorMessage = "Not sent to \(missed.joined(separator: ", ")). They need to open the latest Avalon once first." }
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
            guard let theirs = keys[person], !theirs.isEmpty else { missed.append(person); continue }
            rows.append(["recipient_id": person,
                         "yaml_body": try JetStreamSeal.seal(package, from: key, sender: me, recipient: person, recipientKeys: theirs)])
            noteKeys(theirs, for: person)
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
        checking = true
        defer { checking = false; lastCheck = Date() }
        do {
            let data = try await send("rest/v1/messages", query: [
                URLQueryItem(name: "select", value: "id,sender_id,yaml_body"),
                URLQueryItem(name: "recipient_id", value: "eq.\(me)"),
                URLQueryItem(name: "status", value: "eq.sent"),
                URLQueryItem(name: "order", value: "created_at.asc")
            ])
            // Sessions saved by earlier builds could lose the @username; invitations need it.
            if session?.username == nil, !nameLoaded { nameLoaded = true; await loadMyName() }
            // Build 36: also publishes this device's key, so others can write to it.
            let key = try await readyKey()
            let rows = try JSONDecoder().decode([MessageRow].self, from: data).filter { !unopenable.contains($0.id) }
            let senderKeys = try await publishedKeys(of: Array(Set(rows.map(\.sender_id))))
            var handled: [String] = []
            for row in rows {
                let package: JetStreamPackage
                do {
                    package = try JetStreamSeal.open(row.yaml_body, with: key, sender: row.sender_id, recipient: me,
                                                     senderKeys: senderKeys[row.sender_id] ?? [])
                } catch {
                    // Left on the server for the device it was sealed for (or a newer build).
                    unopenable.insert(row.id)
                    // Only about people I know: a stranger can't make alerts appear here.
                    if error as? SealError == .cannotOpen || error as? SealError == .unknownSender, let name = personName(row.sender_id) {
                        errorMessage = "A message from \(name) couldn't be opened. \(error.localizedDescription)"
                    }
                    continue
                }
                guard !messages.contains(where: { $0.id == row.id }) else { handled.append(row.id); continue }
                // Without the lookups the names can't be trusted: stop here and try the rest on the next check.
                guard let verified = try? await lookUpPeople(in: package, from: row.sender_id) else { break }
                handled.append(row.id)
                let before = book.room(package.thread)
                let outcome = book.receive(package, from: row.sender_id, me: me, at: Date(), verified: verified)
                followUp(package, from: row.sender_id, before: before, me: me)
                switch outcome {
                case .message(let room):
                    messages.append(LoungeChatMessage(id: row.id, thread: room, threadTitle: package.threadTitle,
                                                      fromId: row.sender_id, fromName: book.room(room)?.member(row.sender_id)?.shownName ?? "Someone",
                                                      text: package.text, at: package.sentAt, mine: false))
                    noteKeys(senderKeys[row.sender_id] ?? [], for: row.sender_id)
                    if room == openRoomId { book.markRead(room) }
                case .line(let room, let text):
                    addLine(text, to: room, id: row.id, at: package.sentAt)
                case .invitation, .updated, .ignored:
                    break
                }
            }
            if !handled.isEmpty {
                messages.sort { $0.at < $1.at }
                saveStore()
                try await markApplied(handled)
            }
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

    /// Tells the server these packages arrived, so they aren't sent again.
    private func markApplied(_ ids: [String]) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "status": "applied", "applied_at": ISO8601DateFormatter().string(from: Date())
        ])
        _ = try await send("rest/v1/messages", method: "PATCH",
                           query: [URLQueryItem(name: "id", value: "in.(\(ids.joined(separator: ",")))")],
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

    // MARK: HTTPS

    /// One HTTPS request to the server. Everything Jet-Stream does goes through here.
    private func send(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
                      auth: Bool = true, prefer: String? = nil) async throws -> Data {
        var components = URLComponents(url: JetStreamConfig.url.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue(JetStreamConfig.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if auth { request.setValue("Bearer \(try await validAccessToken())", forHTTPHeaderField: "Authorization") }
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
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
        do {
            let body = try JSONSerialization.data(withJSONObject: ["refresh_token": current.refreshToken])
            let data = try await send("auth/v1/token", method: "POST",
                                      query: [URLQueryItem(name: "grant_type", value: "refresh_token")], body: body, auth: false)
            try adopt(try JSONDecoder().decode(AuthReply.self, from: data), fallbackName: current.displayName)
            return session?.accessToken ?? current.accessToken
        } catch JetStreamError.server(_) {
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
        var keys: [String: [String]]
        var messages: [LoungeChatMessage]
    }

    /// How build 36 and earlier saved messages.
    private struct OldStore: Codable { var messages: [LoungeChatMessage] }

    /// Keeps the sign-in in the Keychain.
    private func saveSession() {
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        Keychain.save(data, account: sessionAccount)
    }

    /// Writes this account's Lounges and messages to its own protected file.
    private func saveStore() {
        guard let storeURL else { return }
        if let data = try? JSONEncoder().encode(Store(book: book, keys: knownKeys, messages: messages)) {
            try? data.write(to: storeURL, options: [.atomic, .completeFileProtection])
        }
    }

    /// Reads them back, moving messages from build 36 and earlier.
    private func loadStore() {
        book = LoungeBook(); messages = []; knownKeys = [:]
        guard let storeURL else { return }
        if let data = try? Data(contentsOf: storeURL), let store = try? JSONDecoder().decode(Store.self, from: data) {
            book = store.book; knownKeys = store.keys; messages = store.messages
        } else if let data = try? Data(contentsOf: oldStoreURL), let old = try? JSONDecoder().decode(OldStore.self, from: data) {
            // Build 36 and earlier: keep the messages to read. Everyone is invited afresh.
            messages = old.messages
            saveStore()
            try? FileManager.default.removeItem(at: oldStoreURL)
        }
    }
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

    /// Stores or replaces an item. It never leaves this device.
    static func save(_ data: Data, account: String) {
        SecItemDelete(base(account) as CFDictionary)
        var item = base(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    /// Reads an item back.
    static func load(account: String) -> Data? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    /// Removes an item.
    static func delete(account: String) {
        SecItemDelete(base(account) as CFDictionary)
    }
}
