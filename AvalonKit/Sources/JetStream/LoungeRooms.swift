// Map
// Does: The rules of Lounges: who may invite, join, speak or remove, and what an arriving package may change.
// Domain: LoungeBook, LoungeRoom, LoungeMember, LoungeCard, LoungeSuggestion, LoungeNotice
// Interactions: I-27, I-28, I-29, I-30, I-32, I-33

import Foundation
import Model

// Build 37: named Lounges with invitations. Every device keeps its own LoungeBook and decides for itself
// what an arriving package may do. The sender's account id comes from the sealed envelope (it can't be
// faked); a name or role inside a package is only a claim until these rules, or the account lookup in the
// app, agree with it.
//
// Build 42: an invitation shows only who asks, for which Lounge, as what and how many people are in it. The list
// comes after accepting. Someone counts as joined only when their own device says so, so newcomers and members
// introduce themselves to each other (`greetings`). Every invitation has its own id; once it has ended, no old
// list can bring it back.

/// Build 47: who a room is for. Passengers are in the Lounge, crew in Crew Bay, and nothing passes between them by itself.
public enum RoomKind: String, Codable, Sendable { case lounge, crewBay }

/// Someone in a Lounge, or invited to it.
public struct LoungeMember: Codable, Hashable, Sendable, Identifiable {
    public var id: String            // Jet-Stream account id
    public var name: String
    public var username: String?
    public var role: TowerRole
    /// True once their own device said they joined.
    public var joined: Bool
    /// Build 42: the invitation they came in with. Someone invited again gets a new one.
    public var invitation: String?
    /// This device only: when the Captain listed them as joined, while their own device hasn't said so yet.
    public var listedAt: Date?
    public var invitedBy: String?
    /// This device only: the color this person keeps in this Lounge.
    public var color: Int?
    /// This device only: true when the @username was looked up and belongs to this account, false when it
    /// doesn't, nil when not looked up yet.
    public var checked: Bool?
    /// Build 47: their place in Crew Bay. Nil in a Lounge.
    public var duty: CrewDuty?

    public init(id: String, name: String, username: String?, role: TowerRole, joined: Bool = false,
                invitedBy: String? = nil, color: Int? = nil, checked: Bool? = nil) {
        self.id = id; self.name = name; self.username = username; self.role = role; self.joined = joined
        self.invitedBy = invitedBy; self.color = color; self.checked = checked
    }

    /// Their role in words: the duty in Crew Bay, the role in a Lounge.
    public var roleTitle: String { duty?.title ?? role.title }

    /// The name to show. Until the account behind it is checked, a name is only what someone wrote.
    public var shownName: String { checked == true ? name : "Unconfirmed person" }
    /// Name and @username, once checked.
    public var label: String { checked == true ? username.map { "\(name) (@\($0))" } ?? name : shownName }
    /// In the Lounge as far as this device knows: joined, or listed as joined by the Captain.
    public var isPresent: Bool { joined || listedAt != nil }
    /// Names this invitation. People from before build 42 have only their account id.
    var key: String { invitation.map { "\(id)/\($0)" } ?? id }

    public var initials: String { checked == false ? "?" : Self.initials(of: name) }

    /// First letters of the first and last word.
    public static func initials(of name: String) -> String {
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
    /// Build 42: on an invitation, how many people are in the Lounge. Its list holds only the inviter and the invited.
    public var count: Int?
    /// Build 47: nil is a Lounge.
    public var kind: RoomKind?
    /// Build 47: the Lounge whose passengers this Crew Bay looks after.
    public var serves: String?
}

/// Build 42: something the others still have to be told, kept until it has been sent.
public struct LoungeNotice: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var roomId: String
    public var kind: JetStreamKind
    public var member: LoungeMember?
    public var to: [String]
    /// For a message someone still has to get: which one.
    public var messageId: String?

