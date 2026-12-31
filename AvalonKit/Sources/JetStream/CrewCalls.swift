// Map
// Does: The call button: who is asked, in what order and for how long, who answered, and who missed a call.
// Domain: CrewCalls, CrewCall, CallBoard, CallRung, CallAnswer
// Interactions: I-44, I-45, I-46, I-47

import Foundation
import Model

// Build 47: Crew Bay. A passenger's call goes to the crew, not to the Captain first. The ladder starts at the
// bottom: crew, then pilots, then the Co-Captain, then the Captain. Each step has one hour, a step nobody holds is
// skipped, and an hour that passes without an answer counts against the people on that step. The Brigadier isn't on
// the ladder: he can take a call over at any time, with a reason everyone sees.
//
// No server runs the clock. The call reaches every crew device at once, with the time it was made, so each device
// works out for itself whose turn it is and they all come to the same answer.
//
// Avalon carries the call and a set reply. What the crew say to each other stays in Crew Bay.

/// One person who can be asked, as the Captain lists them.
public struct CallRung: Codable, Hashable, Sendable, Identifiable {
    public var id: String   // account
    public var name: String
    public var duty: CrewDuty
    public init(id: String, name: String, duty: CrewDuty) { self.id = id; self.name = name; self.duty = duty }
    /// "Ana (Pilot)"
    public var label: String { "\(name) (\(duty.title))" }
}

/// Someone who may call.
public struct CallPassenger: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

/// The Captain's list for one Lounge: who answers, and who may call. Passengers get it without the second part.
public struct CallBoard: Codable, Hashable, Sendable, Identifiable {
    public var id: String   // the Crew Bay
    public var loungeId: String
    public var loungeName: String
    public var captainId: String
    public var rungs: [CallRung]
    public var passengers: [CallPassenger]?
}

/// The replies the crew can give. Set phrases, so nothing written in Crew Bay reaches a passenger unapproved.
public enum CallReply: String, Codable, CaseIterable, Sendable {
    case onIt, fewMinutes, inLounge
    /// For people to read.
    public var title: String {
        switch self {
        case .onIt: return "I'm on it"
        case .fewMinutes: return "Give me a few minutes"
        case .inLounge: return "Your Captain will write to you in the Lounge"
        }
    }
}

/// Someone took the call.
public struct CallAnswer: Codable, Hashable, Sendable {
    public var personId: String
    public var name: String
    public var duty: CrewDuty
    public var reply: CallReply
    public var at: Date
    /// Only when the Brigadier takes over from someone: why.
    public var reason: String?
}

/// Where a call stands.
public enum CallStage: Equatable, Sendable {
    /// These people are being asked until then; after that, the next ones.
    case asking([CallRung], until: Date, next: [CallRung])
    /// Everyone was asked and nobody answered. Anyone still can.
    case unanswered
    case answered(CallAnswer)
    case cancelled
}

/// One passenger's call.
public struct CrewCall: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var bayId: String
    public var loungeId: String
    public var callerId: String
    public var callerName: String
    public var note: String
    /// Asks every step at once.
    public var urgent: Bool
    public var openedAt: Date
    /// Who could be asked when it was made.
    public var rungs: [CallRung]
    public var answers: [CallAnswer] = []
    public var cancelledAt: Date?

    public static let hour: TimeInterval = 3_600
    public static let maxNote = 280

    /// The ladder: people grouped by step, first asked first. Steps nobody holds are left out.
    public var steps: [[CallRung]] {
        let ladder = Dictionary(grouping: rungs.filter { $0.duty.level != nil }) { $0.duty.level ?? 0 }
        let steps = ladder.keys.sorted(by: >).compactMap { ladder[$0] }
        return urgent && !steps.isEmpty ? [steps.flatMap { $0 }] : steps
    }

    /// The answer that stands: the Brigadier's if he took over, otherwise the first one.
    public var answer: CallAnswer? {
        answers.filter { $0.reason != nil }.max { $0.at < $1.at }
            ?? answers.min { ($0.at, $0.personId) < ($1.at, $1.personId) }
    }

    public var isOpen: Bool { answers.isEmpty && cancelledAt == nil }
    /// When the clock stopped.
    private var stoppedAt: Date? { [answers.map(\.at).min(), cancelledAt].compactMap { $0 }.min() }

    /// Where it stands at this moment.
    public func stage(at now: Date) -> CallStage {
        if let answer { return .answered(answer) }
        if cancelledAt != nil { return .cancelled }
        let steps = self.steps, i = max(Int(now.timeIntervalSince(openedAt) / Self.hour), 0)
        guard i < steps.count else { return .unanswered }
        return .asking(steps[i], until: openedAt.addingTimeInterval(Double(i + 1) * Self.hour), next: i + 1 < steps.count ? steps[i + 1] : [])
    }

    /// When this person's turn starts. Nil for the Brigadier and for anyone not on the ladder.
    public func turn(of personId: String) -> Date? {
        steps.firstIndex { $0.contains { $0.id == personId } }.map { openedAt.addingTimeInterval(Double($0) * Self.hour) }
    }

    /// True once this person's turn has come and the call is still open.
    public func isAsking(_ personId: String, at now: Date) -> Bool { isOpen && (turn(of: personId).map { $0 <= now } ?? false) }

    /// People whose hour passed without an answer.
    public func missed(at now: Date) -> [CallRung] {
        let end = stoppedAt ?? now
        return steps.enumerated().filter { openedAt.addingTimeInterval(Double($0.offset + 1) * Self.hour) <= end }.flatMap(\.element)
    }
}

