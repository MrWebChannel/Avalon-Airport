import Foundation

/// Hub files that ship with the app. HCS is the default identity (four hubs, sixteen airports). The other
/// identities are fictional demo samples: every firm, person, phone number and address is made up.
public enum SampleCatalog {

    public static var hubFiles: [HubFile] { [hcs, financialAdvisor, medicalBoutique, meetupOrganizer] }

    /// Every hub and package in the shipped files (convenience for older call sites).
    public static var hubs: [Hub] { hubFiles.flatMap(\.hubs) }
    public static var packages: [HubPackage] { hubFiles.flatMap(\.packages) }

    /// The same card on every HCS airline for now; each airline can carry its own later.
    static func hcsCard(_ title: String) -> BusinessContact {
        BusinessContact(jobTitle: title, organization: "Human Complex Systems Studio", phone: "+1 555 0100",
                        email: "studio@example.com", website: "https://example.com/hcs")
    }

    // MARK: - HCS (default identity, verified)

    public static let hcsIdentity = HubIdentity(id: "hcs", name: "HCS", summary: "Human Complex Systems Studio",
                                                contact: hcsCard("Studio"))

    /// Signed, so it shows the gold wings.
    public static var hcs: HubFile {
        HubFile(identity: hcsIdentity, version: "1.1",
                hubs: [
                    Hub(id: "HUB-BA", name: "Business Accelerators", summary: "External-Facing Mechanics"),
                    Hub(id: "HUB-HT", name: "Human Transformers", summary: "Individual Evolution"),
                    Hub(id: "HUB-ON", name: "Organizational Navigators", summary: "Internal Complexity"),
                    Hub(id: "HUB-CF", name: "Culture Futures", summary: "Macro Vision")
                ],
                packages: [businessAccelerators, humanTransformers, organizationalNavigators, cultureFutures]).signed()
    }

    // Airlines in the Business Accelerators airports (each with its own card).
    public static let podCoaching = Airline(id: "AL-POD-COACH", name: "Profit off Dysfunction Coaching", type: "coaching",
                                            contact: hcsCard("Profit off Dysfunction Coaching"))
    public static let ahCoaching = Airline(id: "AL-AH-COACH", name: "Anti-Hustle Coaching", type: "coaching",
                                           contact: hcsCard("Anti-Hustle Coaching"))
    public static let ahCourse = Airline(id: "AL-AH-COURSE", name: "Anti-Hustle Course", type: "course",
                                         contact: hcsCard("Anti-Hustle Course"))

