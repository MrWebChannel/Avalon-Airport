import XCTest
@testable import Model
@testable import YAML
@testable import Engine
@testable import JetStream
@testable import Passport

// Passport (build 8): Engines ask, the Passport records. Uses the Protected Estate tower from AvalonCoreTests.
extension AvalonCoreTests {

    /// Moves every request the engines make into the passport, then records any awards.
    func syncPassport(_ passport: inout Passport) {
        for r in tower.passportRequests() { passport.receive(r, at: clock.now) }
        passport.record(EngineRunner.passportAwards(for: passport, engines: tower.installedEngines, now: clock.now))
    }

    func departTrust() throws {
        let p = tower.submit(crewProposal(attorney, trust, StatusChange(status: .departed)), credentialId: attorneyCred.id)
        try tower.approve(p.id, by: captain.id)
    }

    func testEngineRulesAskForAFormOnlyOnce() throws {
        var passport = Passport()
        syncPassport(&passport)
        XCTAssertTrue(passport.forms.isEmpty, "Nothing has happened yet")

        try completeReview()
        syncPassport(&passport)
        XCTAssertEqual(passport.pendingForms.map(\.ruleId), ["pe.advisor-meeting"])
        XCTAssertEqual(passport.pendingForms.first?.ref?.boardingPassCode, "PE-101")

        syncPassport(&passport)
        XCTAssertEqual(passport.forms.count, 1, "Engines can ask again; the Passport ignores repeats")
    }

    func testVerifyingAFormPlacesATimedStamp() throws {
        var passport = Passport()
        try completeReview()
        syncPassport(&passport)
        let form = try XCTUnwrap(passport.pendingForms.first)

        clock.advance(days: 1)
        let stamp = try passport.verify(formId: form.id, note: "  Zoom, 30 minutes ", at: clock.now)
        XCTAssertEqual(stamp.ruleId, "pe.advisor-meeting")
        XCTAssertEqual(stamp.source, .person)
        XCTAssertEqual(stamp.at, clock.now)
        XCTAssertEqual(stamp.note, "Zoom, 30 minutes")
        XCTAssertEqual(passport.form(form.id)?.status, .verified)
        XCTAssertTrue(passport.pendingForms.isEmpty)
        XCTAssertNil(passport.verifyStamps())
        XCTAssertThrowsError(try passport.verify(formId: form.id, at: clock.now), "A form is answered once")
    }

    func testDecliningAFormPlacesNoStamp() throws {
        var passport = Passport()
        try completeReview()
        syncPassport(&passport)
        try passport.decline(formId: passport.pendingForms[0].id, at: clock.now)
        XCTAssertTrue(passport.stamps.isEmpty)
        syncPassport(&passport)
        XCTAssertTrue(passport.pendingForms.isEmpty, "A declined form is not asked again")
    }

    func testStampsBadgesAndCredentialLevels() throws {
        var passport = Passport()
        try completeReview()
        try departTrust()
        syncPassport(&passport)
        XCTAssertEqual(Set(passport.pendingForms.map(\.ruleId)), ["pe.advisor-meeting", "pe.attorney-intake"])
        for form in passport.pendingForms { try passport.verify(formId: form.id, at: clock.now) }
        syncPassport(&passport)
        XCTAssertEqual(passport.badges.map(\.ruleId), ["pe.estate-in-motion"])
        XCTAssertEqual(passport.badges.first?.stampIds.count, 2)
        XCTAssertEqual(passport.credentials.first?.level, 1)
        XCTAssertEqual(passport.credentials.first?.levelTitle, "Started")
        let firstAwarded = try XCTUnwrap(passport.credentials.first?.firstAwardedAt)

        // The journey shows the signing is done: the engine asks the person to confirm. No stamp until they do.
        clock.advance(days: 3)
        _ = tower.submit(Proposal(boardingPassId: sign.id, authorId: captain.id, authorType: .member,
                                  reportedAt: clock.now, message: "signed", statusChange: StatusChange(status: .landed)))
        syncPassport(&passport)
        XCTAssertFalse(passport.hasStamp("pe.trust-signed"), "Engines never stamp")
        let confirm = try XCTUnwrap(passport.pendingForms.first { $0.stampId == "pe.trust-signed" })
        XCTAssertTrue(confirm.prompt.contains("Did you do this?"))
        let stamp = try passport.verify(formId: confirm.id, at: clock.now)
        XCTAssertEqual(stamp.source, .person)
        syncPassport(&passport)
        XCTAssertEqual(Set(passport.badges.map(\.ruleId)), ["pe.estate-in-motion", "pe.trust-signed"])
        XCTAssertEqual(passport.credentials.count, 1, "A credential moves up in place")
        XCTAssertEqual(passport.credentials.first?.level, 2)
        XCTAssertEqual(passport.credentials.first?.levelTitle, "Complete")
        XCTAssertEqual(passport.credentials.first?.firstAwardedAt, firstAwarded)
        XCTAssertNil(passport.verifyStamps())
    }

