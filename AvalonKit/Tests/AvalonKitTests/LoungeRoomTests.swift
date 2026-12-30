import XCTest
@testable import Model
@testable import JetStream

// Build 37: named Lounges. Each test plays several devices, each with its own book.
final class LoungeRoomTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let kole = LoungeMember(id: "K", name: "Kole Koldwyn", username: "koldwyn", role: .captain, joined: true)
    let ana = LoungeMember(id: "A", name: "Ana Ruiz", username: "ana", role: .passenger)
    let ben = LoungeMember(id: "B", name: "Ben", username: "ben", role: .passenger)
    let eve = LoungeMember(id: "E", name: "Eve", username: "eve", role: .passenger)

    /// Sends a package the way Jet-Stream does: as YAML.
    func over(_ p: JetStreamPackage) throws -> JetStreamPackage { try .fromYAML(p.yaml()) }

    func say(_ text: String, in room: LoungeRoom, as name: String) throws -> JetStreamPackage {
        try over(.lounge(text: text, from: name, thread: room.id, threadTitle: room.name, at: now))
    }

    func event(_ kind: JetStreamKind, _ room: LoungeRoom, _ from: LoungeMember, member: LoungeMember? = nil, card: Bool = false) throws -> JetStreamPackage {
        try over(.event(kind, room: room, from: from.name, member: member, withCard: card, at: now))
    }

    /// The account lookup the app does for everyone new.
    func check(_ book: inout LoungeBook, real: [LoungeMember]) {
        for p in book.unchecked {
            book.recordCheck(p.id, username: p.username, accountName: real.first { $0.id == p.id && $0.username == p.username }?.name)
        }
    }

    /// Kole's book with one Lounge, and the invited person's book after they accepted.
    func lounge(with person: LoungeMember, as role: TowerRole = .passenger) throws -> (host: LoungeBook, guest: LoungeBook, id: String) {
        var host = LoungeBook(), guest = LoungeBook()
        let id = try host.open(name: "Sunday hike", journeyTitle: "Explore SoCal", me: kole, at: now).id
        host.addInvited(try host.inviting(person, as: role, to: id, by: "K"), to: id)
        XCTAssertEqual(guest.receive(try event(.loungeInvite, host.room(id)!, kole, card: true), from: "K", me: person.id, at: now), .invitation(room: id))
        check(&guest, real: [kole, ana, ben, eve])
        try guest.join(id, me: person.id, at: now)
        guard case .line = host.receive(try event(.loungeJoin, guest.room(id)!, person), from: person.id, me: "K", at: now) else { XCTFail("No join line"); return (host, guest, id) }
        return (host, guest, id)
    }

    func testInviteAcceptAndTalk() throws {
        var (host, guest, id) = try lounge(with: ana)
        XCTAssertEqual(host.room(id)?.joinedMembers.map(\.id), ["K", "A"])
        XCTAssertEqual(guest.room(id)?.name, "Sunday hike")
        XCTAssertEqual(guest.room(id)?.journeyTitle, "Explore SoCal")
        XCTAssertEqual(guest.room(id)?.member("A")?.invitedBy, "Kole Koldwyn (@koldwyn)")
        XCTAssertEqual(guest.receive(try say("Hello?", in: host.room(id)!, as: "Kole"), from: "K", me: "A", at: now), .message(room: id))
        XCTAssertEqual(host.receive(try say("Hi", in: host.room(id)!, as: "Ana"), from: "A", me: "K", at: now), .message(room: id))
        XCTAssertEqual(guest.room(id)?.unread, 1)
        let colors = host.room(id)!.members.compactMap(\.color)
        XCTAssertEqual(Set(colors).count, 2, "Everyone keeps their own color")
    }

    func testAStrangersMessageShowsNothing() throws {
        var (host, _, id) = try lounge(with: ana)
        XCTAssertEqual(host.receive(try say("Buy now", in: host.room(id)!, as: "Kole"), from: "E", me: "K", at: now), .ignored, "Even knowing the Lounge's id")
        let elsewhere = LoungeRoom(id: "J-1", name: "x", journeyTitle: nil, hostId: "E", members: [], state: .joined, inviterId: nil, since: now)
        XCTAssertEqual(host.receive(try say("Hello", in: elsewhere, as: "Eve"), from: "E", me: "K", at: now), .ignored)
        XCTAssertEqual(host.rooms.count, 1)
    }

    func testNothingButTheInvitationUntilAccepted() throws {
        var host = LoungeBook(), guest = LoungeBook()
        let id = try host.open(name: "Hike", journeyTitle: nil, me: kole, at: now).id
        host.addInvited(try host.inviting(ana, as: .passenger, to: id, by: "K"), to: id)
        _ = guest.receive(try event(.loungeInvite, host.room(id)!, kole, card: true), from: "K", me: "A", at: now)
        XCTAssertTrue(guest.invitations.isEmpty, "Not shown before the inviter's @username is checked")
        XCTAssertThrowsError(try guest.join(id, me: "A", at: now))
        XCTAssertEqual(guest.receive(try say("psst", in: host.room(id)!, as: "Kole"), from: "K", me: "A", at: now), .ignored)
        XCTAssertEqual(host.receive(try say("early", in: host.room(id)!, as: "Ana"), from: "A", me: "K", at: now), .ignored, "Invited isn't joined")
        check(&guest, real: [kole])
        XCTAssertEqual(guest.invitations.map(\.id), [id])
    }

    func testAnInvitationThatPretendsToBeSomeoneElseIsDropped() throws {
        // Eve writes Kole's name and @username on her own account's invitation.
        var fake = kole; fake.id = "E"
        var evil = LoungeBook(), guest = LoungeBook()
        let id = try evil.open(name: "Protected Estate", journeyTitle: nil, me: fake, at: now).id
        evil.addInvited(try evil.inviting(ana, as: .passenger, to: id, by: "E"), to: id)
        _ = guest.receive(try event(.loungeInvite, evil.room(id)!, fake, card: true), from: "E", me: "A", at: now)
        check(&guest, real: [kole, eve])
        XCTAssertTrue(guest.rooms.isEmpty)

        // Or sends a card that names Kole as the inviter.
        var koles = LoungeBook()
        let real = try koles.open(name: "Real", journeyTitle: nil, me: kole, at: now).id
        koles.addInvited(try koles.inviting(ana, as: .passenger, to: real, by: "K"), to: real)
        XCTAssertEqual(guest.receive(try event(.loungeInvite, koles.room(real)!, kole, card: true), from: "E", me: "A", at: now), .ignored)
    }

    func testAPackageCantVouchForItself() throws {
        var card = JetStreamPackage(kind: .loungeInvite, thread: "X", fromName: "Eve", text: "", sentAt: now)
        var sure = eve; sure.role = .captain; sure.joined = true; sure.checked = true
        var me = ana; me.checked = true
        card.room = LoungeCard(id: "X", name: "X", journeyTitle: nil, hostId: "E", members: [sure, me])
        var guest = LoungeBook()
        _ = guest.receive(try over(card), from: "E", me: "A", at: now)
        XCTAssertTrue(guest.invitations.isEmpty)
    }

    func testOnlyTheCaptainAndCoCaptainsInvite() throws {
        let (host, guest, id) = try lounge(with: ana)
        XCTAssertThrowsError(try guest.inviting(ben, as: .passenger, to: id, by: "A"))
        XCTAssertThrowsError(try host.inviting(ana, as: .passenger, to: id, by: "K"), "Already here")
        var noHandle = ben; noHandle.username = nil
        XCTAssertThrowsError(try host.inviting(noHandle, as: .passenger, to: id, by: "K"))

        // A passenger's app that announces someone anyway is ignored by the others.
        var room = guest.room(id)!; room.members.append(eve)
        var h = host
        XCTAssertEqual(h.receive(try event(.loungeRoster, room, ana, member: eve, card: true), from: "A", me: "K", at: now), .ignored)
        XCTAssertNil(h.room(id)?.member("E"))

        // A Co-Captain can invite a passenger, but not make another Co-Captain.
        let (_, co, id2) = try lounge(with: ben, as: .coCaptain)
        XCTAssertNoThrow(try co.inviting(ana, as: .passenger, to: id2, by: "B"))
        XCTAssertThrowsError(try co.inviting(ana, as: .coCaptain, to: id2, by: "B"))
    }

    func testTheOthersLearnWhoWasInvited() throws {
        var (host, guest, id) = try lounge(with: ana)
        let listed = try host.inviting(ben, as: .passenger, to: id, by: "K")
        host.addInvited(listed, to: id)
        XCTAssertEqual(guest.receive(try event(.loungeRoster, host.room(id)!, kole, member: listed, card: true), from: "K", me: "A", at: now, verified: ["B": "Ben"]),
                       .line(room: id, text: "Kole Koldwyn (@koldwyn) invited Ben (@ben)"))
        XCTAssertEqual(guest.room(id)?.member("B")?.joined, false)
        XCTAssertEqual(guest.receive(try event(.loungeJoin, host.room(id)!, ben), from: "B", me: "A", at: now),
                       .line(room: id, text: "Ben (@ben) joined, invited by Kole Koldwyn (@koldwyn)"))
        XCTAssertEqual(guest.receive(try say("Hi all", in: host.room(id)!, as: "Ben"), from: "B", me: "A", at: now), .message(room: id))
    }

    // MARK: Build 42

    /// Finding 4: only the inviter, the invited person and a number.
    func testAnInvitationHoldsNoOtherNames() throws {
        var (host, _, id) = try lounge(with: ana)
        let listed = try host.inviting(ben, as: .passenger, to: id, by: "K")
        host.addInvited(listed, to: id)
        let sent = JetStreamPackage.invitation(to: listed, room: host.room(id)!, by: host.room(id)!.member("K")!, at: now)
        XCTAssertFalse(try sent.yaml().contains("Ana"))
        XCTAssertEqual(sent.room?.members.map(\.id), ["K", "B"])
        XCTAssertEqual(sent.room?.count, 2)
        // A sender who puts the whole list in anyway doesn't get it stored.
        var guest = LoungeBook()
        _ = guest.receive(try event(.loungeInvite, host.room(id)!, kole, card: true), from: "K", me: "B", at: now)
        XCTAssertEqual(guest.room(id)?.members.map(\.id), ["K", "B"])
        XCTAssertEqual(guest.room(id)?.count, 2)
        // Nor does a list that arrives before they accept.
        XCTAssertEqual(guest.receive(try event(.loungeRoster, host.room(id)!, kole, card: true), from: "K", me: "B", at: now), .ignored)
        XCTAssertNil(guest.room(id)?.member("A"))
    }

    /// Ana is in; Ben accepts. Everyone ends up knowing everyone, each from the person's own device.
    func testNewcomersAndMembersIntroduceThemselves() throws {
        var (host, first, id) = try lounge(with: ana)
        let listed = try host.inviting(ben, as: .passenger, to: id, by: "K")
        host.addInvited(listed, to: id)
        var second = LoungeBook()
        _ = second.receive(try over(.invitation(to: listed, room: host.room(id)!, by: host.room(id)!.member("K")!, at: now)), from: "K", me: "B", at: now, verified: ["K": "Kole Koldwyn"])
        try second.join(id, me: "B", at: now)
        _ = host.receive(try event(.loungeJoin, second.room(id)!, ben, member: second.room(id)!.member("B")), from: "B", me: "K", at: now)
        let names: [String: String?] = ["A": "Ana Ruiz", "B": "Ben"]
        _ = second.receive(try event(.loungeRoster, host.room(id)!, kole, card: true), from: "K", me: "B", at: now, verified: names)
        _ = first.receive(try event(.loungeRoster, host.room(id)!, kole, card: true), from: "K", me: "A", at: now, verified: names)
        // Finding 5: the Captain's list alone doesn't make someone joined.
        XCTAssertEqual(second.room(id)?.member("A")?.joined, false)
        XCTAssertEqual(second.room(id)?.presentMembers.count, 3)
        XCTAssertTrue(second.greetings(me: "B")[0].people.contains("A"))
        XCTAssertEqual(first.receive(try event(.loungeJoin, second.room(id)!, ben, member: second.room(id)!.member("B")), from: "B", me: "A", at: now), .updated(room: id))
        XCTAssertEqual(second.receive(try event(.loungeJoin, first.room(id)!, ana, member: first.room(id)!.member("A")), from: "A", me: "B", at: now), .updated(room: id))
        XCTAssertEqual(first.room(id)?.joinedMembers.count, 3)
        XCTAssertEqual(second.room(id)?.joinedMembers.count, 3)
        second.markGreeted(["K", "A"], in: id)
        XCTAssertTrue(second.greetings(me: "B").isEmpty)
    }

    /// Finding 2: a list from before someone left, arriving late.
    func testAnOldListCantBringBackSomeoneWhoLeft() throws {
        var (host, first, id) = try lounge(with: ana)
        let listed = try host.inviting(ben, as: .passenger, to: id, by: "K")
        host.addInvited(listed, to: id)
        _ = host.receive(try event(.loungeJoin, host.room(id)!, ben, member: listed), from: "B", me: "K", at: now)
        let old = host.room(id)!
        let names: [String: String?] = ["B": "Ben"]
        _ = first.receive(try event(.loungeRoster, old, kole, card: true), from: "K", me: "A", at: now, verified: names)
        _ = first.receive(try event(.loungeLeave, old, ben, member: listed), from: "B", me: "A", at: now)
        XCTAssertNil(first.room(id)?.member("B"))
        _ = first.receive(try event(.loungeRoster, old, kole, card: true), from: "K", me: "A", at: now, verified: names)
        XCTAssertNil(first.room(id)?.member("B"), "The old list must not bring Ben back")

        // Even when the news that he left comes first.
        var late = try lounge(with: ana).guest
        let lateId = late.rooms[0].id
        var room = late.room(lateId)!; room.members.append(listed)
        _ = late.receive(try event(.loungeLeave, room, ben, member: listed), from: "B", me: "A", at: now)
        _ = late.receive(try event(.loungeRoster, room, kole, card: true), from: "K", me: "A", at: now)
        XCTAssertNil(late.room(lateId)?.member("B"))

        // A new invitation does.
        _ = host.receive(try event(.loungeLeave, old, ben, member: listed), from: "B", me: "K", at: now)
        let again = try host.inviting(ben, as: .passenger, to: id, by: "K")
        host.addInvited(again, to: id)
        _ = first.receive(try event(.loungeRoster, host.room(id)!, kole, member: again, card: true), from: "K", me: "A", at: now, verified: names)
        XCTAssertEqual(first.room(id)?.member("B")?.joined, false)
        // And an acceptance of the first invitation doesn't answer the second.
        XCTAssertEqual(first.receive(try event(.loungeJoin, old, ben, member: listed), from: "B", me: "A", at: now), .ignored)
    }

    /// Finding 5: a name isn't shown until the account behind it is checked.
    func testAnUncheckedNameIsNotShown() throws {
        XCTAssertEqual(ana.shownName, "Unconfirmed person")
        XCTAssertFalse(ana.label.contains("Ana"))
        let (host, guest, id) = try lounge(with: ana)
        var room = host.room(id)!; room.members.append(eve)
        var checked = guest
        let line = checked.receive(try event(.loungeRoster, room, kole, member: eve, card: true), from: "K", me: "A", at: now, verified: ["E": nil])
        XCTAssertEqual(line, .line(room: id, text: "Kole Koldwyn (@koldwyn) invited Unconfirmed person"))
        XCTAssertEqual(checked.room(id)?.member("E")?.checked, false)
    }

    /// Finding 2: what couldn't be sent is kept, also after a restart.
    func testNoticesAreKeptUntilSent() throws {
        var (host, _, id) = try lounge(with: ana)
        host.add(LoungeNotice(id: "N", roomId: id, kind: .loungeRemove, member: ana, to: ["A"]))
        var saved = try JSONDecoder().decode(LoungeBook.self, from: JSONEncoder().encode(host))
        XCTAssertEqual(saved.notices?.map(\.id), ["N"])
        saved.sent("N")
        XCTAssertEqual(saved.notices, [])
    }

    // MARK: Build 43

    /// Finding 3: a device that appears later gets nothing until it is allowed.
    func testANewDeviceWaitsForAYes() {
        var trust = DeviceTrust()
        XCTAssertEqual(trust.use(["one"], for: "A").keys, ["one"], "Someone I haven't met")
        trust.meet("A", with: ["one"])
        var result = trust.use(["one", "two"], for: "A")
        XCTAssertEqual(result.keys, ["one"])
        XCTAssertTrue(result.isNew)
        result = trust.use(["one", "two"], for: "A")
        XCTAssertFalse(result.isNew, "Pointed out once")
        trust.meet("A", with: ["one", "two"])
        XCTAssertEqual(trust.use(["one", "two"], for: "A").keys, ["one"], "Meeting again doesn't allow it")
        XCTAssertEqual(trust.use(["two"], for: "A").keys, [], "Not even when it replaced the old one")
        trust.allowNew(for: "A", listed: ["two"])
        XCTAssertEqual(trust.use(["two"], for: "A").keys, ["two"])
        XCTAssertNil(trust.waiting["A"])
    }

    /// Finding 8: the same package under another number does nothing.
    func testAPackageIsAppliedOnce() throws {
        var (_, guest, id) = try lounge(with: ana)
        let package = try say("Pay me", in: guest.room(id)!, as: "Kole")
        XCTAssertTrue(guest.isNew(package, from: "K"))
        guest.remember(package, from: "K")
        XCTAssertFalse(guest.isNew(package, from: "K"))
        XCTAssertTrue(guest.isNew(package, from: "B"), "Another sender's own number")
        XCTAssertTrue(guest.isNew(try say("Pay me", in: guest.room(id)!, as: "Kole"), from: "K"), "The same words sent again on purpose")
    }

    func testBooksFromEarlierBuildsStillOpen() throws {
        let old = #"{"rooms":[{"id":"L","name":"Hike","hostId":"K","members":[{"id":"K","name":"Kole","username":"koldwyn","role":"captain","joined":true}],"state":"joined","since":0,"removedIds":["A"],"suggestions":[],"unread":0}],"blocked":[]}"#
        let book = try JSONDecoder().decode(LoungeBook.self, from: Data(old.utf8))
        XCTAssertEqual(book.room("L")?.removedIds, ["A"])
    }

    func testRemoveLeaveAndClose() throws {
        var (host, guest, id) = try lounge(with: ana)
        XCTAssertEqual(host.receive(try event(.loungeRemove, host.room(id)!, ana, member: kole), from: "A", me: "K", at: now), .ignored, "Nobody removes the Captain")
        let before = host.room(id)!
        host.drop("A", from: id)
        XCTAssertEqual(host.receive(try say("still here?", in: before, as: "Ana"), from: "A", me: "K", at: now), .ignored)
        _ = guest.receive(try event(.loungeRemove, before, kole, member: ana), from: "K", me: "A", at: now)
        XCTAssertEqual(guest.room(id)?.state, .removed)
        XCTAssertEqual(guest.receive(try say("secret", in: before, as: "Kole"), from: "K", me: "A", at: now), .ignored)
        // An older list can't bring her back.
        var third = try lounge(with: ben).guest
        let id3 = third.rooms[0].id
        third.drop("A", from: id3)
        var stale = third.room(id3)!; stale.members.append(ana)
        _ = third.receive(try event(.loungeRoster, stale, kole, card: true), from: "K", me: "B", at: now)
        XCTAssertNil(third.room(id3)?.member("A"))

        var (host2, guest2, id2) = try lounge(with: ana)
        _ = guest2.receive(try event(.loungeLeave, host2.room(id2)!, kole), from: "K", me: "A", at: now)
        XCTAssertEqual(guest2.room(id2)?.state, .closed, "When the Captain leaves, it closes")
        _ = host2.receive(try event(.loungeLeave, host2.room(id2)!, ana), from: "A", me: "K", at: now)
        XCTAssertEqual(host2.room(id2)?.members.map(\.id), ["K"])
    }

    func testBlockAndFlooding() throws {
        var guest = LoungeBook()
        func invitation(_ n: Int, from person: LoungeMember) throws -> LoungeOutcome {
            var book = LoungeBook()
            var captain = person; captain.role = .captain; captain.joined = true
            let id = try book.open(id: "L\(n)", name: "Room \(n)", journeyTitle: nil, me: captain, at: now).id
            book.addInvited(try book.inviting(ana, as: .passenger, to: id, by: person.id), to: id)
            return guest.receive(try event(.loungeInvite, book.room(id)!, captain, card: true), from: person.id, me: "A", at: now)
        }
        for n in 1...5 { _ = try invitation(n, from: eve) }
        XCTAssertEqual(guest.rooms.count, 3, "At most three open invitations from one person")
        guest.block(eve)
        XCTAssertTrue(guest.rooms.isEmpty)
        XCTAssertEqual(try invitation(9, from: eve), .ignored)
        XCTAssertEqual(try invitation(10, from: ben), .invitation(room: "L10"))
        guest.unblock("E")
        XCTAssertEqual(try invitation(11, from: eve), .invitation(room: "L11"))
    }

    func testAnOldLoungeCantBeTakenOver() throws {
        var (_, guest, id) = try lounge(with: ana)
        guest.leave(id, me: "A")
        var evil = LoungeBook()
        var captain = eve; captain.role = .captain
        _ = try evil.open(id: id, name: "Sunday hike", journeyTitle: nil, me: captain, at: now)
        evil.addInvited(try evil.inviting(ana, as: .passenger, to: id, by: "E"), to: id)
        XCTAssertEqual(guest.receive(try event(.loungeInvite, evil.room(id)!, captain, card: true), from: "E", me: "A", at: now), .ignored)
    }

    func testSuggestions() throws {
        var (host, _, id) = try lounge(with: ana)
        XCTAssertEqual(host.receive(try event(.loungeSuggest, host.room(id)!, ana, member: ben), from: "A", me: "K", at: now),
                       .line(room: id, text: "Ana Ruiz (@ana) suggested inviting @ben"))
        XCTAssertEqual(host.room(id)?.suggestions.map(\.username), ["ben"])
        host.addInvited(try host.inviting(ben, as: .passenger, to: id, by: "K"), to: id)
        XCTAssertEqual(host.room(id)?.suggestions, [])
    }

    func testInitialsAndLongNames() {
        XCTAssertEqual(kole.initials, "KK")
        XCTAssertEqual(LoungeMember(id: "1", name: "Dr. Kaufman", username: nil, role: .captain).initials, "DK")
        XCTAssertEqual(LoungeMember(id: "1", name: "", username: nil, role: .captain).initials, "?")
        XCTAssertEqual(LoungeBook.clean("a\nb"), "a b")
        XCTAssertEqual(LoungeBook.clean(String(repeating: "x", count: 500)).count, 60)
    }
}