    public static var businessAccelerators: HubPackage {
        let flights = [
            Flight(id: "FL-POD", airlineId: podCoaching.id, title: "Profit of Dysfunction Diagnostic",
                   description: "Diagnostic built on HCS research", defaultDeliverables: ["Diagnostic report"],
                   typicalDurationDays: 10),
            Flight(id: "FL-AH", airlineId: ahCoaching.id, title: "Anti-Hustle Persuasion Workshop",
                   description: "Coaching workshop from the Anti-Hustle material",
                   defaultDeliverables: ["Goals form", "Session notes", "Workshop plan"],
                   typicalDurationDays: 14, engineIds: [acceleratorPassport.id],
                   waypoints: [FlightWaypoint(title: "Intake", deliverables: ["Goals form"]),
                               FlightWaypoint(title: "Coaching session", deliverables: ["Session notes"]),
                               FlightWaypoint(title: "Wrap-up", deliverables: ["Workshop plan"])]),
            Flight(id: "FL-AH-UDEMY", airlineId: ahCourse.id, title: "Anti-Hustle on Udemy",
                   description: "The Anti-Hustle course, Udemy version",
                   defaultDeliverables: ["Section 1 watched", "Practice quiz passed", "Course completed"],
                   typicalDurationDays: 21,
                   waypoints: [FlightWaypoint(title: "Section 1: Foundations", deliverables: ["Section 1 watched"]),
                               FlightWaypoint(title: "Section 2: Practice", deliverables: ["Practice quiz passed"]),
                               FlightWaypoint(title: "Certificate", deliverables: ["Course completed"])]),
            Flight(id: "FL-AH-LIL", airlineId: ahCourse.id, title: "Anti-Hustle on LinkedIn Learning",
                   description: "The Anti-Hustle course, LinkedIn Learning version", defaultDeliverables: ["Course completed"],
                   typicalDurationDays: 21)
        ]
        let sprint = JourneyTemplate(
            id: "JT-BAS", title: "Business Acceleration Sprint", destinationTitle: "Accelerator plan adopted",
            successCriteria: ["Diagnostic complete", "Focus chosen", "Workshop delivered"],
            steps: [JourneyStep(flight: "FL-POD"), JourneyStep(customs: "Choose focus area", deliverables: ["Focus area chosen"]), JourneyStep(flight: "FL-AH")])
        let learn = JourneyTemplate(
            id: "JT-AHL", title: "Learn Anti-Hustle", destinationTitle: "Selling without stress",
            successCriteria: ["Course completed", "Practice goal chosen", "Coaching workshop delivered"],
            steps: [JourneyStep(flight: "FL-AH-UDEMY"), JourneyStep(customs: "Choose a practice goal", deliverables: ["Practice goal chosen"]), JourneyStep(flight: "FL-AH")])
        return HubPackage(
            id: "PKG-BA", hubId: "HUB-BA", publisher: "HCS Studio", title: "HCS Business Accelerators",
            summary: "External-facing mechanics: persuasion, sales, presentation and funnels",
            contentRefs: ["Profit off Dysfunction", "Anti-Hustle", "Beyond the Black Turtleneck", "Gods of Gig"],
            journeyTemplates: [sprint, learn], flights: flights, engines: [acceleratorPassport],
            airports: [
                Airport(id: "AP-POD", name: "Profit off Dysfunction", summary: "Ethical Persuasion in a chaotic world",
                        airlineIds: [podCoaching.id]),
                Airport(id: "AP-AH", name: "Anti-Hustle", summary: "Persuasion and Sales success without stress",
                        airlineIds: [ahCoaching.id, ahCourse.id]),
                Airport(id: "AP-BBT", name: "Beyond the Black Turtleneck", summary: "Personal Presentation Impact"),
                Airport(id: "AP-GOG", name: "Gods of Gig", summary: "Deconstructing the SMB Funnels")
            ],
            airlines: [podCoaching, ahCoaching, ahCourse])
    }

    public static var humanTransformers: HubPackage {
        HubPackage(id: "PKG-HT", hubId: "HUB-HT", publisher: "HCS Studio", title: "HCS Human Transformers",
                   summary: "Individual evolution",
                   airports: [
                    Airport(id: "AP-MMM", name: "Moonshots, Marshmallows, Mindset and Me", summary: "Finding your passion"),
                    Airport(id: "AP-LHL", name: "Lighthouse Leadership", summary: "Chrono-Compassion for Chaotic world"),
                    Airport(id: "AP-BTS3", name: "BTS3 (Backward Triple Spiral)", summary: "Hyper Learning by teaching"),
                    Airport(id: "AP-DRG", name: "Dr. Godstein of Marina Del Rey", summary: "Impression Mgmt + Social Media Sci-Fi parable")
                   ])
    }

    public static var organizationalNavigators: HubPackage {
        HubPackage(id: "PKG-ON", hubId: "HUB-ON", publisher: "HCS Studio", title: "HCS Organizational Navigators",
                   summary: "Internal complexity",
                   airports: [
                    Airport(id: "AP-DELULU", name: "DeLuLu ELI5", summary: "Surviving Big Corp life for Gen-Z"),
                    Airport(id: "AP-BRIC", name: "Bricolage Builder", summary: "Creating value with existing tools"),
                    Airport(id: "AP-BDB", name: "Big Data Boss - No Cap", summary: "New Insight skills with Ai"),
                    Airport(id: "AP-DISR", name: "Disruptor Pitch - Business Interfaces", summary: "Finding Gaps and Frictions")
                   ])
    }