    public init(id: String = UUID().uuidString, roomId: String, kind: JetStreamKind, member: LoungeMember? = nil,
                to: [String], messageId: String? = nil) {
        self.id = id; self.roomId = roomId; self.kind = kind; self.member = member; self.to = to; self.messageId = messageId
    }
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
    /// Invitations that have ended here (declined, left, removed). No list brings these back.
    public var removedIds: [String] = []
    public var suggestions: [LoungeSuggestion] = []
    public var unread: Int = 0
    /// Build 42: who my device has told that I joined.
    public var greeted: [String]?
    /// Build 42: on an invitation, how many people are in it.
    public var count: Int?
    /// Build 47: nil is a Lounge.
    public var kind: RoomKind?
    /// Build 47: the Lounge whose passengers this Crew Bay looks after.
    public var serves: String?

    public var isCrewBay: Bool { kind == .crewBay }
    /// What to call it.
    public var noun: String { isCrewBay ? "Crew Bay" : "Lounge" }

    /// Someone in this Lounge, by account.
    public func member(_ id: String) -> LoungeMember? { members.first { $0.id == id } }
    public var inviter: LoungeMember? { inviterId.flatMap(member) }
    public var joinedMembers: [LoungeMember] { members.filter(\.joined) }
    /// Joined, or listed as joined by the Captain.
    public var presentMembers: [LoungeMember] { members.filter(\.isPresent) }

    /// The full list, for people who are in the Lounge.
    public var card: LoungeCard { card(of: members) }

    /// Build 42: all an invited person gets: the Lounge, who asks, their own place in it, and how many are there.
    public func invitationCard(for personId: String, by inviterId: String) -> LoungeCard {
        var card = card(of: members.filter { $0.id == personId || $0.id == inviterId })
        card.count = presentMembers.count
        return card
    }

    /// These people as they travel, without what only this device knows.
    private func card(of people: [LoungeMember]) -> LoungeCard {
        LoungeCard(id: id, name: name, journeyTitle: journeyTitle, hostId: hostId, members: people.map { person in
            var plain = person
            plain.joined = person.isPresent
            plain.color = nil; plain.checked = nil; plain.listedAt = nil
            return plain
        }, count: nil, kind: kind, serves: serves)
    }

    /// Only a Captain or Co-Captain who has joined may invite or remove.
    public func canManage(_ id: String) -> Bool { member(id).map { $0.joined && $0.role.canCommit } ?? false }

    /// The roles this person may give. There is one Captain; only the Captain names a Co-Captain.
    public func rolesToGive(_ id: String) -> [TowerRole] {
        guard canManage(id), !isCrewBay else { return [] }
        return id == hostId ? [.passenger, .coCaptain, .observer] : [.passenger, .observer]
    }

