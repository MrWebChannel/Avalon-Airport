import XCTest
@testable import Model
@testable import YAML
@testable import Engine
@testable import JetStream
@testable import Passport

// Hub files (build 9): one YAML file per identity, holding hubs → airports → airlines → flights.
final class HubFileTests: XCTestCase {

    func testHCSIsAnAirportInAGenericHub() {
        let hcs = SampleCatalog.hcs
        XCTAssertEqual(hcs.hubs.map(\.name), ["Business Transformation"])
        let airports = hcs.hubs.flatMap { hcs.airports(in: $0.id) }
        XCTAssertEqual(airports.map(\.name), ["HCS"])
        XCTAssertEqual(airports.first?.brigadier, "Dr. K")
        let airlines = airports.first.map { hcs.airlines(in: $0) } ?? []
        XCTAssertEqual(airlines.map(\.displayName), ["Sales Transformation", "Leadership Transformation", "Human Transformation"])
        XCTAssertEqual(airlines.map { hcs.flights(of: $0.id).map(\.title) },
                       [["Anti-Hustle"], ["Lighthouse Leadership"], ["Moonshot-Missions"]])
        XCTAssertTrue(hcs.packages.flatMap(\.flights).allSatisfy { $0.waypoints?.count == 3 }, "Course, live session, 1-1 coaching")
        XCTAssertTrue(airlines.allSatisfy { $0.contact != nil }, "Every airline carries its own business card")
    }

    func testAFirmTakesOverAnAirlineByChangingOneField() throws {
        var file = SampleCatalog.hcs
        file.packages[0].airlines[0].firm = "Northwind"
        XCTAssertEqual(file.packages[0].airlines[0].displayName, "Northwind-Sales Transformation")
        XCTAssertEqual(file.flights(of: SampleCatalog.salesTransformation.id).map(\.title), ["Anti-Hustle"], "Same airline, same flights")
        XCTAssertEqual(file.problems(), [])
        XCTAssertFalse(file.isVerified, "The firm is part of what is signed")
        let back = try HubFile.fromYAML(file.signed().yaml())
        XCTAssertEqual(back.packages[0].airlines[0].firm, "Northwind")
        XCTAssertEqual(back.packages[0].airports[0].brigadier, "Dr. K")
        XCTAssertTrue(back.isVerified)
        file.packages[0].airlines[0].firm = "  "
        XCTAssertEqual(file.packages[0].airlines[0].displayName, "Sales Transformation")

        var other = SampleCatalog.hcs
        other.packages[0].airports[0].brigadier = "Someone else"
        XCTAssertFalse(other.isVerified, "So is the Brigadier")
    }

    func testAFlightApprovedIntoTheOldHubMovesToTheNewOne() {
        var draft = FlightDraft(title: "Onboarding", author: "Pat", createdAt: Date(), updatedAt: Date())
        draft.waypoints = [DraftWaypoint(title: "Kickoff", actions: [.new(.media)])]
        let file = FlightPublisher.merge(draft, hubId: "HUB-BA", airportId: "AP-AH", into: SampleCatalog.hcs)
        XCTAssertTrue(file.packages[0].flights.contains { $0.title == "Onboarding" })
        XCTAssertTrue(file.airlines(in: file.packages[0].airports[0]).contains { $0.name == "Pat (pilot)" })
        XCTAssertEqual(file.problems(), [])
    }

    func testShippedFilesAreUsable() {
        for file in SampleCatalog.hubFiles {
            XCTAssertEqual(file.problems(), [], file.identity.name)
            for engine in file.allEngines {
                XCTAssertTrue(EngineRunner(defaults: []).verifySignature(engine), engine.id)
            }
        }
        XCTAssertEqual(Set(SampleCatalog.hubFiles.map(\.id)).count, SampleCatalog.hubFiles.count, "One file per identity")
    }

    func testOnlySignedNamedIdentitiesAreVerified() {
        XCTAssertTrue(SampleCatalog.hcs.isVerified, "HCS ships signed: gold wings")
        XCTAssertFalse(SampleCatalog.financialAdvisor.isVerified, "Unsigned demo files show no wings")

        var tampered = SampleCatalog.hcs
        tampered.hubs[0].name = "Business Transformation (edited)"
        XCTAssertFalse(tampered.isVerified, "Any change breaks the signature")

        var shared = SampleCatalog.meetupOrganizer
        shared.identity = HubIdentity(id: HubIdentity.sharedId, name: "Community")
        XCTAssertFalse(shared.signed().isVerified, "A shared hub has no owner to verify")
    }