    public static var cultureFutures: HubPackage {
        HubPackage(id: "PKG-CF", hubId: "HUB-CF", publisher: "HCS Studio", title: "HCS Culture Futures",
                   summary: "Macro vision",
                   airports: [
                    Airport(id: "AP-DYST", name: "Dystoporocco", summary: "Age of Intricate Fallacies of Art and Ai"),
                    Airport(id: "AP-UNSH", name: "Unshackled Youth", summary: "Ai + Embodied Cognition + Pods"),
                    Airport(id: "AP-SSJ", name: "Silicon Smoke-Jumper", summary: "Rekindle Innovation Inside any Orgs"),
                    Airport(id: "AP-ZEN", name: "Zen Materialist", summary: "Philosophy of Transhuman Materialism")
                   ])
    }

    // Passport engine for the sprint. The same engine as an engine file: samples/engines/hcs-accelerator-passport.yaml
    // (a test checks the two stay identical).
    /// Build 34: every engine script that ships in the app. EngineTrust lets only these run.
    public static var shippedEngineScripts: [String] { [acceleratorPassportScript, decisionNudgeScript] }

    public static let acceleratorPassportScript = """
    function evaluate(ctx) {
      var bp = ctx.boardingPass;
      if (!bp || bp.status !== "in-flight") { return []; }
      var days = parseInt(ctx.settings.practiceDays || "7", 10);
      if (bp.daysToEta !== undefined && bp.daysToEta !== null && bp.daysToEta <= days) {
        return [{ passport: { form: "hcs.ah-practice" } }];
      }
      return [];
    }
    """

    public static var acceleratorPassport: EngineDescriptor {
        let rules = PassportRules(
            forms: [
                FormRule(id: "hcs.pod-debrief", title: "Diagnostic debrief call",
                         prompt: "Did you attend the Profit of Dysfunction debrief call on Zoom?",
                         stamp: "hcs.pod-debrief", stampTitle: "Attended the diagnostic debrief",
                         when: PassportWhen(event: .flightLanded, flight: "FL-POD")),
                FormRule(id: "hcs.ah-session", title: "Anti-Hustle workshop session",
                         prompt: "Did you attend the live Anti-Hustle workshop session on Zoom?",
                         stamp: "hcs.ah-session", stampTitle: "Attended the workshop session",
                         when: PassportWhen(event: .flightDeparted, flight: "FL-AH"),
                         // Sample pre-roll (Apple's public test stream stands in for the real lesson video).
                         media: FormMedia(type: .preroll,
                                          url: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8",
                                          require: .played, title: "Session pre-roll (sample video)"),
                         questions: [FormQuestion(id: "q1", ask: "What's the first move when a buyer says \"too expensive\"?",
                                                  choices: ["Offer a discount", "Ask what they're comparing it to", "Walk away"])]),
                FormRule(id: "hcs.ah-practice", title: "Practice conversation",
                         prompt: "Did you hold one practice conversation using the Anti-Hustle method?",
                         stamp: "hcs.ah-practice", stampTitle: "Held a practice conversation")
            ],
            stamps: [StampRule(id: "hcs.focus-chosen", title: "Focus area chosen",
                               when: PassportWhen(event: .flightLanded, step: "Choose focus area"))],
            badges: [
                BadgeRule(id: "hcs.accelerator-starter", title: "Accelerator Starter",
                          summary: "Debrief attended and a focus area chosen", requires: ["hcs.pod-debrief", "hcs.focus-chosen"]),
                BadgeRule(id: "hcs.anti-hustle-practitioner", title: "Anti-Hustle Practitioner",
                          summary: "Workshop attended and the method practised", requires: ["hcs.ah-session", "hcs.ah-practice"])
            ],
            credentials: [CredentialRule(id: "hcs.business-accelerator", title: "Business Accelerator",
                                         levels: [CredentialLevel(level: 1, title: "Bronze", badges: 1),
                                                  CredentialLevel(level: 2, title: "Silver", badges: 2)])])
        return EngineDescriptor(id: "hcs.accelerator-passport", name: "HCS Accelerator Passport", type: .contentBehavior,
                                tier: .package, signature: Hashing.sha256(acceleratorPassportScript),
                                settings: ["practiceDays": "7"], script: acceleratorPassportScript,
                                passport: rules, flights: ["FL-AH"])
    }

    // MARK: - Fictional Financial Advisor (demo identity, unsigned)