/// Every call this device knows, and the rules for them.
public struct CrewCalls: Codable, Hashable, Sendable {
    public private(set) var calls: [CrewCall] = []
    /// The Captain's lists that reached this device, or that I made.
    public private(set) var boards: [CallBoard] = []
    /// Calls this device has already sounded for.
    public private(set) var alerted: [String] = []

    static let maxCalls = 500, maxOpenPerPassenger = 1

    public init() {}

    /// One call, by id.
    public func call(_ id: String) -> CrewCall? { calls.first { $0.id == id } }
    /// The list for one Lounge.
    public func board(forLounge id: String) -> CallBoard? { boards.first { $0.loungeId == id } }
    /// The calls of one Crew Bay, newest first.
    public func calls(inBay id: String) -> [CrewCall] { calls.filter { $0.bayId == id }.sorted { $0.openedAt > $1.openedAt } }
    /// My own latest call from a Lounge.
    public func myCall(from loungeId: String, me: String) -> CrewCall? {
        calls.filter { $0.loungeId == loungeId && $0.callerId == me }.max { $0.openedAt < $1.openedAt }
    }

    /// True when I may call the crew from this Lounge: someone is there to answer, and I'm not one of them.
    public func canCall(from loungeId: String, me: String) -> Bool {
        guard let board = self.board(forLounge: loungeId) else { return false }
        return board.rungs.contains { $0.duty.level != nil } && !board.rungs.contains { $0.id == me }
    }

    // MARK: The Captain's list

    /// Brings the lists of my own Crew Bays up to date, and says who has to be sent the new ones.
    public mutating func refreshBoards(book: LoungeBook, me: String) -> [LoungeNotice] {
        var notices: [LoungeNotice] = []
        // Bays that ended or were deleted: their passengers can no longer call.
        for board in boards where board.captainId == me && !board.rungs.isEmpty && book.crewBay(for: board.loungeId)?.id != board.id {
            var ended = board
            ended.rungs = []; ended.passengers = []
            store(ended)
            notices += tell(ended, book: book, me: me)
        }
        for bay in book.rooms where bay.isCrewBay && bay.state == .joined && bay.hostId == me {
            guard let loungeId = bay.serves else { continue }
            let lounge = book.room(loungeId).flatMap { $0.state == .joined ? $0 : nil }
            let crew = bay.presentMembers
            var board = CallBoard(id: bay.id, loungeId: loungeId, loungeName: lounge?.name ?? bay.name, captainId: me,
                                  rungs: crew.map { CallRung(id: $0.id, name: $0.shownName, duty: $0.duty ?? .crew) })
            board.passengers = (lounge?.presentMembers ?? []).filter { p in !crew.contains { $0.id == p.id } }
                .map { CallPassenger(id: $0.id, name: $0.shownName) }
            guard boards.first(where: { $0.id == bay.id }) != board else { continue }
            store(board)
            notices += tell(board, book: book, me: me)
        }
        return notices
    }

    /// Who gets a list: the Lounge's people and the crew.
    private func tell(_ board: CallBoard, book: LoungeBook, me: String) -> [LoungeNotice] {
        [board.loungeId, board.id].compactMap { roomId in
            let people = book.room(roomId)?.presentMembers.map(\.id).filter { $0 != me } ?? []
            return people.isEmpty ? nil : LoungeNotice(roomId: roomId, kind: .callBoard, to: people)
        }
    }

