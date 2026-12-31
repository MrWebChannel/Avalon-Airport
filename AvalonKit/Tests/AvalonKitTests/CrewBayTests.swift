import XCTest
@testable import Model
@testable import JetStream
import Engine

// Build 47: Crew Bay and the call ladder. Kole is the Captain, Pia the passenger, Cy the crew, Al the pilot, Bo the Brigadier.
final class CrewBayTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let hour: TimeInterval = 3_600
    let kole = LoungeMember(id: "K", name: "Kole", username: "koldwyn", role: .captain, joined: true, checked: true)

    func person(_ id: String, _ name: String) -> LoungeMember { LoungeMember(id: id, name: name, username: name.lowercased(), role: .passenger, checked: true) }
    func over(_ p: JetStreamPackage) throws -> JetStreamPackage { try .fromYAML(p.yaml()) }

    /// One device: its rooms and its calls.
    struct Device { var id: String; var book = LoungeBook(); var calls = CrewCalls() }

    /// Invites someone and lets them join, on both devices.
    func bring(_ who: LoungeMember, into roomId: String, duty: CrewDuty? = nil, host: inout Device, guest: inout Device) throws {
        host.book.addInvited(try host.book.inviting(who, as: duty?.role ?? .passenger, to: roomId, by: "K", duty: duty), to: roomId)
        let room = try XCTUnwrap(host.book.room(roomId)), listed = try XCTUnwrap(room.member(who.id))
        XCTAssertEqual(guest.book.receive(try over(.invitation(to: listed, room: room, by: kole, at: t0)), from: "K", me: who.id, at: t0, verified: ["K": "Kole"]), .invitation(room: roomId))
        try guest.book.join(roomId, me: who.id, at: t0)
        let mine = try XCTUnwrap(guest.book.room(roomId))
        _ = host.book.receive(try over(.event(.loungeJoin, room: mine, from: who.name, member: mine.member(who.id), at: t0)), from: who.id, me: "K", at: t0)
    }

    /// Everyone in place, with the Captain's lists delivered.
    func crewed(_ duties: [(String, String, CrewDuty)] = [("C", "Cy", .crew), ("A", "Al", .pilot), ("B", "Bo", .brigadier)]) throws -> (devices: [String: Device], lounge: String, bay: String) {
        var host = Device(id: "K"), devices: [String: Device] = [:]
        let lounge = try host.book.open(name: "Sunday hike", journeyTitle: nil, me: kole, at: t0).id
        let bay = try host.book.open(name: "Hike crew", journeyTitle: nil, me: kole, at: t0, crewBayFor: lounge).id
        var pia = Device(id: "P")
        try bring(person("P", "Pia"), into: lounge, host: &host, guest: &pia)
        devices["P"] = pia
        for (id, name, duty) in duties {
            var d = Device(id: id)
            try bring(person(id, name), into: bay, duty: duty, host: &host, guest: &d)
            devices[id] = d
        }
        for notice in host.calls.refreshBoards(book: host.book, me: "K") {
            var package = JetStreamPackage.event(.callBoard, room: try XCTUnwrap(host.book.room(notice.roomId)), from: "Kole", at: t0)
            package.board = host.calls.board(toRoom: notice.roomId)
            for id in notice.to { XCTAssertEqual(devices[id]?.receive(try over(package), from: "K", at: t0), .updated(room: notice.roomId)) }
        }
        devices["K"] = host
        return (devices, lounge, bay)
    }

    func callPackage(_ call: CrewCall) throws -> JetStreamPackage {
        var p = JetStreamPackage(kind: .crewCall, thread: call.bayId, fromName: call.callerName, text: "", sentAt: t0)
        p.call = call
        return try over(p)
    }

    func answerPackage(_ answer: CallAnswer, _ call: CrewCall) throws -> JetStreamPackage {
        var p = JetStreamPackage(kind: .crewAnswer, thread: call.bayId, fromName: "x", text: "", sentAt: t0)
        p.callId = call.id; p.answer = answer
        return try over(p)
    }

    func testTheLadderGoesUpOneHourAtATimeAndSkipsMissingRoles() throws {
        let (devices, lounge, _) = try crewed()
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "Which trail?", urgent: false, me: "P", name: "Pia", at: t0)
        XCTAssertEqual(call.steps.map { $0.map(\.id) }, [["C"], ["A"], ["K"]], "Crew, pilot, no Co-Captain, Captain; the Brigadier isn't on it")
        guard case .asking(let first, let until, let next) = call.stage(at: t0.addingTimeInterval(60)) else { return XCTFail("Not asking") }
        XCTAssertEqual(first.map(\.id), ["C"]); XCTAssertEqual(next.map(\.id), ["A"]); XCTAssertEqual(until, t0.addingTimeInterval(hour))
        guard case .asking(let second, _, _) = call.stage(at: t0.addingTimeInterval(hour)) else { return XCTFail("Not asking") }
        XCTAssertEqual(second.map(\.id), ["A"])
        XCTAssertFalse(call.isAsking("K", at: t0.addingTimeInterval(hour)))
        XCTAssertTrue(call.isAsking("K", at: t0.addingTimeInterval(2 * hour)))
        XCTAssertEqual(call.stage(at: t0.addingTimeInterval(3 * hour)), .unanswered)
        XCTAssertNil(call.turn(of: "B"))
    }

    func testOnlyACaptainMeansStraightToTheCaptain() throws {
        let (devices, lounge, _) = try crewed([])
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "", urgent: false, me: "P", name: "Pia", at: t0)
        XCTAssertTrue(call.isAsking("K", at: t0))
    }

    func testAnUrgentCallAsksEveryoneAtOnce() throws {
        let (devices, lounge, _) = try crewed()
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "Hurt ankle", urgent: true, me: "P", name: "Pia", at: t0)
        XCTAssertEqual(call.steps.count, 1)
        XCTAssertTrue(["C", "A", "K"].allSatisfy { call.isAsking($0, at: t0) })
    }

    func testCallAnswerAndWhatEveryoneSees() throws {
        var (devices, lounge, bay) = try crewed()
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "Which\ntrail?", urgent: false, me: "P", name: "Pia", at: t0)
        devices["P"]?.calls.add(call)
        XCTAssertThrowsError(try devices["P"]?.calls.calling(from: lounge, note: "", urgent: false, me: "P", name: "Pia", at: t0), "One open call at a time")
        for id in ["C", "A", "K"] {
            XCTAssertEqual(devices[id]?.receive(try callPackage(call), from: "P", at: t0), .line(room: bay, text: "Pia called the crew: Which trail?"))
        }
        let later = t0.addingTimeInterval(1.5 * hour)
        let answer = try XCTUnwrap(devices["A"]).calls.answering(call.id, reply: .onIt, me: "A", at: later)
        devices["A"]?.calls.record(answer, for: call.id)
        XCTAssertEqual(devices["P"]?.receive(try answerPackage(answer, call), from: "A", at: later), .line(room: lounge, text: "Al (Pilot) answered your call: I'm on it"))
        XCTAssertEqual(devices["C"]?.receive(try answerPackage(answer, call), from: "A", at: later), .line(room: bay, text: "Al (Pilot) answered Pia: I'm on it"))
        XCTAssertThrowsError(try devices["C"]?.calls.answering(call.id, reply: .onIt, me: "C", at: later), "Someone has it")
        // The crew had their hour and missed it; the pilot didn't.
        let seen = try XCTUnwrap(devices["C"]?.calls.call(call.id))
        XCTAssertEqual(seen.missed(at: later.addingTimeInterval(9 * hour)).map(\.id), ["C"], "The clock stops at the answer")
        XCTAssertEqual(devices["C"]?.calls.record(of: "C", at: later).calls, 1)
        XCTAssertEqual(devices["C"]?.calls.record(of: "C", at: later).tier, .new, "Too few to judge")
        XCTAssertEqual(devices["C"]?.calls.record(of: "K", at: later).calls, 0, "The Captain was never asked")
    }

    func testTheBrigadierTakesOverWithAReason() throws {
        var (devices, lounge, bay) = try crewed()
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "", urgent: false, me: "P", name: "Pia", at: t0)
        for id in ["C", "A", "B"] { _ = devices[id]?.receive(try callPackage(call), from: "P", at: t0) }
        devices["P"]?.calls.add(call)
        let first = try XCTUnwrap(devices["C"]).calls.answering(call.id, reply: .fewMinutes, me: "C", at: t0.addingTimeInterval(60))
        for id in ["P", "A", "B"] { _ = devices[id]?.receive(try answerPackage(first, call), from: "C", at: t0.addingTimeInterval(60)) }
        XCTAssertThrowsError(try devices["B"]?.calls.answering(call.id, reply: .onIt, me: "B", at: t0.addingTimeInterval(90)), "Needs a reason")
        let over = try XCTUnwrap(devices["B"]).calls.answering(call.id, reply: .onIt, reason: "She's my client", me: "B", at: t0.addingTimeInterval(90))
        XCTAssertEqual(devices["A"]?.receive(try answerPackage(over, call), from: "B", at: t0.addingTimeInterval(90)), .line(room: bay, text: "Bo (Brigadier) took over Pia's call: She's my client"))
        XCTAssertEqual(devices["P"]?.receive(try answerPackage(over, call), from: "B", at: t0.addingTimeInterval(90)), .line(room: lounge, text: "Bo (Brigadier) answered your call: I'm on it"))
        // The pilot can't pretend to take over.
        var fake = over; fake.personId = "B"; fake.duty = .brigadier
        XCTAssertEqual(devices["C"]?.receive(try answerPackage(fake, call), from: "A", at: t0.addingTimeInterval(95)), .ignored)
    }

    func testOnlyListedPassengersCanCallAndOnlyCrewCanAnswer() throws {
        var (devices, lounge, bay) = try crewed()
        var call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "", urgent: false, me: "P", name: "Pia", at: t0)
        XCTAssertEqual(devices["C"]?.receive(try callPackage(call), from: "E", at: t0), .ignored, "A stranger who knows the id")
        // A changed ladder and someone else's name are replaced by the Captain's list.
        call.callerName = "Kole"; call.rungs = [CallRung(id: "C", name: "Cy", duty: .captain)]; call.openedAt = t0.addingTimeInterval(9_999)
        _ = devices["C"]?.receive(try callPackage(call), from: "P", at: t0)
        let kept = try XCTUnwrap(devices["C"]?.calls.call(call.id))
        XCTAssertEqual(kept.callerName, "Pia"); XCTAssertEqual(kept.steps.count, 3); XCTAssertEqual(kept.openedAt, t0)
        let fake = CallAnswer(personId: "C", name: "Cy", duty: .crew, reply: .onIt, at: t0, reason: nil)
        devices["P"]?.calls.add(call)
        XCTAssertEqual(devices["P"]?.receive(try answerPackage(fake, call), from: "E", at: t0), .ignored)
        XCTAssertFalse(try XCTUnwrap(devices["K"]).calls.canCall(from: lounge, me: "K"), "Crew don't call themselves")
        XCTAssertNil(devices["P"]?.book.room(bay), "The passenger never gets Crew Bay itself")
        XCTAssertNil(devices["P"]?.calls.boards.first?.passengers)
    }

    func testCancelAndClosingTheBay() throws {
        var (devices, lounge, bay) = try crewed()
        let call = try XCTUnwrap(devices["P"]).calls.calling(from: lounge, note: "", urgent: false, me: "P", name: "Pia", at: t0)
        _ = devices["C"]?.receive(try callPackage(call), from: "P", at: t0)
        var p = JetStreamPackage(kind: .crewCancel, thread: bay, fromName: "Pia", text: "", sentAt: t0); p.callId = call.id
        XCTAssertEqual(devices["C"]?.receive(try over(p), from: "A", at: t0), .ignored, "Only the caller cancels")
        XCTAssertEqual(devices["C"]?.receive(try over(p), from: "P", at: t0), .line(room: bay, text: "Pia no longer needs help"))
        XCTAssertEqual(devices["C"]?.calls.record(of: "C", at: t0.addingTimeInterval(9 * hour)).calls, 0, "Nothing was missed")
        var host = try XCTUnwrap(devices["K"])
        host.book.leave(bay, me: "K")
        XCTAssertFalse(host.calls.refreshBoards(book: host.book, me: "K").isEmpty)
        XCTAssertEqual(host.calls.board(toRoom: lounge)?.rungs, [])
        XCTAssertTrue(host.calls.refreshBoards(book: host.book, me: "K").isEmpty, "Told once")
    }

    func testWhoMayBeBroughtIntoCrewBay() throws {
        var (devices, lounge, bay) = try crewed()
        var host = try XCTUnwrap(devices.removeValue(forKey: "K"))
        XCTAssertThrowsError(try host.book.inviting(person("P", "Pia"), as: .observer, to: bay, by: "K", duty: .crew), "A passenger can't be in Crew Bay")
        XCTAssertThrowsError(try host.book.inviting(person("Z", "Zoe"), as: .passenger, to: bay, by: "K"), "Needs a duty")
        XCTAssertThrowsError(try host.book.inviting(person("Z", "Zoe"), as: .passenger, to: lounge, by: "K", duty: .crew), "No duties in a Lounge")
        XCTAssertThrowsError(try host.book.open(name: "Second", journeyTitle: nil, me: kole, at: t0, crewBayFor: lounge))
        XCTAssertThrowsError(try host.book.open(name: "Nested", journeyTitle: nil, me: kole, at: t0, crewBayFor: bay))
        // What is signed names the duty, so a yes for Crew can't be used for Brigadier.
        XCTAssertNotEqual(HumanRequest.inviteToLounge("Z", person: "Zoe", role: .observer, roomId: bay, room: "Hike crew", by: "K", duty: .crew),
                          HumanRequest.inviteToLounge("Z", person: "Zoe", role: .observer, roomId: bay, room: "Hike crew", by: "K", duty: .brigadier))
        // A Co-Captain can't slip in a Brigadier through a list.
        host.book.addInvited(try host.book.inviting(person("O", "Ora"), as: .coCaptain, to: bay, by: "K", duty: .coCaptain), to: bay)
        XCTAssertEqual(host.book.room(bay)?.member("O")?.role, .coCaptain)
        XCTAssertEqual(host.book.room(bay)?.dutiesToGive("K").contains(.brigadier), true)
        XCTAssertEqual(host.book.room(bay)?.dutiesToGive("O"), [], "Not until she joins")
    }
}

extension CrewBayTests.Device {
    mutating func receive(_ package: JetStreamPackage, from sender: String, at now: Date) -> LoungeOutcome {
        calls.receive(package, from: sender, me: id, book: book, at: now)
    }
}
