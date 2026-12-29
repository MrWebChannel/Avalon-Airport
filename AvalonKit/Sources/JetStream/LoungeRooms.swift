// Map
// Does: The rules of Lounges: who may invite, join, speak or remove, and what an arriving package may change.
// Domain: LoungeBook, LoungeRoom, LoungeMember, LoungeCard, LoungeSuggestion
// Interactions: I-27, I-28, I-29, I-30, I-32, I-33

import Foundation
import Model

// Build 37: named Lounges with invitations. Every device keeps its own LoungeBook and decides for itself
// what an arriving package may do. The sender's account id comes from the sealed envelope (it can't be
// faked); a name or role inside a package is only a claim until these rules, or the account lookup in the
// app, agree with it.

/// Someone in a Lounge, or invited to it.
public struct LoungeMember: Codable, Hashable, Sendable, Identifiable {
    public var id: String            // Jet-Stream account id
    public var name: String
    public var username: String?
    public var role: TowerRole
    /// False while the invitation is unanswered.
    public var joined: Bool
    public var invitedBy: String?
    /// This device only: the color this person keeps in this Lounge.
    public var color: Int?
    /// This device only: true when the @username was looked up and belongs to this account, false when it
    /// doesn't, nil when not looked up yet.
    public var checked: Bool?

    public init(id: String, name: String, username: String?, role: TowerRole, joined: Bool = false,
                invitedBy: String? = nil, color: Int? = nil, checked: Bool? = nil) {
        self.id = id; self.name = name; self.username = username; self.role = role; self.joined = joined
        self.invitedBy = invitedBy; self.color = color; self.checked = checked
    }

    public var label: String { username.map { "\(name) (@\($0))" } ?? name }

    public var initials: String {
        let letters = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).compactMap(\.first)
        guard let first = letters.first else { return "?" }
        return (letters.count > 1 ? "\(first)\(letters[letters.count - 1])" : "\(first)").uppercased()
    }
}

/// A Lounge as it travels in a package.
public struct LoungeCard: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var journeyTitle: String?
    /// The Captain who opened it. Never changes.
    public var hostId: String
    public var members: [LoungeMember]
}

/// Where I stand in a Lounge.
public enum LoungeState: String, Codable, Sendable { case invited, joined, left, removed, closed }

/// Someone a member would like the Captain to invite.
public struct LoungeSuggestion: Codable, Hashable, Sendable, Identifiable {
    public var username: String
    public var by: String
    public var id: String { username }
}

/// One Lounge, as this device knows it.
public struct LoungeRoom: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var journeyTitle: String?
    public var hostId: String
    public var members: [LoungeMember]
    /// Mine, on this device.
    public var state: LoungeState
    public var inviterId: String?
    public var since: Date
    public var removedIds: [String] = []
    public var suggestions: [LoungeSuggestion] = []
    public var unread: Int = 0

    /// Someone in this Lounge, by account.
    public func member(_ id: String) -> LoungeMember? { members.first { $0.id == id } }
    public var inviter: LoungeMember? { inviterId.flatMap(member) }
    public var joinedMembers: [LoungeMember] { members.filter(\.joined) }

    public var card: LoungeCard {
        var plain = members
        for i in plain.indices { plain[i].color = nil; plain[i].checked = nil }
        return LoungeCard(id: id, name: name, journeyTitle: journeyTitle, hostId: hostId, members: plain)
    }

    /// Only a Captain or Co-Captain who has joined may invite or remove.
    public func canManage(_ id: String) -> Bool { member(id).map { $0.joined && $0.role.canCommit } ?? false }

    /// The roles this person may give. There is one Captain; only the Captain names a Co-Captain.
    public func rolesToGive(_ id: String) -> [TowerRole] {
        guard canManage(id) else { return [] }
        return id == hostId ? [.passenger, .coCaptain, .observer] : [.passenger, .observer]
    }

    /// True when this person may remove that one. Nobody removes the Captain.
    public func canRemove(_ target: String, by id: String) -> Bool {
        guard canManage(id), target != hostId, target != id, let m = member(target) else { return false }
        return id == hostId || !m.role.canCommit
    }
}