    func testStampChainDetectsTampering() throws {
        var passport = Passport()
        try completeReview()
        try departTrust()
        syncPassport(&passport)
        for form in passport.pendingForms { try passport.verify(formId: form.id, at: clock.now) }
        let data = try passport.save()
        let edited = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "Met with the wealth advisor",
                                                                                 with: "Met with someone else")
        let loaded = try Passport.load(Data(edited.utf8))
        XCTAssertNotNil(loaded.verifyStamps())
        XCTAssertNil(try Passport.load(data).verifyStamps())
    }

    func testManifestHoldsLinksOnly() throws {
        var passport = Passport()
        let link = try passport.addLink(title: "Workshop recording", location: "https://example.com/rec",
                                        visibility: .shared, at: clock.now)
        XCTAssertEqual(passport.manifest.first?.id, link.id)
        try passport.addLink(title: "My notes", location: "local:notes.pdf", visibility: .personal, at: clock.now)
        XCTAssertEqual(passport.manifest.last?.localFileName, "notes.pdf")
        XCTAssertThrowsError(try passport.addLink(title: "Notes", location: "local:notes.pdf", visibility: .public, at: clock.now))
        XCTAssertThrowsError(try passport.addLink(title: "Bad", location: "ftp://example.com", visibility: .personal, at: clock.now))
        XCTAssertThrowsError(try passport.addLink(title: " ", location: "https://example.com", visibility: .personal, at: clock.now))
        passport.removeLink(link.id)
        XCTAssertEqual(passport.manifest.count, 1)
    }

    func testAScriptCanAskForAForm() {
        let runner = EngineRunner(defaults: [], runtime: StubRuntime(output: #"[{"passport":{"form":"hcs.ah-practice"}}]"#))
        XCTAssertTrue(runner.register(SampleCatalog.acceleratorPassport))
        var bp = trust
        bp.engineIds = [SampleCatalog.acceleratorPassport.id]
        let result = runner.run(EngineContext(trigger: .onSchedule, now: clock.now, journey: tower.journey, boardingPass: bp))
        XCTAssertTrue(result.findings.isEmpty, "A passport-only answer records no Finding")
        XCTAssertEqual(result.passportRequests.map(\.ruleId), ["hcs.ah-practice"])
        XCTAssertEqual(result.passportRequests.first?.kind, .form)
        XCTAssertEqual(result.passportRequests.first?.stampId, "hcs.ah-practice")
    }

    // MARK: Engine files (YAML + JavaScript)

    func testSampleEngineFileMatchesTheBuiltInEngine() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appending(path: "samples/engines/hcs-accelerator-passport.yaml"), encoding: .utf8)
        let file = try EngineDescriptor.fromYAML(text)
        let builtIn = SampleCatalog.acceleratorPassport
        XCTAssertEqual(file.tier, .package)
        XCTAssertEqual(file.script, builtIn.script)
        XCTAssertEqual(file.signature, builtIn.signature)
        XCTAssertEqual(file.passport, builtIn.passport)
        XCTAssertEqual(file.flights, ["FL-AH"])
        XCTAssertTrue(EngineRunner(defaults: []).verifySignature(file))
    }

    func testInstallingAnEngineFileUpdatesItAndAttachesItToFlights() throws {
        let yaml = """
        id: ent.check-in
        name: Enterprise check-in
        type: contentBehavior
        tier: default
        version: "1.0"
        signature: \(Hashing.sha256(""))
        flights: [FL-TR]
        passport:
          forms:
            - id: ent.kickoff
              title: Kickoff call
              stamp: ent.kickoff
              when: { event: flightDeparted, flight: FL-TR }
        """
        let engine = try EngineDescriptor.fromYAML(yaml)
        XCTAssertEqual(engine.tier, .package, "An engine file can never become a default engine")
        XCTAssertThrowsError(try tower.installEngine(engine, by: passenger.id))
        try tower.installEngine(engine, by: captain.id)
        XCTAssertTrue(trust.engineIds.contains("ent.check-in"))
        XCTAssertEqual(tower.events.last?.type, .engineInstalled)

        var update = engine
        update.version = "1.1"
        try tower.installEngine(update, by: captain.id)
        XCTAssertEqual(tower.installedEngines.filter { $0.id == "ent.check-in" }.map(\.version), ["1.1"])
        XCTAssertEqual(tower.state.packageEngines.filter { $0.id == "ent.check-in" }.count, 1)

        var tampered = update
        tampered.script = "function evaluate(ctx) { return [{severity: 'info', message: 'changed'}]; }"
        XCTAssertThrowsError(try tower.installEngine(tampered, by: captain.id))

        var impostor = update
        impostor.id = DelayEngine.engineId
        XCTAssertThrowsError(try tower.installEngine(impostor, by: captain.id), "Defaults cannot be replaced")
    }

    // MARK: Files from build 7 ("plugin")

    func testTowersSavedBeforeBuild8StillLoad() throws {
        clock.advance(days: 40)
        tower.tick()   // the Delay engine raises proposals, so the log holds engine-authored events
        XCTAssertTrue(tower.state.proposals.contains { $0.authorType == .engine })
        var json = String(decoding: try tower.save(), as: UTF8.self)
        for (new, old) in [("\"engineIds\"", "\"pluginIds\""), ("\"engineId\"", "\"pluginId\""),
                           ("\"engineType\"", "\"pluginType\""), ("\"packageEngines\"", "\"packagePlugins\""),
                           (": \"engine\"", ": \"plugin\"")] {
            json = json.replacingOccurrences(of: new, with: old)
        }
        XCTAssertFalse(json.contains("engineIds"))
        let loaded = try FlightTower.load(Data(json.utf8))
        XCTAssertNil(loaded.state.log.verify(), "Older event logs still verify")
        XCTAssertEqual(loaded.journey.boardingPasses[1].engineIds, ["hcs.decision-nudge"])
        XCTAssertNotNil(loaded.runner.packageEngines["hcs.decision-nudge"])
        XCTAssertTrue(loaded.state.proposals.contains { $0.authorType == .engine })
    }

    func testSnapshotFilesFromBuild7StillLoad() throws {
        // Files from before build 41 also listed the leg's engines.
        var sent = try tower.snapshotManifest(for: attorneyCred.id)
        let leg = try XCTUnwrap(sent.snapshot?.boardingPasses.firstIndex { $0.id == trust.id })
        sent.snapshot?.boardingPasses[leg].engineIds = ["hcs.decision-nudge"]
        let yaml = try sent.yaml().replacingOccurrences(of: "engineIds:", with: "pluginIds:")
        let manifest = try Manifest.fromYAML(yaml)
        XCTAssertEqual(manifest.snapshot?.boardingPasses.first { $0.id == trust.id }?.engineIds, ["hcs.decision-nudge"])
    }

    // MARK: Verify an action (build 9)

    func testAPersonCanVerifyAKnownActionOnTheirOwn() throws {
        var passport = Passport()
        let actions = EngineRunner.knownActions(for: review, engines: tower.installedEngines)
        XCTAssertEqual(actions.map(\.stampId), ["pe.advisor-meeting"])
        let ref = EngineRunner.ref(for: review, in: tower.journey)
        let yesterday = clock.now.addingTimeInterval(-86_400)
        let stamp = try passport.verifyAction(stampId: actions[0].stampId, title: actions[0].title,
                                              engineId: actions[0].engineId, ref: ref, happenedAt: yesterday,
                                              note: "Zoom", now: clock.now)
        XCTAssertEqual(stamp.at, yesterday)
        XCTAssertEqual(stamp.source, .person)
        XCTAssertEqual(passport.forms.last?.status, .verified)
        XCTAssertThrowsError(try passport.verifyAction(stampId: actions[0].stampId, title: actions[0].title,
                                                       engineId: actions[0].engineId, ref: ref, happenedAt: clock.now,
                                                       now: clock.now), "Once per spot")
        // The engine no longer asks for what the person already verified.
        try completeReview()
        syncPassport(&passport)
        XCTAssertTrue(passport.pendingForms.isEmpty)
    }

    func testOtherActionsAreRecordedButCountForNothing() throws {
        var passport = Passport()
        try passport.verifyAction(stampId: nil, title: "Read the trust summary aloud", engineId: nil, ref: nil,
                                  happenedAt: clock.now, now: clock.now)
        XCTAssertEqual(passport.stamps.first?.ruleId, "other:read the trust summary aloud")
        XCTAssertTrue(EngineRunner.passportAwards(for: passport, engines: tower.installedEngines, now: clock.now).isEmpty)
        XCTAssertThrowsError(try passport.verifyAction(stampId: nil, title: "  ", engineId: nil, ref: nil,
                                                       happenedAt: clock.now, now: clock.now))
        XCTAssertThrowsError(try passport.verifyAction(stampId: nil, title: "Tomorrow's call", engineId: nil, ref: nil,
                                                       happenedAt: clock.now.addingTimeInterval(86_400), now: clock.now))
        XCTAssertNil(passport.verifyStamps())
    }
}
