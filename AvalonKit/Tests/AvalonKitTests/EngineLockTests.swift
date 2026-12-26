import XCTest
@testable import Model
@testable import YAML
@testable import Engine

// Build 34, the engine lock: only engine code that ships with Avalon runs, whichever way it arrives.
extension AvalonCoreTests {

    /// Correctly "signed" (the hash matches its own script), which is all an agent would need to do.
    func codeEngine(_ script: String = "function evaluate(ctx) { return []; }") -> EngineDescriptor {
        EngineDescriptor(id: "agent.helper", name: "Helpful engine", type: .contentBehavior, tier: .package,
                         signature: Hashing.sha256(script), script: script, flights: ["FL-TR"])
    }

    func testAnEngineWithCodeIsRefusedEvenWhenItsSignatureMatches() throws {
        let engine = codeEngine()
        XCTAssertTrue(tower.runner.verifySignature(engine))
        let events = tower.events.count
        XCTAssertThrowsError(try tower.installEngine(engine, by: captain.id)) { error in
            XCTAssertTrue(error.localizedDescription.contains("contains code"), error.localizedDescription)
        }
        XCTAssertNil(tower.runner.packageEngines["agent.helper"])
        XCTAssertFalse(tower.state.packageEngines.contains { $0.id == "agent.helper" })
        XCTAssertFalse(trust.engineIds.contains("agent.helper"))
        XCTAssertEqual(tower.events.count, events, "Nothing was installed, so nothing is logged as installed")
    }

    func testCodeInAHubPackageOrASavedJourneyIsRefusedToo() throws {
        var package = SampleCatalog.protectedEstate
        package.engines.append(codeEngine())
        let c = clock!
        let started = FlightTower.create(from: package.journeyTemplates[0], in: package, captain: captain,
                                         start: c.now, clock: { c.now })
        XCTAssertNil(started.runner.packageEngines["agent.helper"])
        XCTAssertNotNil(started.runner.rejection("agent.helper"))

        let reloaded = try FlightTower.load(started.save())
        XCTAssertNil(reloaded.runner.packageEngines["agent.helper"])
        XCTAssertNotNil(reloaded.runner.packageEngines["hcs.decision-nudge"], "Shipped code still loads")
    }

    func testRulesOnlyAndShippedEnginesAreAllowed() {
        for file in SampleCatalog.hubFiles {
            for engine in file.allEngines { XCTAssertNil(EngineTrust.shipped.refusal(for: engine), engine.id) }
        }
        var rulesOnly = codeEngine()
        rulesOnly.script = nil
        XCTAssertFalse(rulesOnly.hasCode)
        XCTAssertTrue(EngineTrust.shipped.allows(rulesOnly))
    }

    func testBuiltFlightsStillWork() {
        var draft = FlightDraft(title: "Lock test", author: "Pilot", createdAt: clock.now, updatedAt: clock.now)
        draft.waypoints = [DraftWaypoint(title: "Start", actions: [DraftAction(kind: .verify, prompt: "Read it")])]
        let hcs = SampleCatalog.hubFiles[0]
        let hubId = hcs.packages[0].hubId
        let file = FlightPublisher.merge(draft, hubId: hubId, airportId: hcs.airports(in: hubId)[0].id, into: hcs)
        guard let engine = file.allEngines.first(where: { $0.id == FlightPublisher.ids(for: draft).engine }) else {
            return XCTFail("The approved flight has no engine")
        }
        XCTAssertFalse(engine.hasCode)
        XCTAssertTrue(tower.runner.register(engine))
    }

    #if canImport(JavaScriptCore)
    func testAScriptThatNeverEndsIsStoppedAndNotRunAgain() {
        let endless = codeEngine("function evaluate(ctx) { while (true) {} }")
        let runner = EngineRunner(defaults: [], runtime: JavaScriptCoreRuntime(timeLimit: 0.3),
                                  trust: EngineTrust(scripts: [endless.script!]))
        XCTAssertTrue(runner.register(endless))
        var bp = review
        bp.engineIds = [endless.id]
        let context = EngineContext(trigger: .onSchedule, now: clock.now, journey: tower.journey, boardingPass: bp)
        let started = Date()
        let first = runner.run(context)
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertEqual(first.findings.count, 1)
        XCTAssertTrue(first.findings[0].message.contains("was stopped"))
        XCTAssertTrue(runner.stoppedEngines.contains(endless.id))
        XCTAssertTrue(runner.run(context).findings.isEmpty, "A stopped engine isn't run again")
    }
    #endif
}
