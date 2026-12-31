// Map
// Does: One message package: what kind it is and what it carries.
// Domain: JetStreamPackage, CrewCall, CallBoard, CallAnswer
// Interactions: I-26, I-27

import Foundation
import Yams
import Model

// Jet-Stream is the plain transport between Avalon apps (a Supabase project).
// Every account is just a user. The sending app decides who receives each package and sends one
// copy per recipient. The server only guarantees the envelope: the sender cannot be faked, only the
// addressee can read a package, and the YAML cannot change after it is sent.
// Build 36: every package is sealed before it leaves the device (SealedPackage.swift), so the server can't read it.
//
// Avalon carries status and conversation, never documents. A package is one small YAML file.

/// The kinds of package this build understands.
public enum JetStreamKind: String, Codable, Sendable {
    /// A Lounge chat message. Airlines never receive these.
    case lounge
    // Build 37: Lounge membership. `thread` is the Lounge's id. Rules in LoungeRooms.swift.
    /// To the person invited, with the Lounge's card.
    case loungeInvite
    /// To the people in the Lounge: the current list, and who was just invited.
    case loungeRoster
    case loungeJoin, loungeDecline, loungeLeave, loungeRemove
    /// A member asks the Captain to invite someone.
    case loungeSuggest
    // Build 47: Crew Bay calls. `thread` is the Crew Bay's id, except for a call board sent to the Lounge. Rules in CrewCalls.swift.
    /// From the Captain: who answers calls from this Lounge, and (to the crew only) who may call.
    case callBoard
    /// A passenger calls the crew.
    case crewCall
    /// Someone in Crew Bay answers, or the Brigadier takes over.
    case crewAnswer
    /// The passenger no longer needs help.
    case crewCancel
}

/// One YAML package carried by Jet-Stream.
public struct JetStreamPackage: Codable, Hashable, Sendable {
    public var schemaVersion: String = AvalonVersion.schema
    public var kind: JetStreamKind
    /// Groups messages into one conversation, e.g. a journey id.
    public var thread: String
    public var threadTitle: String?
    /// Display name only. The sender's account id comes from the Jet-Stream envelope, not from here.
    public var fromName: String
    public var text: String
    public var sentAt: Date
    /// Build 37: for membership packages only.
    public var room: LoungeCard?
    public var member: LoungeMember?
    /// Build 43: this package's own number, sealed inside it, so a copy of it is recognized.
    public var packageId: String?
    /// Build 47: for Crew Bay packages only.
    public var board: CallBoard?
    public var call: CrewCall?
    public var callId: String?
    public var answer: CallAnswer?

    public init(kind: JetStreamKind, thread: String, threadTitle: String? = nil,
                fromName: String, text: String, sentAt: Date) {
        self.kind = kind; self.thread = thread; self.threadTitle = threadTitle
        self.fromName = fromName; self.text = text; self.sentAt = sentAt
        packageId = UUID().uuidString
    }

    /// Build 47: handled by CrewCalls instead of LoungeBook.
    public var isAboutCalls: Bool { [.callBoard, .crewCall, .crewAnswer, .crewCancel].contains(kind) }

    /// Jet-Stream rejects anything over 256 KB.
    public static let maxBytes = 262_144

    /// The package as YAML, before it is sealed.
    public func yaml() throws -> String {
        let text = try YAMLEncoder().encode(self)
        guard text.utf8.count <= Self.maxBytes else { throw TowerError.invalid("Message is too long for Jet-Stream") }
        return text
    }

    /// Reads a package that was opened. Drops anything a sender may not decide for us.
    public static func fromYAML(_ text: String) throws -> JetStreamPackage {
        var package = try YAMLDecoder().decode(JetStreamPackage.self, from: text)
        // What a device worked out for itself never arrives from someone else.
        package.member?.checked = nil; package.member?.color = nil; package.member?.listedAt = nil
        if var room = package.room {
            for i in room.members.indices { room.members[i].checked = nil; room.members[i].color = nil; room.members[i].listedAt = nil }
            package.room = room
        }
        return package
    }

    /// An invitation (build 42): the Lounge, who asks, the invited person's own place, and how many are in it.
    public static func invitation(to person: LoungeMember, room: LoungeRoom, by inviter: LoungeMember, at date: Date) -> JetStreamPackage {
        var package = event(.loungeInvite, room: room, from: inviter.name, at: date)
        package.room = room.invitationCard(for: person.id, by: inviter.id)
        return package
    }

    /// A membership package (build 37).
    public static func event(_ kind: JetStreamKind, room: LoungeRoom, from name: String, member: LoungeMember? = nil,
                             withCard: Bool = false, at date: Date) -> JetStreamPackage {
        var package = JetStreamPackage(kind: kind, thread: room.id, threadTitle: room.name, fromName: name, text: "", sentAt: date)
        package.member = member
        package.member?.checked = nil; package.member?.color = nil; package.member?.listedAt = nil
        if withCard { package.room = room.card }
        return package
    }

    /// A Lounge message ready to send. Empty text is refused.
    public static func lounge(text: String, from name: String, thread: String, threadTitle: String?, at date: Date) throws -> JetStreamPackage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TowerError.invalid("Message is empty") }
        return JetStreamPackage(kind: .lounge, thread: thread, threadTitle: threadTitle,
                                fromName: name, text: trimmed, sentAt: date)
    }
}