    public static var financialAdvisor: HubFile {
        HubFile(identity: HubIdentity(id: "harborview-wealth", name: "Harborview Wealth Partners (fictional)",
                                      summary: "Demo financial advisor",
                                      contact: BusinessContact(organization: "Harborview Wealth Partners", phone: "+1 555 0110",
                                                               email: "hello@harborview.example.com",
                                                               website: "https://harborview.example.com")),
                version: "1.0",
                hubs: [Hub(id: "HUB-FF", name: "Financial Freedom", summary: "Estate, tax and wealth journeys")],
                packages: [protectedEstate])
    }

    // MARK: - Fictional Medical Boutique (demo identity, unsigned)

    public static let seabrightPrimary = Airline(id: "AL-SB-PC", name: "Seabright Primary Care", type: "concierge primary care",
                                                 contact: BusinessContact(name: "Dr. Lena Ortiz", jobTitle: "Concierge physician",
                                                                          organization: "Seabright Concierge Medicine",
                                                                          phone: "+1 555 0120", email: "care@seabright.example.com",
                                                                          website: "https://seabright.example.com"),
        address: BusinessAddress(street: "2001 Santa Monica Blvd, Santa Monica, CA", latitude: 34.0293, longitude: -118.4836))
    public static let coastlineImaging = Airline(id: "AL-CL-IMG", name: "Coastline Imaging and Labs", type: "imaging and labs",
                                                 contact: BusinessContact(organization: "Coastline Imaging and Labs", phone: "+1 555 0121",
                                                                          email: "scheduling@coastline.example.com",
                                                                          website: "https://coastline.example.com"),
        address: BusinessAddress(street: "1301 20th St, Santa Monica, CA", latitude: 34.0284, longitude: -118.48))
    public static let pacificHeart = Airline(id: "AL-PH-CARD", name: "Pacific Heart Specialists", type: "cardiology",
                                             contact: BusinessContact(name: "Dr. Sam Patel", jobTitle: "Cardiologist",
                                                                      organization: "Pacific Heart Specialists", phone: "+1 555 0122",
                                                                      email: "referrals@pacificheart.example.com",
                                                                      website: "https://pacificheart.example.com"),
        address: BusinessAddress(street: "1245 16th St, Santa Monica, CA", latitude: 34.0262, longitude: -118.4886))

    public static var carePassport: EngineDescriptor {
        EngineDescriptor(id: "sb.care-passport", name: "Care Passport", type: .contentBehavior, tier: .package,
                         signature: Hashing.sha256(""),
                         passport: PassportRules(
                            forms: [
                                FormRule(id: "sb.annual-visit", title: "Annual visit",
                                         prompt: "Did you attend your annual visit with your concierge physician?",
                                         stamp: "sb.annual-visit", stampTitle: "Attended the annual visit",
                                         when: PassportWhen(event: .flightLanded, flight: "FL-SB-VISIT")),
                                FormRule(id: "sb.heart-consult", title: "Cardiology consult",
                                         prompt: "Did you attend your cardiology consult?",
                                         stamp: "sb.heart-consult", stampTitle: "Attended the cardiology consult",
                                         when: PassportWhen(event: .flightLanded, flight: "FL-PH-CONSULT"))
                            ],
                            badges: [BadgeRule(id: "sb.heart-check", title: "Heart Check Complete",
                                               summary: "Annual visit and cardiology consult done",
                                               requires: ["sb.annual-visit", "sb.heart-consult"])]))
    }