/// What an arriving package did, so the app knows what to show.
public enum LoungeOutcome: Equatable, Sendable {
    case message(room: String)
    /// A line in the conversation, such as "Ana (@ana) joined".
    case line(room: String, text: String)
    case invitation(room: String)
    /// Something changed quietly.
    case updated(room: String)
    /// Not allowed or not relevant. Nothing changed and nothing is shown.
    case ignored
}

/// Every Lounge this account knows on this device, and the rules for changing them.
public struct LoungeBook: Codable, Hashable, Sendable {
    public private(set) var rooms: [LoungeRoom] = []
    /// People whose invitations are never shown.
    public private(set) var blocked: [LoungeMember] = []

    public static let maxMembers = 50
    static let maxPendingPerSender = 3

    public init() {}

    /// A Lounge, by id.
    public func room(_ id: String) -> LoungeRoom? { rooms.first { $0.id == id } }

    /// Invitations to show: only once the inviter's @username is known to belong to the account that sent it.
    public var invitations: [LoungeRoom] { rooms.filter { $0.state == .invited && $0.inviter?.checked == true } }

    // MARK: What I do

    /// Opens a Lounge with me as its Captain.
    /// Interaction I-28: Open a Lounge.
    @discardableResult
    public mutating func open(id: String = UUID().uuidString, name: String, journeyTitle: String?, me: LoungeMember, at now: Date) throws -> LoungeRoom {
        let clean = Self.clean(name)
        guard !clean.isEmpty else { throw TowerError.invalid("Give the Lounge a name") }
        var captain = me
        captain.role = .captain; captain.joined = true; captain.color = 0; captain.checked = true; captain.invitedBy = nil
        let room = LoungeRoom(id: id, name: clean, journeyTitle: journeyTitle.map(Self.clean), hostId: me.id, members: [captain],
                              state: .joined, inviterId: nil, since: now)
        rooms.append(room)
        return room
    }

    /// Checks an invitation before it is sent, and returns the person as they would be listed.
    /// Interaction I-29: Invite someone to a Lounge.
    public func inviting(_ person: LoungeMember, as role: TowerRole, to roomId: String, by me: String) throws -> LoungeMember {
        guard let room = self.room(roomId), room.state == .joined else { throw TowerError.notFound("You aren't in that Lounge") }
        guard room.rolesToGive(me).contains(role) else { throw TowerError.notAuthorized("Only a Captain or Co-Captain can invite, and only the Captain can name a Co-Captain") }
        guard person.username != nil else { throw TowerError.invalid("They need an @username to be invited") }
        if let there = room.member(person.id) {
            throw TowerError.invalid(there.joined ? "\(there.name) is already here" : "\(there.name) already has an invitation")
        }
        guard room.members.count < Self.maxMembers else { throw TowerError.invalid("A Lounge holds up to \(Self.maxMembers) people") }
        var listed = person
        listed.role = role; listed.joined = false; listed.checked = true
        listed.invitedBy = room.member(me)?.label
        return listed
    }

    /// Lists someone as invited.
    public mutating func addInvited(_ person: LoungeMember, to roomId: String) {
        edit(roomId) { room in
            room.removedIds.removeAll { $0 == person.id }
            room.suggestions.removeAll { $0.username == person.username }
            Self.add(person, to: &room)
        }
    }

    /// Takes back someone whose invitation or removal couldn't be completed.
    public mutating func drop(_ memberId: String, from roomId: String) {
        edit(roomId) { room in
            room.members.removeAll { $0.id == memberId }
            if !room.removedIds.contains(memberId) { room.removedIds.append(memberId) }
        }
    }

    /// I accept an invitation.
    /// Interaction I-30: Join, decline or block.
    public mutating func join(_ roomId: String, me: String, at now: Date) throws {
        guard let room = self.room(roomId), room.state == .invited, room.inviter?.checked == true, room.member(me) != nil else {
            throw TowerError.notFound("That invitation is no longer open")
        }
        edit(roomId) { room in
            room.state = .joined; room.since = now
            for i in room.members.indices where room.members[i].id == me { room.members[i].joined = true }
        }
    }