    /// The list as one room gets it. Passengers aren't sent each other's names this way.
    public func board(toRoom roomId: String) -> CallBoard? {
        if let board = boards.first(where: { $0.id == roomId }) { return board }
        var board = self.board(forLounge: roomId)
        board?.passengers = nil
        return board
    }

    /// Keeps one list per Crew Bay and per Lounge.
    private mutating func store(_ board: CallBoard) {
        boards.removeAll { $0.id == board.id || $0.loungeId == board.loungeId }
        boards.append(board)
    }

    // MARK: What I do

    /// A call ready to send. It is kept only once it has been sent (`add`).
    /// Interaction I-44: Call the crew.
    public func calling(from loungeId: String, note: String, urgent: Bool, me: String, name: String, at now: Date) throws -> CrewCall {
        guard canCall(from: loungeId, me: me), let board = self.board(forLounge: loungeId) else { throw TowerError.invalid("There is no crew to call from this Lounge yet") }
        guard myCall(from: loungeId, me: me)?.isOpen != true else { throw TowerError.invalid("You already have a call open here") }
        return CrewCall(id: UUID().uuidString, bayId: board.id, loungeId: loungeId, callerId: me, callerName: name,
                        note: Self.clean(note), urgent: urgent, openedAt: now, rungs: board.rungs)
    }

    /// Keeps a call I made.
    public mutating func add(_ call: CrewCall) {
        guard !calls.contains(where: { $0.id == call.id }) else { return }
        calls.append(call)
        if calls.count > Self.maxCalls { calls.removeFirst(calls.count - Self.maxCalls) }
    }

    /// An answer ready to send. The Brigadier may also take over a call someone else has, with a reason.
    /// Interaction I-45: Answer a call.
    /// Interaction I-46: Take over a call.
    public func answering(_ callId: String, reply: CallReply, reason: String? = nil, me: String, at now: Date) throws -> CallAnswer {
        guard let call = self.call(callId), call.cancelledAt == nil else { throw TowerError.notFound("That call is over") }
        guard let mine = call.rungs.first(where: { $0.id == me }) else { throw TowerError.notAuthorized("Only the crew can answer") }
        var why: String?
        if let there = call.answer {
            guard mine.duty == .brigadier, there.personId != me else { throw TowerError.invalid("\(there.name) already answered") }
            why = Self.clean(reason ?? "")
            guard why?.isEmpty == false else { throw TowerError.invalid("Say why you're taking over. The crew will see it.") }
        }
        return CallAnswer(personId: me, name: mine.name, duty: mine.duty, reply: reply, at: now, reason: why)
    }

    /// Records an answer that was sent or that arrived.
    public mutating func record(_ answer: CallAnswer, for callId: String) {
        guard let i = calls.firstIndex(where: { $0.id == callId }), !calls[i].answers.contains(where: { $0.personId == answer.personId && $0.reason == answer.reason }) else { return }
        calls[i].answers.append(answer)
    }

    /// The passenger doesn't need help any more.
    /// Interaction I-47: Cancel a call.
    public mutating func cancel(_ callId: String, at now: Date) {
        guard let i = calls.firstIndex(where: { $0.id == callId }), calls[i].isOpen else { return }
        calls[i].cancelledAt = now
    }

    /// This device has sounded for a call.
    public mutating func markAlerted(_ callId: String) { alerted = Array((alerted.filter { $0 != callId } + [callId]).suffix(Self.maxCalls)) }

    /// Forgets the calls and the list of a room that was deleted from this device.
    public mutating func forget(_ roomId: String) {
        calls.removeAll { $0.bayId == roomId || $0.loungeId == roomId }
        boards.removeAll { $0.id == roomId || $0.loungeId == roomId }
    }

    // MARK: How the crew does

    /// How often this person answered when asked, as a tier. New until there have been three.
    public func record(of personId: String, at now: Date) -> (tier: TrustTier, calls: Int) {
        let answered = calls.filter { $0.answers.min { $0.at < $1.at }?.personId == personId }.count
        let missed = calls.filter { $0.missed(at: now).contains { $0.id == personId } && !$0.answers.contains { $0.personId == personId } }.count
        let total = answered + missed
        return (TrustTier.tier(score: total == 0 ? 0 : Double(answered) / Double(total), flights: total), total)
    }