    func testHubFileRoundTripsAsYAML() throws {
        for file in SampleCatalog.hubFiles {
            let yaml = try file.yaml()
            let back = try HubFile.fromYAML(yaml)
            XCTAssertEqual(back.identity, file.identity)
            XCTAssertEqual(back.hubs, file.hubs)
            XCTAssertEqual(back.packages.map(\.id), file.packages.map(\.id))
            XCTAssertEqual(back.fingerprint, file.fingerprint)
            XCTAssertEqual(back.isVerified, file.isVerified)
        }
    }

    func testProblemsAreReported() {
        var file = SampleCatalog.meetupOrganizer
        file.packages[0].airports[0].airlineIds.append("AL-NOPE")
        file.packages[0].flights[0].url = "http://insecure.example.com"
        file.packages[0].hubId = "HUB-MISSING"
        let problems = file.problems()
        XCTAssertTrue(problems.contains { $0.contains("AL-NOPE") })
        XCTAssertTrue(problems.contains { $0.contains("https") })
        XCTAssertTrue(problems.contains { $0.contains("HUB-MISSING") })
    }

    func testSampleHubFileInTheRepoReads() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appending(path: "samples/hubs/community-sample.yaml"), encoding: .utf8)
        let file = try HubFile.fromYAML(text)
        XCTAssertEqual(file.problems(), [])
        XCTAssertTrue(file.identity.isShared)
        XCTAssertFalse(file.isVerified)
        XCTAssertEqual(file.hubs.first?.name, "Community Gatherings")
    }

    func testJourneyStartsFromEveryDemoTemplate() {
        for file in SampleCatalog.hubFiles {
            for pkg in file.packages {
                for template in pkg.journeyTemplates {
                    let tower = FlightTower.create(from: template, in: pkg,
                                                   captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain),
                                                   start: Date())
                    XCTAssertEqual(tower.journey.boardingPasses.count, template.steps.count, template.title)
                }
            }
        }
    }
}

// Build 24: every waypoint delivers something.
final class WaypointDeliverableTests: XCTestCase {
    func testEverySampleWaypointDelivers() {
        for file in SampleCatalog.hubFiles {
            for pkg in file.packages {
                for template in pkg.journeyTemplates {
                    for step in template.steps {
                        XCTAssertFalse(step.expectedDeliverables(in: pkg).isEmpty, "\(template.title): \(step.flightId ?? step.title ?? "?")")
                    }
                    let tower = FlightTower.create(from: template, in: pkg,
                                                   captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain),
                                                   start: Date())
                    for bp in tower.journey.boardingPasses {
                        XCTAssertFalse(bp.expectedDeliverables?.isEmpty ?? true, "\(template.title): \(bp.title)")
                    }
                }
            }
        }
    }

    func testAWaypointWithoutDeliverableIsAProblem() {
        var file = SampleCatalog.meetupOrganizer
        file.packages[0].flights[0].defaultDeliverables = []
        XCTAssertTrue(file.problems().contains { $0.contains("no deliverable") })
    }

    func testBuiltFlightListsADeliverablePerTile() {
        let draft = FlightDraft(title: "Onboarding", author: "Pat", waypoints: [
            DraftWaypoint(title: "Kickoff", actions: [.new(.media), .new(.authorize)]),
            DraftWaypoint(title: "Check", actions: [.new(.quiz)])
        ], createdAt: Date(), updatedAt: Date())
        XCTAssertTrue(draft.emptyWaypoints.isEmpty)
        XCTAssertEqual(FlightPublisher.deliverables(for: draft),
                       ["Kickoff: Media watched", "Kickoff: Authorization given", "Check: Quiz passed"])
        XCTAssertEqual(FlightPublisher.formRules(for: draft, flightId: "FL-X").count, 3, "authorization is a Form too")
        let empty = FlightDraft(title: "x", author: "Pat", waypoints: [DraftWaypoint(title: "Nothing")],
                                createdAt: Date(), updatedAt: Date())
        XCTAssertEqual(empty.emptyWaypoints.count, 1)
    }
}