    /// Leaving keeps the conversation on this device, read-only. When the Captain leaves, the Lounge closes.
    public mutating func leave(_ roomId: String, me: String) {
        edit(roomId) { $0.state = $0.hostId == me ? .closed : .left }
    }

    /// Forgets a Lounge: a declined invitation, or one that is over.
    public mutating func forget(_ roomId: String) { rooms.removeAll { $0.id == roomId } }

    /// Hides someone's invitations from now on, and drops any that are open.
    public mutating func block(_ person: LoungeMember) {
        if !blocked.contains(where: { $0.id == person.id }) { blocked.append(person) }
        rooms.removeAll { $0.state == .invited && $0.inviterId == person.id }
    }

    /// Lets them through again.
    public mutating func unblock(_ id: String) { blocked.removeAll { $0.id == id } }

    /// Clears the unread count.
    public mutating func markRead(_ roomId: String) { edit(roomId) { $0.unread = 0 } }

    // MARK: Account lookups

    /// People whose @username hasn't been looked up yet.
    public var unchecked: [LoungeMember] {
        var seen = Set<String>()
        return rooms.filter { $0.state == .joined || $0.state == .invited }.flatMap(\.members)
            .filter { $0.checked == nil && seen.insert($0.id).inserted }
    }

    /// Records a lookup. `accountName` is the name on the account the @username belongs to; nil when it
    /// belongs to someone else or to nobody. An invitation from an unproven sender is dropped.
    public mutating func recordCheck(_ memberId: String, username: String?, accountName: String?) {
        for r in rooms.indices {
            for i in rooms[r].members.indices where rooms[r].members[i].id == memberId && rooms[r].members[i].username == username {
                rooms[r].members[i].checked = accountName != nil
                if let accountName { rooms[r].members[i].name = Self.clean(accountName) }
            }
        }
        rooms.removeAll { $0.state == .invited && $0.inviter?.checked == false }
    }

    // MARK: What arrives

    /// Applies one package. `sender` is the account id from the envelope.
    /// Interaction I-27: Check for packages and open them.
    public mutating func receive(_ package: JetStreamPackage, from sender: String, me: String, at now: Date) -> LoungeOutcome {
        guard sender != me else { return .ignored }
        let id = package.thread
        if package.kind == .loungeInvite { return receiveInvite(package, from: sender, me: me, at: now) }
        guard let room = self.room(id), room.state == .joined || room.state == .invited, let from = room.member(sender) else { return .ignored }
        let inside = room.state == .joined
        /// A line in the conversation, or a quiet change if I haven't joined yet.
        func say(_ text: String) -> LoungeOutcome { inside ? .line(room: id, text: text) : .updated(room: id) }

        switch package.kind {
        case .lounge:
            // A stranger, someone only invited, or anyone before I joined: nothing is shown.
            guard inside, from.joined else { return .ignored }
            edit(id) { $0.unread += 1 }
            return .message(room: id)

        case .loungeRoster:
            guard room.canManage(sender), let card = package.room, card.id == id else { return .ignored }
            let invited = package.member.flatMap { subject in card.members.first { $0.id == subject.id } }
            var added: LoungeMember?
            edit(id) { room in
                for var person in card.members where person.id != me {
                    if let i = room.members.firstIndex(where: { $0.id == person.id }) {
                        if person.joined { room.members[i].joined = true }
                    } else {
                        // A stale list can't bring back someone who was removed; a new invitation can.
                        if room.removedIds.contains(person.id) {
                            guard person.id == invited?.id else { continue }
                            room.removedIds.removeAll { $0 == person.id }
                        }
                        if person.role == .captain || (person.role == .coCaptain && sender != room.hostId) { person.role = .passenger }
                        Self.add(person, to: &room)
                        if person.id == invited?.id { added = person }
                    }
                }
            }
            return added.map { say("\(from.label) invited \($0.label)") } ?? .updated(room: id)

        case .loungeJoin:
            guard !from.joined else { return .ignored }
            edit(id) { room in for i in room.members.indices where room.members[i].id == sender { room.members[i].joined = true } }
            return say("\(from.label) joined" + (from.invitedBy.map { ", invited by \($0)" } ?? ""))

        case .loungeDecline:
            guard !from.joined else { return .ignored }
            edit(id) { $0.members.removeAll { $0.id == sender } }
            return say("\(from.label) declined the invitation")

        case .loungeLeave:
            if sender == room.hostId {
                guard inside else { forget(id); return .updated(room: id) }
                edit(id) { $0.state = .closed }
                return .line(room: id, text: "\(from.label) closed the Lounge")
            }
            edit(id) { $0.members.removeAll { $0.id == sender } }
            return say("\(from.label) left")

        case .loungeRemove:
            guard let target = package.member?.id, room.canRemove(target, by: sender) else { return .ignored }
            if target == me {
                guard inside else { forget(id); return .updated(room: id) }
                edit(id) { $0.state = .removed }
                return .line(room: id, text: "\(from.label) removed you from the Lounge")
            }
            let name = room.member(target)?.label ?? "Someone"
            drop(target, from: id)
            return say("\(from.label) removed \(name)")

        case .loungeSuggest:
            guard room.canManage(me), from.joined, let username = package.member?.username.map(Self.clean), !username.isEmpty,
                  room.suggestions.count < 20 else { return .ignored }
            if !room.suggestions.contains(where: { $0.username == username }) {
                edit(id) { $0.suggestions.append(LoungeSuggestion(username: username, by: from.label)) }
            }
            return say("\(from.label) suggested inviting @\(username)")

        case .loungeInvite:
            return .ignored
        }
    }