    public static var concierge: HubPackage {
        let flights = [
            Flight(id: "FL-SB-VISIT", airlineId: seabrightPrimary.id, title: "Annual Concierge Visit",
                   description: "Extended annual visit and plan", defaultDeliverables: ["Visit summary"], typicalDurationDays: 7),
            Flight(id: "FL-CL-ECHO", airlineId: coastlineImaging.id, title: "Echocardiogram and Labs",
                   description: "Imaging and blood work ordered at the visit", defaultDeliverables: ["Results report"],
                   typicalDurationDays: 7),
            Flight(id: "FL-PH-CONSULT", airlineId: pacificHeart.id, title: "Cardiology Consult",
                   description: "Specialist review of the results", defaultDeliverables: ["Consult letter"], typicalDurationDays: 14)
        ]
        let template = JourneyTemplate(
            id: "JT-HHC", title: "Heart Health Check", destinationTitle: "Heart health plan in place",
            successCriteria: ["Visit done", "Results reviewed with the doctor", "Specialist consulted"],
            steps: [JourneyStep(flight: "FL-SB-VISIT"), JourneyStep(flight: "FL-CL-ECHO"),
                    JourneyStep(customs: "Review results with your doctor", durationDays: 3, deliverables: ["Care plan agreed"]), JourneyStep(flight: "FL-PH-CONSULT")])
        return HubPackage(
            id: "PKG-CH", hubId: "HUB-CH", publisher: "Seabright Concierge Medicine (fictional)", title: "Concierge Care",
            summary: "Primary care, imaging and specialists coordinated around one patient",
            journeyTemplates: [template], flights: flights, engines: [carePassport],
            airports: [
                Airport(id: "AP-PC", name: "Primary Care", summary: "Your concierge physician", airlineIds: [seabrightPrimary.id]),
                Airport(id: "AP-IMG", name: "Imaging and Labs", summary: "Tests ordered by your physician",
                        airlineIds: [coastlineImaging.id]),
                Airport(id: "AP-SPEC", name: "Specialists", summary: "Referrals", airlineIds: [pacificHeart.id])
            ],
            airlines: [seabrightPrimary, coastlineImaging, pacificHeart])
    }

    public static var medicalBoutique: HubFile {
        HubFile(identity: HubIdentity(id: "seabright-medicine", name: "Seabright Concierge Medicine (fictional)",
                                      summary: "Demo medical boutique", contact: seabrightPrimary.contact),
                version: "1.0",
                hubs: [Hub(id: "HUB-CH", name: "Concierge Health", summary: "Care coordinated around the patient")],
                packages: [concierge])
    }

    // MARK: - Meetup organizer with three exploring meetups (demo identity, unsigned)

    static func explorerCard(_ group: String) -> BusinessContact {
        BusinessContact(name: "Riley Organizer", jobTitle: "Organizer", organization: group, phone: "+1 555 0130",
                        email: "riley@socalexplorers.example.com", website: "https://socalexplorers.example.com")
    }
    public static let trailExplorers = Airline(id: "AL-TRAIL", name: "Trail Explorers", type: "hiking meetup",
                                               contact: explorerCard("Trail Explorers"),
        address: BusinessAddress(street: "Griffith Observatory, 2800 E Observatory Rd, Los Angeles, CA", latitude: 34.1184, longitude: -118.3004))
    public static let cityExplorers = Airline(id: "AL-CITY", name: "City Explorers", type: "urban exploring meetup",
                                              contact: explorerCard("City Explorers"),
        address: BusinessAddress(street: "Union Station, 800 N Alameda St, Los Angeles, CA", latitude: 34.0562, longitude: -118.2365))
    public static let coastExplorers = Airline(id: "AL-COAST", name: "Coast Explorers", type: "kayak meetup",
                                               contact: explorerCard("Coast Explorers"),
        address: BusinessAddress(street: "4701 Admiralty Way, Marina del Rey, CA", latitude: 33.98, longitude: -118.4486))

    public static var explorerPassport: EngineDescriptor {
        func attend(_ id: String, _ title: String, _ flight: String) -> FormRule {
            FormRule(id: id, title: title, prompt: "Did you attend \(title)?", stamp: id, stampTitle: "Attended \(title)",
                     when: PassportWhen(event: .flightLanded, flight: flight))
        }
        return EngineDescriptor(id: "sx.explorer-passport", name: "Explorer Passport", type: .contentBehavior, tier: .package,
                                signature: Hashing.sha256(""),
                                passport: PassportRules(
                                    forms: [attend("sx.hike", "the New Year's Day Sunrise Hike", "FL-HIKE"),
                                            attend("sx.city", "the Downtown Architecture Walk", "FL-CITY"),
                                            attend("sx.kayak", "the Harbor Kayak Morning", "FL-KAYAK")],
                                    badges: [BadgeRule(id: "sx.trailblazer", title: "Trailblazer", requires: ["sx.hike"]),
                                             BadgeRule(id: "sx.city-walker", title: "City Walker", requires: ["sx.city"]),
                                             BadgeRule(id: "sx.paddler", title: "Paddler", requires: ["sx.kayak"])],
                                    credentials: [CredentialRule(id: "sx.socal-explorer", title: "SoCal Explorer",
                                                                 levels: [CredentialLevel(level: 1, title: "Bronze", badges: 1),
                                                                          CredentialLevel(level: 2, title: "Silver", badges: 2),
                                                                          CredentialLevel(level: 3, title: "Gold", badges: 3)])]))
    }