// Build 25: a Journey is made of legs (one Flight each); a Flight is made of waypoints, each delivering something.
final class LegWaypointTests: XCTestCase {
    func testLegsCarryTheirFlightsWaypoints() throws {
        let pkg = SampleCatalog.businessTransformation
        let template = try XCTUnwrap(pkg.journeyTemplates.first { $0.id == "JT-AHL" })
        let tower = FlightTower.create(from: template, in: pkg,
                                       captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain), start: Date())
        let leg = tower.journey.boardingPasses[0]
        XCTAssertEqual(leg.waypoints.map(\.title), ["Hyper-Learning course", "Live workshop", "1-1 coaching"])
        XCTAssertTrue(leg.waypoints.allSatisfy { !($0.deliverables ?? []).isEmpty })
        XCTAssertTrue(leg.waypoints.allSatisfy { $0.dueAt == nil }, "no due dates, so no false overdue warnings")
        XCTAssertTrue(tower.journey.boardingPasses[1].waypoints.isEmpty, "a customs leg has no inner waypoints")
    }

    func testAFlightWaypointWithoutDeliverableIsAProblem() {
        var file = SampleCatalog.hcs
        let p = file.packages.firstIndex { $0.flights.contains { $0.id == "FL-AH" } }!
        let f = file.packages[p].flights.firstIndex { $0.id == "FL-AH" }!
        file.packages[p].flights[f].waypoints?.append(FlightWaypoint(title: "Empty", deliverables: []))
        XCTAssertTrue(file.problems().contains { $0.contains("waypoint Empty has no deliverable") })
    }

    func testBuiltFlightKeepsItsWaypoints() {
        let draft = FlightDraft(title: "Onboarding", author: "Pat", waypoints: [
            DraftWaypoint(title: "Kickoff", actions: [.new(.media), .new(.authorize)]),
            DraftWaypoint(title: "", actions: [.new(.quiz)])
        ], createdAt: Date(), updatedAt: Date())
        let wps = FlightPublisher.waypoints(for: draft)
        XCTAssertEqual(wps.map(\.title), ["Kickoff", "Waypoint 2"])
        XCTAssertEqual(wps[0].deliverables, ["Media watched", "Authorization given"])
    }
}

// Build 27: provider addresses for the Stops map.
final class ProviderAddressTests: XCTestCase {
    func testSampleProvidersHaveAddressesAndOldJourneysPickThemUp() throws {
        let pkg = SampleCatalog.protectedEstate
        XCTAssertTrue(pkg.airlines.allSatisfy { $0.address?.latitude != nil })
        let template = try XCTUnwrap(pkg.journeyTemplates.first)
        let tower = FlightTower.create(from: template, in: pkg,
                                       captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain), start: Date())
        XCTAssertNotNil(tower.journey.airlines.first?.address, "new journeys copy the address")
        // An older journey without addresses gets them from the hub.
        var bare = pkg
        for i in bare.airlines.indices { bare.airlines[i].address = nil }
        let old = FlightTower.create(from: template, in: bare,
                                     captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain), start: Date())
        XCTAssertNil(old.journey.airlines.first?.address)
        old.backfillExpectedDeliverables(from: [pkg])
        XCTAssertNotNil(old.journey.airlines.first?.address)
    }
}

// Build 28: regressions seen on the iPad.
final class Build28RegressionTests: XCTestCase {
    func testWaitingActionIdsAreUniqueAcrossJourneys() {
        let journeys = DemoJourneys.make(captainName: "Kole").map(\.journey)
        let ids = journeys.flatMap { $0.waitingActions() }.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "duplicate ids put the same row and dot on the Orbit twice")
    }

    func testAddressComesFromAnyPackageThatHasIt() throws {
        let pkg = SampleCatalog.protectedEstate
        var stale = pkg
        for i in stale.airlines.indices { stale.airlines[i].address = nil }
        let template = try XCTUnwrap(pkg.journeyTemplates.first)
        let tower = FlightTower.create(from: template, in: stale,
                                       captain: TowerMember(id: "M-CAP", displayName: "Demo", role: .captain), start: Date())
        tower.backfillExpectedDeliverables(from: [stale, pkg])
        XCTAssertNotNil(tower.journey.airlines.first?.address, "a stored older copy listed first must not block it")
    }
}

// Build 30: the Captain's reply to a built flight.
final class FlightReplyTests: XCTestCase {
    func testReplyRoundTripsAndIsNotADraft() throws {
        let reply = FlightReply(draftId: "D-1", flightTitle: "Onboarding", decision: .rejected,
                                reason: .unclearPurpose, note: "Say what the kickoff delivers",
                                answeredBy: "Kole", answeredAt: Date(timeIntervalSince1970: 1_800_000_000))
        let text = try reply.yaml()
        XCTAssertEqual(try FlightReply.fromYAML(text), reply)
        XCTAssertThrowsError(try FlightDraft.fromYAML(text), "a reply file must not open as a flight to review")
        let draft = FlightDraft(title: "Onboarding", author: "Pat", createdAt: Date(), updatedAt: Date())
        XCTAssertThrowsError(try FlightReply.fromYAML(try draft.yaml()), "a flight file must not open as a reply")
    }
}