    /// Checks an arriving invitation. Anything that doesn't add up is dropped without a word.
    private mutating func receiveInvite(_ package: JetStreamPackage, from sender: String, me: String, at now: Date) -> LoungeOutcome {
        guard !blocked.contains(where: { $0.id == sender }), let card = package.room, card.id == package.thread,
              card.members.count <= Self.maxMembers, Set(card.members.map(\.id)).count == card.members.count,
              let inviter = card.members.first(where: { $0.id == sender }), inviter.joined, inviter.role.canCommit,
              card.members.allSatisfy({ ($0.role == .captain) == ($0.id == card.hostId) }),
              let mine = card.members.first(where: { $0.id == me }), !mine.role.canCommit || sender == card.hostId else { return .ignored }
        if let old = self.room(card.id) {
            // Someone who knows an old Lounge can't take it over: it must still be the same Captain's.
            guard old.state != .joined, old.hostId == card.hostId, old.state != .invited || old.inviterId == sender else { return .ignored }
        }
        let others = rooms.filter { $0.state == .invited && $0.inviterId == sender && $0.id != card.id }.count
        guard others < Self.maxPendingPerSender else { return .ignored }

        var room = LoungeRoom(id: card.id, name: Self.clean(card.name), journeyTitle: card.journeyTitle.map(Self.clean),
                              hostId: card.hostId, members: [], state: .invited, inviterId: sender, since: now)
        for var person in card.members {
            if person.id == me { person.joined = false }
            Self.add(person, to: &room)
            if person.id == me { room.members[room.members.count - 1].checked = true }
        }
        forget(card.id)
        rooms.append(room)
        return .invitation(room: card.id)
    }

    // MARK: Helpers

    /// Changes one Lounge.
    private mutating func edit(_ id: String, _ change: (inout LoungeRoom) -> Void) {
        guard let i = rooms.firstIndex(where: { $0.id == id }) else { return }
        change(&rooms[i])
    }

    /// Adds a person with the first color nobody in this Lounge is using.
    private static func add(_ person: LoungeMember, to room: inout LoungeRoom) {
        guard !room.members.contains(where: { $0.id == person.id }), room.members.count < maxMembers else { return }
        var person = person
        person.name = clean(person.name)
        person.invitedBy = person.invitedBy.map(clean)
        let used = Set(room.members.compactMap(\.color))
        person.color = (0...maxMembers).first { !used.contains($0) }
        room.members.append(person)
    }

    /// One short line, whatever a sender wrote.
    static func clean(_ text: String) -> String {
        let line = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return String(line.prefix(60))
    }
}