    // MARK: What arrives

    /// Applies one package about calls. The sender's account comes from the sealed envelope.
    public mutating func receive(_ package: JetStreamPackage, from sender: String, me: String, book: LoungeBook, at now: Date) -> LoungeOutcome {
        guard sender != me, let room = book.room(package.thread), room.state == .joined else {
            return package.kind == .crewAnswer ? receiveAnswer(package, from: sender, me: me, book: book, at: now) : .ignored
        }
        switch package.kind {
        case .callBoard:
            // Only from the Captain of that very room.
            guard sender == room.hostId, var board = package.board, board.captainId == sender, board.rungs.count <= LoungeBook.maxMembers,
                  Set(board.rungs.map(\.id)).count == board.rungs.count,
                  room.isCrewBay ? (board.id == room.id && board.loungeId == room.serves) : board.loungeId == room.id else { return .ignored }
            if !room.isCrewBay { board.passengers = boards.first { $0.id == board.id }?.passengers }
            board.loungeName = LoungeBook.clean(board.loungeName)
            board.rungs = board.rungs.map { CallRung(id: $0.id, name: LoungeBook.clean($0.name), duty: $0.duty) }
            board.passengers = board.passengers.map { $0.prefix(LoungeBook.maxMembers).map { CallPassenger(id: $0.id, name: LoungeBook.clean($0.name)) } }
            store(board)
            return .updated(room: room.id)

        case .crewCall:
            // The Captain must have listed this person as someone who may call.
            guard room.isCrewBay, let board = boards.first(where: { $0.id == room.id }), var call = package.call, call.bayId == room.id,
                  let caller = board.passengers?.first(where: { $0.id == sender }), self.call(call.id) == nil,
                  calls.filter({ $0.callerId == sender && $0.isOpen }).count < Self.maxOpenPerPassenger else { return .ignored }
            call.loungeId = board.loungeId; call.callerId = sender; call.callerName = caller.name
            call.note = Self.clean(call.note)
            // The Captain's list decides who is asked, and a wrong clock can't start it in the future.
            call.rungs = board.rungs
            call.openedAt = min(max(call.openedAt, now.addingTimeInterval(-86_400)), now)
            call.answers = []; call.cancelledAt = nil
            add(call)
            return .line(room: room.id, text: "\(caller.name) called the crew" + (call.urgent ? ", urgent" : "") + (call.note.isEmpty ? "" : ": \(call.note)"))

        case .crewCancel:
            guard let id = package.callId, let call = self.call(id), call.callerId == sender, call.isOpen else { return .ignored }
            cancel(id, at: now)
            return .line(room: room.id, text: "\(call.callerName) no longer needs help")

        case .crewAnswer:
            return receiveAnswer(package, from: sender, me: me, book: book, at: now)

        default:
            return .ignored
        }
    }

    /// An answer reaches the passenger and the rest of the crew. Only someone who could be asked counts.
    private mutating func receiveAnswer(_ package: JetStreamPackage, from sender: String, me: String, book: LoungeBook, at now: Date) -> LoungeOutcome {
        guard let id = package.callId, let call = self.call(id), call.cancelledAt == nil, var answer = package.answer,
              let who = call.rungs.first(where: { $0.id == sender }) else { return .ignored }
        // Two people answering at the same moment is fine: the earliest stands. A reason is only the Brigadier's to give.
        if answer.reason != nil, who.duty != .brigadier { return .ignored }
        answer.personId = sender; answer.name = who.name; answer.duty = who.duty
        answer.at = min(max(answer.at, call.openedAt), now)
        answer.reason = answer.reason.map(Self.clean)
        let stood = call.answer
        record(answer, for: id)
        guard self.call(id)?.answer?.personId != stood?.personId else { return .updated(room: call.bayId) }
        if call.callerId == me { return .line(room: call.loungeId, text: "\(who.label) answered your call: \(answer.reply.title)") }
        return .line(room: call.bayId, text: answer.reason.map { "\(who.label) took over \(call.callerName)'s call: \($0)" }
                     ?? "\(who.label) answered \(call.callerName): \(answer.reply.title)")
    }

    /// One short line, whatever a sender wrote.
    private static func clean(_ text: String) -> String {
        String(text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines).prefix(CrewCall.maxNote))
    }
}