    /// Build 47: the same for Crew Bay. Only the Captain brings in a Co-Captain or the Brigadier.
    public func dutiesToGive(_ id: String) -> [CrewDuty] {
        guard canManage(id), isCrewBay else { return [] }
        return id == hostId ? [.crew, .pilot, .coPilot, .coCaptain, .brigadier] : [.crew, .pilot, .coPilot]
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
    /// Build 42: what still has to be sent, for instance a removal made while offline.
    public private(set) var notices: [LoungeNotice]?
    /// Build 43: packages already applied, so the same one can't be used twice.
    public private(set) var applied: [String]?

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
    public mutating func open(id: String = UUID().uuidString, name: String, journeyTitle: String?, me: LoungeMember, at now: Date,
                              crewBayFor loungeId: String? = nil) throws -> LoungeRoom {
        let clean = Self.clean(name)
        guard !clean.isEmpty else { throw TowerError.invalid("Give the \(loungeId == nil ? "Lounge" : "Crew Bay") a name") }
        if let loungeId {
            guard let lounge = room(loungeId), lounge.state == .joined, lounge.hostId == me.id, !lounge.isCrewBay else {
                throw TowerError.notAuthorized("Only the Captain of a Lounge can open its Crew Bay")
            }
            guard crewBay(for: loungeId) == nil else { throw TowerError.invalid("\(lounge.name) already has a Crew Bay") }
        }
        var captain = me
        captain.role = .captain; captain.joined = true; captain.color = 0; captain.checked = true; captain.invitedBy = nil
        captain.duty = loungeId == nil ? nil : .captain
        var room = LoungeRoom(id: id, name: clean, journeyTitle: journeyTitle.map(Self.clean), hostId: me.id, members: [captain],
                              state: .joined, inviterId: nil, since: now)
        if let loungeId { room.kind = .crewBay; room.serves = loungeId }
        rooms.append(room)
        return room
    }

    /// Build 47: the open Crew Bay for a Lounge, if this device is in it.
    public func crewBay(for loungeId: String) -> LoungeRoom? { rooms.first { $0.isCrewBay && $0.serves == loungeId && $0.state == .joined } }

    /// Build 47: something in this room needs attention.
    public mutating func markUnread(_ roomId: String) { edit(roomId) { $0.unread += 1 } }

    /// Checks an invitation before it is sent, and returns the person as they would be listed.
    /// Interaction I-29: Invite someone to a Lounge.
    public func inviting(_ person: LoungeMember, as role: TowerRole, to roomId: String, by me: String, duty: CrewDuty? = nil) throws -> LoungeMember {
        guard let room = self.room(roomId), room.state == .joined else { throw TowerError.notFound("You aren't in that Lounge") }
        if room.isCrewBay {
            guard let duty, room.dutiesToGive(me).contains(duty) else {
                throw TowerError.notAuthorized("Only a Captain or Co-Captain can invite, and only the Captain can name a Co-Captain or the Brigadier")
            }
            // Crew Bay is where the crew can talk about the trip without its passengers.
            if let there = room.serves.flatMap(self.room)?.member(person.id), !there.role.canCommit {
                throw TowerError.invalid("\(there.shownName) is a \(there.role.title.lowercased()) in the Lounge, so they can't be in its Crew Bay")
            }
        }
        guard room.isCrewBay || (duty == nil && room.rolesToGive(me).contains(role)) else { throw TowerError.notAuthorized("Only a Captain or Co-Captain can invite, and only the Captain can name a Co-Captain") }
        guard person.username != nil else { throw TowerError.invalid("They need an @username to be invited") }
        if let there = room.member(person.id) {
            throw TowerError.invalid(there.joined ? "\(there.name) is already here" : "\(there.name) already has an invitation")
        }
        guard room.members.count < Self.maxMembers else { throw TowerError.invalid("A \(room.noun) holds up to \(Self.maxMembers) people") }
        var listed = person
        listed.role = duty?.role ?? role; listed.duty = duty; listed.joined = false; listed.checked = true; listed.listedAt = nil
        listed.invitation = UUID().uuidString
        listed.invitedBy = room.member(me)?.label
        return listed
    }

    /// Lists someone as invited.
    public mutating func addInvited(_ person: LoungeMember, to roomId: String) {
        edit(roomId) { room in
            room.suggestions.removeAll { $0.username == person.username }
            Self.add(person, to: &room)
        }
    }

    /// Takes back someone whose invitation or removal couldn't be completed.
    public mutating func drop(_ memberId: String, from roomId: String) {
        edit(roomId) { room in
            Self.end(room.member(memberId)?.key ?? memberId, in: &room)
            room.members.removeAll { $0.id == memberId }
        }
    }

    /// False when this exact package was applied before. Packages from before build 43 carry no id.
    public func isNew(_ package: JetStreamPackage, from sender: String) -> Bool {
        package.packageId.map { !(applied ?? []).contains("\(sender)/\($0.prefix(64))") } ?? true
    }

    /// Remembers a package as applied.
    public mutating func remember(_ package: JetStreamPackage, from sender: String) {
        guard let id = package.packageId else { return }
        applied = Array(((applied ?? []) + ["\(sender)/\(id.prefix(64))"]).suffix(5_000))
    }

    /// Remembers something the others must be told.
    public mutating func add(_ notice: LoungeNotice) {
        guard !notice.to.isEmpty else { return }
        notices = (notices ?? []) + [notice]
    }

    /// It has been sent.
    public mutating func sent(_ noticeId: String) { notices?.removeAll { $0.id == noticeId } }

    /// Build 42: people whose devices haven't heard from mine that I'm in this Lounge. Once they have, my messages
    /// and theirs reach each other.
    public func greetings(me: String) -> [(room: LoungeRoom, people: [String])] {
        var out: [(room: LoungeRoom, people: [String])] = []
        for room in rooms where room.state == .joined {
            let people = room.presentMembers.map(\.id).filter { $0 != me && !(room.greeted ?? []).contains($0) }
            if !people.isEmpty { out.append((room, people)) }
        }
        return out
    }

    /// These people have been told I joined.
    public mutating func markGreeted(_ people: [String], in roomId: String) {
        edit(roomId) { $0.greeted = Array(Set($0.greeted ?? []).union(people)) }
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

    /// Joining couldn't be sent, so the invitation is open again.
    public mutating func reopenInvitation(_ roomId: String, me: String) {
        edit(roomId) { room in
            room.state = .invited
            for i in room.members.indices where room.members[i].id == me { room.members[i].joined = false }
        }
    }

    /// Leaving keeps the conversation on this device, read-only. When the Captain leaves, the Lounge closes.
    public mutating func leave(_ roomId: String, me: String) {
        edit(roomId) { room in
            room.state = room.hostId == me ? .closed : .left
            if let mine = room.member(me) { Self.end(mine.key, in: &room) }
        }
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

    /// Applies one package. `sender` is the account id from the envelope. `verified` holds the account lookups the
    /// app already did for people in this package: the name on the account, or nil when the @username isn't theirs.
    /// Interaction I-27: Check for packages and open them.
    public mutating func receive(_ package: JetStreamPackage, from sender: String, me: String, at now: Date,
                                 verified: [String: String?] = [:]) -> LoungeOutcome {
        guard sender != me else { return .ignored }
        let id = package.thread
        if package.kind == .loungeInvite { return receiveInvite(package, from: sender, me: me, at: now, verified: verified) }
        if package.kind == .loungeRoster { return receiveRoster(package, from: sender, me: me, at: now, verified: verified) }
        guard let room = self.room(id), room.state == .joined || room.state == .invited else { return .ignored }
        let inside = room.state == .joined
        guard let from = room.member(sender) else {
            // Someone I haven't heard of yet has already left: an older list must not add them.
            if inside, package.kind == .loungeLeave, let gone = package.member, gone.id == sender {
                edit(id) { Self.end(gone.key, in: &$0) }
                return .updated(room: id)
            }
            // A Co-Captain invited me, and the Captain closed the Lounge or took the invitation back.
            if !inside, sender == room.hostId, package.kind == .loungeLeave || (package.kind == .loungeRemove && package.member?.id == me) {
                forget(id)
                return .updated(room: id)
            }
            return .ignored
        }
        /// A line in the conversation, or a quiet change if I haven't joined yet.
        func say(_ text: String) -> LoungeOutcome { inside ? .line(room: id, text: text) : .updated(room: id) }

        switch package.kind {
        case .lounge:
            // A stranger, someone only invited, or anyone before I joined: nothing is shown.
            guard inside, from.isPresent else { return .ignored }
            edit(id) { room in
                room.unread += 1
                // Writing here is their own word that they joined.
                for i in room.members.indices where room.members[i].id == sender { room.members[i].joined = true; room.members[i].listedAt = nil }
            }
            return .message(room: id)

        case .loungeJoin:
            // Only for the invitation they are listed with, so an old acceptance can't answer a new one.
            guard !from.joined, package.member == nil || (package.member?.id == sender && package.member?.key == from.key) else { return .ignored }
            edit(id) { room in
                for i in room.members.indices where room.members[i].id == sender { room.members[i].joined = true; room.members[i].listedAt = nil }
            }
            // Already announced when the Captain's list arrived.
            if from.listedAt != nil { return .updated(room: id) }
            return say("\(from.label) joined" + (from.invitedBy.map { ", invited by \($0)" } ?? ""))

        case .loungeDecline:
            // From the person, or passed on by whoever manages the Lounge.
            let who = package.member.flatMap { $0.id == sender ? nil : room.member($0.id) } ?? from
            guard !who.isPresent, who.id == sender || room.canManage(sender),
                  package.member == nil || package.member?.key == who.key else { return .ignored }
            drop(who.id, from: id)
            return say("\(who.label) declined the invitation")

        case .loungeLeave:
            if sender == room.hostId {
                guard inside else { forget(id); return .updated(room: id) }
                edit(id) { $0.state = .closed }
                return .line(room: id, text: "\(from.label) closed the \(room.noun)")
            }
            // Leaving ends one invitation. If they were invited again since, that one stands.
            if let gone = package.member, gone.id == sender, gone.key != from.key {
                edit(id) { Self.end(gone.key, in: &$0) }
                return .updated(room: id)
            }
            drop(sender, from: id)
            return say("\(from.label) left")

        case .loungeRemove:
            guard let removed = package.member else { return .ignored }
            let target = removed.id
            // Someone I don't know, or an earlier invitation of theirs: remember only that it ended.
            if room.member(target)?.key != removed.key, removed.invitation != nil {
                guard sender == room.hostId || room.canRemove(target, by: sender), target != me else { return .ignored }
                edit(id) { Self.end(removed.key, in: &$0) }
                return .updated(room: id)
            }
            guard room.canRemove(target, by: sender) else { return .ignored }
            if target == me {
                guard inside else { forget(id); return .updated(room: id) }
                edit(id) { room in
                    room.state = .removed
                    if let mine = room.member(me) { Self.end(mine.key, in: &room) }
                }
                return .line(room: id, text: "\(from.label) removed you from the \(room.noun)")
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

        case .loungeInvite, .loungeRoster:
            return .ignored   // handled above

        case .callBoard, .crewCall, .crewAnswer, .crewCancel:
            return .ignored   // CrewCalls handles these
        }
    }

    /// Applies the Captain's or a Co-Captain's list. It can add people and say who is listed as joined, but never
    /// speak for them, bring back an invitation that ended, or hand out roles the sender may not give.
    private mutating func receiveRoster(_ package: JetStreamPackage, from sender: String, me: String, at now: Date,
                                        verified: [String: String?]) -> LoungeOutcome {
        let id = package.thread
        guard let room = self.room(id), room.state == .joined, let card = package.room, card.id == id,
              card.members.count <= Self.maxMembers, room.canManage(sender) || sender == room.hostId else { return .ignored }
        let subject = package.member?.id
        var said: (who: String, joined: Bool)?
        edit(id) { room in
            for var person in card.members where person.id != me && !room.removedIds.contains(person.key) {
                let present = person.joined
                if person.id == room.hostId { person.role = .captain }
                else if person.role == .captain || (person.role == .coCaptain && sender != room.hostId) { person.role = .passenger }
                Self.settleDuty(&person, in: room, from: sender)
                if let i = room.members.firstIndex(where: { $0.id == person.id }) {
                    let known = room.members[i]
                    if known.key == person.key {
                        if sender == room.hostId { room.members[i].role = person.role; room.members[i].duty = person.duty }
                        guard present, !known.isPresent else { continue }
                        if person.id == sender { room.members[i].joined = true } else { room.members[i].listedAt = now }
                        said = (person.id, true)
                        continue
                    }
                    // Invited again: the new invitation replaces the old one, if the sender may do that.
                    guard person.id == subject, person.id != sender, person.id != room.hostId,
                          sender == room.hostId || !known.role.canCommit else { continue }
                    Self.end(known.key, in: &room)
                    room.members.remove(at: i)
                }
                person.joined = present && person.id == sender
                person.listedAt = present && !person.joined ? now : nil
                Self.check(&person, verified)
                Self.add(person, to: &room)
                if person.id == subject { said = (person.id, false) }
            }
        }
        guard let change = said, let updated = self.room(id), let who = updated.member(change.who) else { return .updated(room: id) }
        return .line(room: id, text: change.joined ? "\(who.label) joined" : "\(updated.member(sender)?.label ?? "Someone") invited \(who.label)")
    }

    /// Checks an arriving invitation. Anything that doesn't add up is dropped without a word.
    /// Only the inviter and my own place are kept, whatever else the card holds.
    private mutating func receiveInvite(_ package: JetStreamPackage, from sender: String, me: String, at now: Date,
                                        verified: [String: String?]) -> LoungeOutcome {
        // The @username on it belongs to another account.
        if let found = verified[sender], found == nil { return .ignored }
        guard !blocked.contains(where: { $0.id == sender }), let card = package.room, card.id == package.thread,
              card.members.count <= Self.maxMembers, Set(card.members.map(\.id)).count == card.members.count,
              let inviter = card.members.first(where: { $0.id == sender }), inviter.joined, inviter.role.canCommit,
              card.members.allSatisfy({ ($0.role == .captain) == ($0.id == card.hostId) }),
              let mine = card.members.first(where: { $0.id == me }), !mine.role.canCommit || sender == card.hostId else { return .ignored }
        if let old = self.room(card.id) {
            // Someone who knows an old Lounge can't take it over: it must still be the same Captain's.
            guard old.state != .joined, old.hostId == card.hostId, old.state != .invited || old.inviterId == sender,
                  !old.removedIds.contains(mine.key) else { return .ignored }
        }
        let others = rooms.filter { $0.state == .invited && $0.inviterId == sender && $0.id != card.id }.count
        guard others < Self.maxPendingPerSender else { return .ignored }

        var room = LoungeRoom(id: card.id, name: Self.clean(card.name), journeyTitle: card.journeyTitle.map(Self.clean),
                              hostId: card.hostId, members: [], state: .invited, inviterId: sender, since: now)
        room.count = min(max(card.count ?? card.members.filter(\.joined).count, 1), Self.maxMembers)
        room.removedIds = self.room(card.id)?.removedIds ?? []
        room.kind = card.kind; room.serves = card.kind == .crewBay ? card.serves : nil
        for var person in [inviter, mine] {
            person.listedAt = nil
            Self.settleDuty(&person, in: room, from: sender)
            if person.id == me { person.joined = false; person.checked = true } else { Self.check(&person, verified) }
            Self.add(person, to: &room)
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

    /// Remembers that an invitation is over.
    private static func end(_ key: String, in room: inout LoungeRoom) {
        guard !room.removedIds.contains(key) else { return }
        room.removedIds.append(key)
        if room.removedIds.count > 500 { room.removedIds.removeFirst() }
    }

    /// Build 47: keeps role and duty in step, whatever a sender wrote: one Captain, and only he names the Brigadier.
    private static func settleDuty(_ person: inout LoungeMember, in room: LoungeRoom, from sender: String) {
        guard room.isCrewBay else { person.duty = nil; return }
        if person.id == room.hostId { person.duty = .captain }
        else if person.role == .coCaptain { person.duty = .coCaptain }
        else if person.duty == nil || person.duty?.role.canCommit == true || (person.duty == .brigadier && sender != room.hostId) { person.duty = .crew }
        person.role = person.duty?.role ?? .observer
    }

    /// Uses the account lookup for this person, if there is one.
    private static func check(_ person: inout LoungeMember, _ verified: [String: String?]) {
        guard let found = verified[person.id] else { return }
        person.checked = found != nil
        if let found { person.name = clean(found) }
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