    public static var exploring: HubPackage {
        let flights = [
            Flight(id: "FL-HIKE", airlineId: trailExplorers.id, title: "New Year's Day Sunrise Hike",
                   description: "Easy 4-mile sunrise hike", defaultDeliverables: ["Summit check-in"], typicalDurationDays: 3),
            Flight(id: "FL-CITY", airlineId: cityExplorers.id, title: "Downtown Architecture Walk",
                   description: "Two-hour walking tour", defaultDeliverables: ["Tour check-in"], typicalDurationDays: 7),
            Flight(id: "FL-KAYAK", airlineId: coastExplorers.id, title: "Harbor Kayak Morning",
                   description: "Beginner-friendly paddle", defaultDeliverables: ["Signed safety waiver", "Paddle check-in"], typicalDurationDays: 7)
        ]
        let template = JourneyTemplate(
            id: "JT-EXP", title: "Explore SoCal", destinationTitle: "Three new outings, new friends",
            successCriteria: ["Hike", "City walk", "Kayak"],
            steps: [JourneyStep(flight: "FL-HIKE"), JourneyStep(flight: "FL-CITY"), JourneyStep(flight: "FL-KAYAK")])
        return HubPackage(
            id: "PKG-EXP", hubId: "HUB-EXP", publisher: "SoCal Explorers (fictional)", title: "SoCal Explorers",
            summary: "Three exploring meetups run by one organizer",
            journeyTemplates: [template], flights: flights, engines: [explorerPassport],
            airports: [
                Airport(id: "AP-HIKE", name: "Hiking", airlineIds: [trailExplorers.id]),
                Airport(id: "AP-URBAN", name: "Urban Exploring", airlineIds: [cityExplorers.id]),
                Airport(id: "AP-WATER", name: "Coast and Kayak", airlineIds: [coastExplorers.id])
            ],
            airlines: [trailExplorers, cityExplorers, coastExplorers])
    }

    public static var meetupOrganizer: HubFile {
        HubFile(identity: HubIdentity(id: "socal-explorers", name: "SoCal Explorers (fictional organizer)",
                                      summary: "Demo Meetup organizer with three groups", contact: explorerCard("SoCal Explorers")),
                version: "1.0",
                hubs: [Hub(id: "HUB-EXP", name: "Exploring", summary: "Get outside and meet people")],
                packages: [exploring])
    }

    // MARK: Protected Estate (sample PSF package)

    public static let wealthFirm = Airline(id: "AL-WM", name: "Wealth Management Firm", type: "wealth management",
                                           contact: BusinessContact(name: "Dana Advisor", jobTitle: "Wealth advisor",
                                                                    organization: "Wealth Management Firm", phone: "+1 555 0101",
                                                                    email: "dana@wealth.example.com", website: "https://wealth.example.com"),
        address: BusinessAddress(street: "100 Wilshire Blvd, Santa Monica, CA", latitude: 34.017, longitude: -118.5005))
    public static let lawFirm = Airline(id: "AL-LAW", name: "Estate Law Firm", type: "estate law",
                                        contact: BusinessContact(name: "Sam Counsel", jobTitle: "Estate attorney",
                                                                 organization: "Estate Law Firm", phone: "+1 555 0102",
                                                                 email: "sam@law.example.com", website: "https://law.example.com"),
        address: BusinessAddress(street: "9465 Wilshire Blvd, Beverly Hills, CA", latitude: 34.067, longitude: -118.4))

    public static let decisionNudgeScript = """
    function evaluate(ctx) {
      var out = [];
      var bp = ctx.boardingPass;
      if (!bp) { return out; }
      var limit = parseInt(ctx.settings.waitingDays || "3", 10);
      if (bp.waitingOn === "passenger" && bp.daysWaiting >= limit) {
        out.push({
          severity: "info",
          message: bp.code + " has waited on the Captain for " + bp.daysWaiting + " days",
          recommendation: { message: "HCS note: decisions stall when they feel irreversible. Send the attorney one question at a time." }
        });
      }
      return out;
    }
    """

    public static var decisionNudge: EngineDescriptor {
        EngineDescriptor(id: "hcs.decision-nudge", name: "HCS decision nudge", type: .contentBehavior, tier: .package,
                         signature: Hashing.sha256(decisionNudgeScript), settings: ["waitingDays": "3"],
                         script: decisionNudgeScript)
    }

    /// Passport rules only, no script (signed as an empty script).
    public static var estatePassport: EngineDescriptor {
        let rules = PassportRules(
            forms: [
                FormRule(id: "pe.advisor-meeting", title: "Advisor meeting",
                         prompt: "Did you meet with your wealth advisor (call, Zoom or in person)?",
                         stamp: "pe.advisor-meeting", stampTitle: "Met with the wealth advisor",
                         when: PassportWhen(event: .flightLanded, flight: "FL-ER")),
                FormRule(id: "pe.attorney-intake", title: "Attorney intake call",
                         prompt: "Did you attend the intake call with the estate attorney?",
                         stamp: "pe.attorney-intake", stampTitle: "Attended the attorney intake call",
                         when: PassportWhen(event: .flightDeparted, flight: "FL-TR"))
            ],
            stamps: [StampRule(id: "pe.trust-signed", title: "Trust reviewed and signed",
                               when: PassportWhen(event: .flightLanded, step: "Review & Sign"))],
            badges: [
                BadgeRule(id: "pe.estate-in-motion", title: "Estate in Motion",
                          summary: "Advisor met and attorney engaged", requires: ["pe.advisor-meeting", "pe.attorney-intake"]),
                BadgeRule(id: "pe.trust-signed", title: "Trust Signed", requires: ["pe.trust-signed"])
            ],
            credentials: [CredentialRule(id: "pe.estate-ready", title: "Estate Ready",
                                         levels: [CredentialLevel(level: 1, title: "Started", badges: 1),
                                                  CredentialLevel(level: 2, title: "Complete", badges: 2)])])
        return EngineDescriptor(id: "pe.estate-passport", name: "Estate Passport", type: .contentBehavior, tier: .package,
                                signature: Hashing.sha256(""), passport: rules)
    }

    public static var protectedEstate: HubPackage {
        let flights = [
            Flight(id: "FL-ER", airlineId: wealthFirm.id, title: "Estate Review & Referral",
                   description: "Review assets and refer to an estate attorney",
                   defaultDeliverables: ["Asset summary and referral"], typicalDurationDays: 7),
            Flight(id: "FL-TR", airlineId: lawFirm.id, title: "Trust Rewrite",
                   description: "Draft the updated trust", defaultDeliverables: ["Final draft of the trust"],
                   typicalDurationDays: 21, engineIds: ["hcs.decision-nudge"]),
            Flight(id: "FL-PU", airlineId: wealthFirm.id, title: "Portfolio Update",
                   description: "Retitle accounts and align them with the trust",
                   defaultDeliverables: ["Accounts retitled"], typicalDurationDays: 14)
        ]
        let template = JourneyTemplate(
            id: "JT-PE", title: "Protected Estate", destinationTitle: "Trust updated and portfolio aligned",
            successCriteria: ["Trust signed", "Accounts retitled to the trust"],
            steps: [JourneyStep(flight: "FL-ER"), JourneyStep(flight: "FL-TR"),
                    JourneyStep(customs: "Review & Sign", durationDays: 5, deliverables: ["Signed trust"]), JourneyStep(flight: "FL-PU")])
        return HubPackage(
            id: "PKG-PE", hubId: "HUB-FF", publisher: "HCS Studio (sample)", title: "Protected Estate",
            summary: "Estate review, trust rewrite, signing and portfolio update across two firms",
            contentRefs: ["Anti-Hustle"], journeyTemplates: [template], flights: flights, engines: [decisionNudge, estatePassport],
            airports: [Airport(id: "AP-EST", name: "Estate Planning", summary: "Advisor and attorney around one family",
                               airlineIds: [wealthFirm.id, lawFirm.id])],
            airlines: [wealthFirm, lawFirm])
    }
}
