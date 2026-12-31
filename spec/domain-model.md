# Avalon Airport — Domain Model v0.15

Baseline: v0.2 (2026-11-18), revised with Claude on 2026-11-22 to match the "Domain Model v0.3" area of the Miro board.
v0.5 (build 8, 2026-11-29): "Plugin" renamed "Engine"; Passport added.
v0.6 (build 9, 2026-11-30): hub files and identities, many journeys per device, stamps only from a human, Verify an action.
Build 13 (2026-12-07): Authority and Trust specified (not yet in code).
Build 10 (2026-12-02): device roles and the AvalonKit modules; Form media, quizzes, course as journey and BTS3 Orbit rings are specified here but not yet in code (the `.avj` schema stays 0.6 until they are).
v0.7 (builds 14-20, 2026-12-08): Form media and quizzes (graded by the Engine), BTS3 Orbit, demo journeys, Flight Builder and Captain approval, journey instruments.
v0.15 (build 44, 2026-12-29): a journey arrives only when what it promised is there, stamps say what stands behind them, neutral things leave trust scores alone.
v0.14 (build 43, 2026-12-29): new devices wait for a yes, every device gets its own copy of a message, delivered means saved, careful storage.
v0.13 (build 42, 2026-12-29): invitations without the member list, joining confirmed by each person's own device, names shown only once checked, pictures next to names.
v0.12 (build 41, 2026-12-29): provider files built from allowed fields, a reply key per file, shares that need closing by hand, checks repeated at approval.
v0.11 (build 39, 2026-12-28): HCS becomes an airport in a generic hub; `Airport.brigadier`, `Airline.firm`.

v0.10 (build 37, 2026-12-28): named Lounges with invitations; new Jet-Stream package kinds.

v0.9 (build 35, 2026-12-26): verified human; new event `human_verified`. Older files load unchanged; a journey with that event does not open in builds before 35.

v0.8 (builds 21-28, 2026-12-09): Apple TV and Apple Watch apps; every waypoint delivers; legs and waypoints named; leg cards; arrival checks; provider addresses; rule-based flight advisories; tilted elliptical Orbit. Schema 0.8 (`AvalonVersion.schema`, written into `.avj`, hub, draft and Jet-Stream files). Every field added since 0.6 is optional, so older files load unchanged.
This file is the single source of truth. Code, prompts and other AI tools read from it. Code lives in `AvalonKit/` (shared Swift package) and the app folders `App/`, `TV/`, `Watch/`, `Widgets/`.

## Principles

1. **The client owns the airport.** Airlines (service providers) operate flights; they never own journeys.
2. **Only the FlightTower persists Journey state.** It lives on the active controller's device. Everyone else proposes.
3. **Humans retain authority. Agents provide recommendations.** Captains and Co-Captains commit; crew, engines and the Concierge submit Proposals.
4. **A human reviews every document.** Providers send deliverables to the Captain through their own channel. Avalon carries only the notice. No Airline, Pilot or agent gets write access to the Captain's storage.
5. **Nothing is overwritten.** Every change is an Event in a hash-chained, append-only log.
6. **Bottlenecks are always visible.** Every delay names who or what is holding the flight, including the Captain.
7. **Built for agents too.** A crew member may be a person or an AI agent acting for its Airline. Both only propose.

## Hierarchy

Hub (a broad category with specific domains of expertise) → Airport (an agreed group of partners in one domain, owned by a Brigadier) → Airline (a service provider, with its own business card) → Flight (a service; may be delivered on another platform, e.g. a Udemy or LinkedIn Learning course, via `url`) → BoardingPass (one instance of a Flight inside a Journey).

There is no standard set of airlines per airport. An airport may hold partner firms (agencies, clinics, doctors around one client). Enterprises (a consulting firm, a Meetup organizer) define their own hubs and airports the same way. Terminals (sub-domains) are an enterprise idea for much later.

**HCS (default identity, build 39).** A Hub is a broad category any firm could join; HCS is an Airport in it, not the Hub.

| Hub | Airport (Brigadier) | Airlines | Flights |
|---|---|---|---|
| Business Transformation | HCS (Dr. K) | Sales Transformation | Anti-Hustle |
| | | Leadership Transformation | Lighthouse Leadership |
| | | Human Transformation | Moonshot-Missions |

- **Brigadier** (`Airport.brigadier`): owns the airport and answers for the whole journey. A name only for now; the override comes later.
- **Practice and firm.** An airline's `name` is the practice (Sales Transformation). `firm` is empty while the airport runs it, and is filled in when a firm signs on. People then see "firm-practice". The airline, its flights and its id stay the same. Both `firm` and `brigadier` are part of the signature.
- **Delivery.** Each HCS flight has three waypoints: a Hyper-Learning course, a live session, and 1-1 coaching.
- **Not in the beta.** The books that were airports before build 39 have no flight yet: Profit off Dysfunction, Beyond the Black Turtleneck, Gods of Gig, BTS3 (Backward Triple Spiral), Dr. Godstein of Marina Del Rey, DeLuLu ELI5, Bricolage Builder, Big Data Boss - No Cap, Disruptor Pitch, Dystoporocco, Unshackled Youth, Silicon Smoke-Jumper, Zen Materialist.

## Hub files and identity (v0.6)

- **One YAML hub file per identity**: identity, version, hubs, packages (each package holds one hub's airports, airlines, flights, journey templates and engines), signature. Example: `samples/hubs/community-sample.yaml`. The shipped files live in `SampleCatalog.hubFiles`.
- **Identity**: `shared` (an open hub with many independent providers) or a named identity (HCS, a firm) that curates its hubs. Named identities are listed at the top of the Hub screen; touch and hold pins one to the top; tapping expands its hubs. Shared hubs are listed below.
- **Gold flight-wing pin (verified)**: a named identity whose file `signature` matches the file's fingerprint (identity, version, and every hub, airport, airline, flight, template and engine). Stand-in for real signing; HCS ships signed. How paying customers get verified comes later.
- **Hub library** (Hub → Manage hubs): import (a file with the same identity replaces the installed one), export as YAML to edit elsewhere, remove (journeys already started keep running), restore the shipped samples, and **Reset demo** (deletes every journey, the Passport and the Atlas; hubs stay).
- Shipped identities: HCS (verified) and fictional demo identities: a financial advisor, a medical boutique, and a Meetup organizer with three exploring meetups. All demo firms, people and numbers are made up.

## Device roles (build 10)

One Avalon, four devices. The iPhone/iPad app is the only writer.

| Device | Role | Can | Cannot |
|---|---|---|---|
| iPhone and iPad (one app; iPad defaults to landscape) | The writer | Edit YAML (hub files, engine files), run Engines (JavaScriptCore), hold the Captain keys, host the FlightTower, send and receive on Jet-Stream | |
| Apple Watch | Views and signs | Show journeys, flights and Forms; sign (a human yes on a Form, so a Stamp) | Run Engines (no JavaScriptCore), edit YAML, talk to Jet-Stream directly. Gets its data via the iPhone. |
| Apple TV | Read-only and shared | Show journeys, boards and the Passport on a shared screen | Sign anything, show web views, keep more than a tiny local cache. Pulls what it shows from sync. |
| Widgets | Glanceable | Show status from the app's shared data | Write anything |

**AvalonKit modules** (`AvalonKit/Package.swift`): `Model` (Hub, Airport, Airline, Flight, Journey, BoardingPass, Passport parts, Credential, roles including the Captain, sample data; no Yams), `YAML` (hub files, `.avj` manifests, engine files), `Engine` (EngineRunner with JavaScriptCore, default engines, FlightTower, GroundCrew; never linked by the watch app), `JetStream` (package format), `Passport` (the Passport holder; results only), `Visuals` (shared SwiftUI pieces). The watch app uses Model and Visuals only (never Engine). The TV app also links Engine (build 22), read-only: until sync exists it builds the demo journeys and reads their flight boards with the same code as the iPhone/iPad; it never runs a Tower change. The `Shared/` folder (in both the iPhone/iPad and TV targets) turns journeys into what Visuals draws: route legs, departure rows, Orbit dots and the journey instruments.

**Apple TV screens (build 22):** Departures (pages itself every 10 seconds, like an airport screen), Orbit (All or chosen journeys; moving through the waiting list lights up its dot), Journeys (Route or Altitude for each journey; the fog causes are listed beside the chart instead of tapped), About. Driven by the Siri Remote focus engine; no signing, no web views, no media.

**Apple Watch (build 23):** the watch reads a `WatchSnapshot` (Model): each journey's next leg, legs left, what it waits on (with its BTS3 ring), and the Captain's pending Forms. The iPhone builds it with `WatchSnapshot.make(captainName:journeys:forms:)` and will send it over Watch Connectivity once the watch app is paired with the iPhone app (it ships watch-only until then and shows `WatchSnapshot.sample`). Signing on the watch makes a `WatchSignature` (form, answers, media played, time) for the iPhone to turn into the Stamp; the watch never writes the Passport itself. Pages: Next legs · Sign · Orbit · Your actions. Media: playable audio/video and pictures open on the watch ("played" is checked at the end of playback); lessons and other web links say "sign this one on your iPhone". Quizzes graded by an Engine are signed on the iPhone. Complications and the Smart Stack come with the Widgets target.

**Widgets (build 33):** a WidgetKit extension (`AvalonWidgets`, iPhone and iPad) with two widgets: **Next leg** (the most urgent next leg across journeys, held-up first, and who holds it; small, medium, Lock Screen rectangular and inline) and **Your moves** (inner-ring waits and Forms to sign; small, medium, Lock Screen circular and rectangular). They read the same `WatchSnapshot`, which the app writes to the App Group `group.studio.hcs.avalon` after each change (Forms without answers or media links) and then reloads the timelines. Read-only: tapping opens the app. Until the App Group is enabled on the developer account, nothing is shared and the widgets show `WatchSnapshot.sample` marked "Sample". The Tank is never included.

## Form media (build 14)

A Form may carry media the person has to open or play before answering:

```yaml
media:
  type: image | audio | video | preroll | lesson
  url: https://...
  require: none | opened | played
```

- `played` applies to audio and video only, and is only enforceable for direct media files or HLS streams that AVPlayer can play. Any other link (a YouTube or Vimeo page, etc.) is treated as `opened`, and the YAML editor warns the Captain when a Form asks for `played` on such a link.
- Images and lesson pages support `opened` only.
- Build 14: `FormRule` and `PassportForm` carry optional `media` and `questions`; the verified Form records `answers` (question id → choice). Older saved forms load unchanged.
- Media is linked, never sent through Jet-Stream. Private media uses signed, expiring URLs from wherever it is hosted.

## Quizzes (build 14: questions and answers; build 19: graded by the Engine)

- A Form may carry questions.
- The answer key and the scoring live in the Engine. The Passport holds no logic: it records the answers and the result.
- The Engine places the Stamp or Badge request from the score; a human still signs (the Stamp exists only after the person's yes, as in v0.6).

## Course as journey (build 10; shown by the demo journey "Learn Anti-Hustle" since build 15)

A course is modelled with the existing objects, no new layer:

| Course | Avalon |
|---|---|
| Course | Journey |
| Module | Flight |
| Lesson + quiz | Form (with media and questions) |
| Certificate | Credential (Passport) |

## Orbit: BTS3 rings (build 14)

BTS3 (Backward Triple Spiral). The Orbit view places each waiting action on a ring named by **who takes the flight's next action**:

| Ring | Who acts next |
|---|---|
| Inner | Captains, Co-Captains and Passengers |
| Middle | Organizations and their people (crew, pilots) |
| Outer | Third-party providers that are not on the manifest or the boarding pass |

**Picture (build 27):** broad coloured tracks shaped as tilted ellipses that fill the space. A dot sits in its ring's track at its legs-to-land angle (LAND at the top) and sways along the track around that spot, faster and with a longer trail the longer the action has waited (`OrbitDot.waitingDays`). Reduce Motion: still dots, trail only. Shared by iPhone/iPad, Apple TV and Apple Watch.

**Identity (build 28):** a `WaitingAction`'s id is `<journey id>/<boarding pass id>`; boarding pass ids repeat across journeys ("BP-2"), so the boarding pass id alone is not unique.

A journey may have several waiting actions in different rings at once (for example the Captain owes a decision while an outside lab owes a result).

How a waiting action gets its ring (build 14, from `waitingOn`): passenger or document → Inner; airline or another flight → Middle; external → Outer. A Customs step with nothing else holding it → Inner (the Captain's decision). A flight under way with nothing holding it → Middle (the airline is acting). Scheduled legs that haven't started are ahead, not waiting. `legsToLand` counts open legs from this one to the destination.

## Authority and Trust (decided 2026-12-07; authority states in code from build 31, Trust Engine from build 32)

Avalon accepts agents but keeps humans in the loop: **the human Captain owns every authorization.**
HITL authority queue: **Human initializes → Agent recommends → Human authorizes → Agent executes → Human verifies.** Every step may also be done by a human.

### Two tracks on every Flight

| Track | States | Says |
|---|---|---|
| Motion | Initialize → Recommend → Authorize → Execute → Verify → Close | where the flight is |
| Authority | Initiated, Requested, Granted, Rejected, Expired | who has let it move |

- **Initiated** (added 2026-12-23): started by someone, person or agent, but not yet sent to the human who answers. **Requested**: sent, waiting for that human, with a deadline.
- Every **authority request names the move it unlocks** (from one motion state to the next), who asked, who may answer, and when it expires.
- **Any verified entity** (human or agent) may request; **only a human** may grant or reject.
- **Expired** is set by an Engine when the deadline passes. Engines hold rules; a human still answers.
- The existing flight statuses (scheduled, boarding, in flight, delayed, landed, ...) become a **display derived from the motion state**, not a second record.
- **Verify completes when a human signs a Form**, and that signature is the Passport Stamp: one act moves the flight and records the proof.

```yaml
flight:
  state: authorize
authority:
  - id: AR-17
    unlocks: { from: authorize, to: execute }
    requestedBy: agent:harbor-pilot   # any verified entity
    answeredBy: captain:kole          # humans only
    state: granted                    # requested | granted | rejected | expired
    reason: null                      # set when rejected
    expiresAt: 2026-12-10T17:00:00Z
```

**In code (build 31):** `AuthorityRequest` (Model) lives on the leg it unlocks (`BoardingPass.authority`): title, prompt, the move it unlocks (`MotionState` from → to), who asked and whether an agent, who answers (a human role, "Captain" by default), state, reason and note, who answered and when, initiated/requested/answered times, deadline (default 3 days after sending), and the Engine rule it came from. The FlightTower moves it: `initiateAuthority` (anyone) → `sendAuthority` (sets the deadline) → `grantAuthority` / `rejectAuthority` (only a Captain or Co-Captain, and not after the deadline; rejecting needs one of the three reasons) or `expireAuthority` (on every tick, past the deadline). An Initiated request can be discarded; every other change is an Event (`authority_initiated`, `_requested`, `_granted`, `_rejected`, `_expired`). A built flight's Request authorization tile raises a Requested request on its leg when the flight departs (once per rule), instead of a Passport Form. A Requested request is a waiting action on the **Inner** ring (the Captain answers), adds a hand to the leg's flight level, shows as fog when it expires unanswered or will within a day, and raises the advisory "Authority expiring". Shown in Tower → Inbox (Request authority, waiting, initiated, record) and on leg cards. The motion track itself (a flight's own Initialize → Close state) is still planned; for now `MotionState` only names what a request unlocks.

**Rejection reasons** (the person picks one):

| Reason | Counts toward |
|---|---|
| No interest | Self-Orientation (the recommendation did not serve the Captain) |
| Resource conflict (time, money, capacity) | Nothing; neutral |
| Unclear purpose | Credibility (a communication failure) |

### Waypoints

A Flight has Waypoints (its stages; see "Waypoints deliver" for the naming); each Waypoint holds **Forms, Authority requests, Stamps and Messages**. In code today a Waypoint holds its deliverables, and its Forms are matched by title ("<waypoint>: <tile>"); Authority requests and Messages on a Waypoint wait for the authority track.
A **Form is a guided decision-support artifact**: questions to ask, media to watch, a document to review, answers to collect, an authorization to request (see Form media and Quizzes).

### What a journey owes before it arrives (build 44)

A journey arrives when every leg that wasn't cancelled has landed, everything those legs promised is filed, done or waived, and no approval is still open. A filed document counts for the promised item with the same title. For anything else the Captain or Co-Captain marks the item done, or waives it with a reason (`SettledItem`, an Event). A built flight's tile settles itself when its Form is stamped or its request is approved. The Inbox lists what is left once every leg has landed.

### What stands behind a Stamp (build 44)

Every Stamp shows its basis (`StampBasis`), and the basis is part of its fingerprint: reported by you, confirmed when asked, quiz passed, arrival noticed by the phone, or approved by a Captain or Co-Captain. An approval, a passed quiz and an arrival can't be self-reported. Granting a request that an Engine's rule asked for places its Stamp. If the phone didn't notice an arrival, the person can still say they were there; that Stamp is marked as their report and counts toward no badge.

### Who is my person?

Every waiting action shows a **named human who answers for it**, even when an agent does the work (e.g. "Pilot: AI crew, sponsored by <person>, <airline>"). On the BTS3 rings: Inner = the Captain; Middle = the Brigadier or a human pilot of the Airline; Outer = a named contact at the outside provider where one exists.

### Trust Engine

The Passport holds results only; a separate **Trust Engine** computes standing. Basis: Maister, Green and Galford's trust equation, **Trust = (Credibility + Reliability + Intimacy) / Self-Orientation**.

| Component | Question | Signals |
|---|---|---|
| Credibility | Does this member know what they are doing? | journeys completed, outcomes verified, specialization stamps, crew roles served, months on Avalon; "unclear purpose" rejections count against |
| Reliability | Does this member follow through? | tasks assigned vs completed, average completion time, authority granted vs rejected |
| Intimacy | Do people feel understood, supported and safe? | distinct Captains helped, kudos received |
| Self-Orientation (lower is better) | Do actions serve the member or the outcome? | "no interest" rejections, flight abandonment, policy violations |

- **Tiers, not numbers.** Each component and overall Trust is one of:

| Tier | Colour | Meaning |
|---|---|---|
| New | blue | not enough flights yet (neutral, not a judgment) |
| Training | brown | below Fine |
| Fine | bronze | |
| Good | silver | |
| Great | gold | |

- **A tier is always shown with the flight count** ("Training · 6 flights" reads differently from "Training · 120 flights").
- **Trust is per Hub** (content category). For the MVP **HCS defines the Hubs**; every hub file carries a `category` field (for now, the hub itself) so enterprise-defined hubs or generic HCS categories can be added later without rework.
- Tier labels share colours with Passport Credential levels (Bronze, Silver) on purpose; keep the labels distinct.
- **Later:** the numeric score and its formulas are published to members (as on Yelp or Meetup).
- Each component is normalized to the same range before combining; Self-Orientation uses a neutral starting value so a new member's score cannot explode. Formulas are tuned once real data exists.
- **Neutral (build 44):** a Captain's cancellation, a leg still ahead or under way, and a "resource conflict" rejection count toward nothing. Completion compares landed legs with counted abandonments.
- **In code (build 32):** `TrustEngine` (Engine) computes a `TrustProfile` (Model) per airline per hub from the journeys and event logs on this device and the Passport's Stamps: completed flights; Credibility (completion, legs verified by a Stamp, experience, minus "unclear purpose" rejections), Reliability (landed within a day of plan, completion, authority granted vs rejected), Intimacy (distinct journeys and Captains), Self-Orientation (neutral start 0.2, plus "no interest" rejections and counted abandonments; shown inverted so Great means it serves the outcome), Overall = average of the first three, reduced by Self-Orientation above neutral. Tiers: New under 3 completed flights; then Training < 0.45 ≤ Fine < 0.60 ≤ Good < 0.75 ≤ Great. Abandonment = a leg cancelled by its crew (from the event log), with the grace rules (first 90 days: 5 a month free, no pool; rolling 12 months). Shown in Hub → Provider trust and as a badge on leg cards. Until co-signed flight summaries travel through Jet-Stream, it only knows this device's journeys.

### Jet-Stream: minimal traffic

- **Completed flight:** one summary at Close, signed by the Captain and the pilot, carrying the counts the Trust Engine needs (authority granted, rejections by reason, tasks assigned and completed, kudos). Only co-signed events count, so a member cannot inflate their own record, and journey details stay on the Captain's device.
- **Cancelled flight:** the flight closes as cancelled; only the status goes through Jet-Stream. No credibility or trust is recorded.

### Cancellations and abandonment

- Every cancellation records **who cancelled**: Captain or pilot/airline.
- **Captain cancels:** neutral, nothing recorded against anyone.
- **Pilot or airline cancels mid-flight (abandonment):** no credibility or trust, but it counts toward the member's **abandonment rate** (part of Self-Orientation).
- **Grace period:** during a member's first 90 days, 5 pilot cancellations per month do not count. Per member (not per hub), no pool: unused allowance does not carry over. After 90 days every abandonment counts.
- Abandonments count over a **rolling 12 months**.

### Identity (resisting account resets)

- **MVP:** phone-number verification at sign-up (one number per account), plus **Airline vouching**: a pilot attached to an Airline is vouched for by its Brigadier, and a reset loses that affiliation. Firm email domains are one way an Airline vouches.
- New accounts start at "New · 0 flights"; a cap on open flights for New members is to be decided.
- **Later:** HCS-certified CDDs and OBAs require an ID check, shown with the gold wings pin (as verified hub identities are).

### Open questions

- Do agents earn their own Trust, or only their human sponsors?
- Is "Training" shown publicly from the start, or only once a member passes a minimum number of flights?

## Flight Builder (build 16)

- **Brigadiers and Pilots** build and edit flights without typing YAML: Waypoints and Form actions are tiles dragged from a tray at the bottom onto the flight path. Tap a placed tile to fill in details; drag it back to the tray to remove it; drag a Waypoint along the path to reorder.
- **iPhone:** a vertical line, boarding at the bottom, LAND at the top. **iPad (landscape):** a curved path like the Route Map.
- **Tiles:** Waypoint, Ask questions, Watch media, Review document, Collect answers, Quiz, Request authorization, Verify (stamp), Arrive (location, build 26). Each tile shows its name underneath (build 21); the tray explains "drag up to add, hold and drag back down to remove". Tapping a tile adds it to the selected waypoint.
- **Every waypoint needs a deliverable (build 24):** see "Waypoints deliver".
- **Publishing (MVP):** a built flight (`FlightDraft`) stays on the builder's device until they send it to a Captain (a YAML file, `*.avflight.yaml`). The Captain opens it (or Hub → Review a flight a pilot sent), reviews every Waypoint and action, picks the Hub and Airport (HCS in the MVP) and approves, or rejects with a reason (no interest, resource conflict, unclear purpose).
- **Approval (build 19)** adds to that hub package: an Airline for the builder ("<name> (pilot)"), the Flight, a one-step journey template, and a package Engine whose Passport rules hold one Form per action (requested when the flight departs), titled "<waypoint>: <tile>". Quiz answer keys live only in that Engine. A Request authorization tile becomes a Form its authorizer answers (build 24) until the authority track is in code; an Arrive tile becomes an arrival Form (build 26). The Flight keeps the builder's waypoints (`Flight.waypoints`, build 25) and lists one deliverable per tile ("Kickoff: Quiz passed"). Approved flights are kept apart from the hub files and merged in, so a newer shipped HCS file never drops them.
- **Replies (build 30):** the Captain's decision goes back to the builder as a small YAML file (`*.avreply.yaml`, a `FlightReply`: draft id, decision approved or rejected, reason, optional note, who and when), sent the way the flight came. A rejection carries one of the three reasons (`RejectionReason`: no interest, resource conflict, unclear purpose) and the Captain's note. Opening the file on the builder's device marks the draft approved or rejected and shows the reason and note; the builder fixes it and sends it again.
- Waypoints are a straight sequence in the MVP (no branches).

### Quiz rules (decided 2026-12-07)

- A quiz has a **question bank**, a number to **ask per attempt**, a **pass mark** (e.g. 2 of 3), a **retry style** (draw new questions from the bank, or reshuffle the same ones; falls back to reshuffling when the bank runs out) and **notify after** N fails (default 3).
- **A fail blocks the flight:** the Waypoint can't be completed until the quiz is passed.
- After N fails the **pilot or quiz creator is notified**, and a waiting action appears on the **Middle** ring of Orbit.
- The pilot may then **reset attempts**, **edit the quiz** (the traveler starts fresh), or **mark passed**, which is an authority request the **Captain must grant**.
- The **answer key and pass mark live in the Engine**; travelers never see them.
- **In code (build 19):** `FormRule.quiz` (the Engine's `QuizSpec`), `QuizSpec.draw` (new questions or reshuffle), `QuizGrader` (Engine), and quiz state on `PassportForm` (`quizAttempts`, `quizUsedIds`, `quizLocked`, `quizPassed`). Locking sets the leg's `waitingOn` to its airline, so it appears on Orbit's Middle ring; reset and "mark passed" clear it. The quiz blocks signing that Form (its Stamp); blocking the leg's status itself waits for the authority track.

## Waypoints deliver (decided 2026-12-08; in code from builds 24 and 25)

**Naming (build 25):** a **Journey** is made of **legs**: one Flight each, one service from one airline (a BoardingPass; the dots on the Route map). A **Flight** is made of **waypoints**: its stages, laid out in the Flight Builder (`Flight.waypoints`, copied onto the leg as `BoardingPass.waypoints`). A **waypoint** is made of **tiles**, its deliverables. "A Flight is one service from one airline" holds everywhere: built flights stay one leg; their waypoints never become legs.

A waypoint marks something delivered, not time passing. **Every waypoint has at least one deliverable**, or it is not a waypoint, so **every leg delivers** because its waypoints do. A Flight without listed waypoints counts as one waypoint delivering its `defaultDeliverables`; a customs leg delivers its step's `deliverables`.

- **Every Flight Builder tile is a deliverable:** Ask questions (questions answered), Watch media (media watched), Review document, Collect answers, Quiz (quiz passed), Request authorization (authorization given; answered as a Form until the authority track is in code), Verify.
- **Flight Builder:** a new waypoint must get its first tile right away: the tray offers only deliverables and the waypoint pulses; leaving without one removes it. A waypoint's last tile can't be removed without swapping it or deleting the waypoint. A flight with an empty waypoint can't be sent to a Captain, and a Captain can't approve one.
- **Hub content:** each Flight waypoint lists at least one deliverable, and each journey step delivers something: a flight step through its Flight's `defaultDeliverables`, a customs step through its own `deliverables`. A hub file with a waypoint that delivers nothing is rejected ("waypoint X has no deliverable"). An approved built flight lists one deliverable per tile ("Kickoff: Quiz passed").
- **Journeys:** when a journey starts, each BoardingPass records its `expectedDeliverables`. Journeys started before build 24 get them filled in from their hub template when the app loads.
- **Route screen:** the lower third is the leg's card: status, who it waits on (ring colour), and what it delivers. When the leg's Flight has waypoints, the card groups the deliverables and Forms under each waypoint (Forms a built flight asks are titled "<waypoint>: <tile>"); otherwise it lists them flat. Deliverables are matched to the ones that arrived; Forms have Sign. Tap a leg on the map to bring its card up; the arrows step through the rest. Cards with a Form waiting on the Captain have a gold edge.

## Arrival checks (decided 2026-12-09; in code from build 26)

A waypoint can carry a place to arrive at (a doctor's office, a concert venue): the **Arrive** tile in the Flight Builder (its deliverable: "Arrival verified").

- **The tile holds** the address (found on the map), how close counts as arrived (200 m default; 500 m or 1 km for big venues), and a **time window** of 30-minute steps up to 4 hours, either side of the appointment time.
- **On the phone:** the arrival Form waits quietly (it doesn't pop up when the flight departs). The traveler can set the appointment time on the leg card; the check is armed for appointment time ± window, or all day on the leg's due day if no time is set. Entering the circle inside the window notes the time, sends a notification ("You've arrived") and opens the Form. **Location only asks; the person's yes is the Stamp.**
- **Missed:** still unconfirmed after the window closes, the leg shows fog: "Arrival not confirmed at <address>". The Form stays open to confirm late.
- **Privacy:** the address is the provider's, set by the Pilot. The person's location never leaves the phone and no trail is kept; nothing about it goes through Jet-Stream. Without location permission the Form can still be signed by hand.
- **Limits:** iOS watches at most 20 places per app, so only the next 20 open arrival checks (opening within a day) are watched.

## Journey views on iPad (decided 2026-12-09; in code from build 27)

- **Airlines carry an optional business address** (`Airline.address`: street, optional coordinates; coordinates missing are looked up on the device). Provider addresses only, never the Captain's or a traveler's.
- **Stops:** the stop list plus a map of providers (portrait: under the list; landscape: beside it). A pin per leg with an address, numbered by leg and coloured by status; legs at one address share a pin ("1·4"); Arrive places show with their circle. Legs without an address (your decisions, outside parties) get no pin.
- **Route:** the route map plus every leg as a card stacked vertically (landscape: side by side). Collapsed cards show status, who acts next in its ring colour, a Form flag and an advisory flag; the selected one opens to its waypoints, deliverables, Forms and its advisory.
- **Altitude:** chart and dials, then the briefing: up to three **flight advisories**, the **fog** list (always visible) and the **hands on each leg** (what its flight level is made of).
- **Appearance (build 30):** the iPhone/iPad app follows the system's light or dark appearance (Tower → Settings → Appearance: Follow system, Dark or Light). Instruments stay dark in either: Departures board, Route map, Altitude chart and dials, Orbit, leg cards and the Flight Builder. Apple TV and Apple Watch stay dark.
- **Flight advisories are rule-based, never AI.** Fixed wording filled with the journey's own names and numbers, on complexity and dates only: (1) a leg at FL4+ due within 10 days; (2) a slipped ETA and the legs that move with it; (3) low fuel: the landing slipped and under 35% of the planned schedule is left; (4) an outside party holding a leg more than 5 days; (5) an arrival due today with no appointment time set. Most urgent first. **Thresholds (build 30)** are adjustable per device in Tower → Settings → Flight advisories: due soon 3 to 30 days (default 10), outside holding 1 to 21 days (default 5), low fuel 10 to 60% (default 35).
- **Orbit:** broad coloured tracks shaped as tilted ellipses that fill the space. A dot sits in its ring's track at its legs-to-land angle (LAND at the top) and sways along the track: faster, with a longer trail, the longer the action has waited. Reduce Motion: still dots, trail only.

## Journey instruments: Altitude v2 (decided 2026-12-08; in code from build 20)

The Altitude view becomes an instrument panel. Each instrument has one meaning; they are never added together, so the Captain can always see why something changed. Everything is computed from data the journey already records. Mockup: Miro board, screen 12.

| Instrument | Shows | Computed from |
|---|---|---|
| **Altitude** (vertical axis, labelled "Complexity") | Coordination complexity at each Waypoint: how many hands are on it and deliverables waited on | Distinct parties on the Waypoint (airlines, crew, outside providers), open deliverables, pending authority requests. Form work (questions, quizzes, documents) does **not** count: that is the Captain's time, on the tachometer |
| **Fog** (turbulence) | Where things are going wrong | Rescheduled legs, failed Forms, expiring authority requests |
| **Fuel** (dial, one per journey) | Schedule buffer left | Planned landing vs projected landing (ETA against real time) |
| **Airspeed** (dial) | Turnaround of everyone except the Captain | Average time from hand-off to action for airlines, crew and outside providers (Middle and Outer rings) |
| **Tachometer** (dial) | Turnaround of the Captain | Average time from hand-off to action for Captains, Co-Captains and Passengers (Inner ring): Forms, authority, decisions |
| **Tank** | The Captain's own budget for a journey | **Display only (build 33).** The Captain enters a total and what's been spent per leg; the dial shows what's left (E to F). Avalon pays no one, gives no financial advice, and never shares it: kept in a file on the device, not in YAML, Jet-Stream, the Watch or widgets |

**MVP measures (build 20):** Altitude = distinct parties on the leg (its airline, assigned crew, an outside provider it waits on, you for decisions and your own waits) + open deliverables, capped at FL5. Fog = ETA later than planned, delayed or holding, an outside provider silent for 2+ days, a failed or locked quiz. Fuel = planned journey length minus the slip of the projected landing. Airspeed = average age of current waits on the Middle and Outer rings. Tachometer = the Captain's average response to this journey's Passport Forms (answered and still open). Dials: under 1 day fast, 1 to 3 days middle, over 3 days slow; the needle tops out at 5 days. Expiring authority joins Fog and Altitude when the authority track is in code.

**Altitude**
- Flight levels **FL1 to FL5**, not raw counts. Gridlines and labels run from **green (FL1, simple)** through yellow-green, yellow and orange to **red (FL5, most hands)**.
- X is evenly spaced: one slot per Waypoint across the screen width.
- Each Waypoint's label names its level and who is involved (e.g. "FL4 · attorney, county office, you") and is tied to its point by a very thin dotted leader line.
- Flown stretch solid teal, ahead dashed grey, plane at the current Waypoint, LAND at the right.

**Fog**
- A haze **behind** the path (never hiding it) over the affected Waypoints; thicker as issues pile up, lifting when they are resolved.
- Also fog (build 26): an arrival not confirmed before its window closed. Since build 27 the causes are also listed permanently under the dials, with the hands on each leg and the flight advisories (see "Journey views on iPad").
- Tap the fog to list its causes (e.g. "rescheduled twice; county recorder: no reply in 4 days; Captain authority expires Friday").

**Dials** (Fuel, Airspeed, Tachometer)
- Semicircle dials split into **three segments with a small gap** between them; the needle does the pointing.
  - Fuel: red (empty), yellow, green (full).
  - Airspeed: three greys, darker slow to lighter fast.
  - Tachometer: yellow (slow), light blue, blue (fast).
- Each dial shows its reading as text too (e.g. "4 of 16 days", "3.4 days", "0.8 days").
- **Turnaround** = time from when something is handed to someone (a Form appears, an authority request is sent, a deliverable is due) until they act on it, averaged over the recent stretch of the journey.
- The tachometer is shown **neutrally** ("your average response: 0.8 days"); it is for the Captain's awareness, not a warning light.
- Reading them together: fuel dropping with airspeed low points to the airlines or outside providers; fuel dropping with the tach low points to the Captain. Airspeed also feeds pilots' Reliability in the Trust Engine.

## The pipeline

Engine → Finding → Proposal → Captain approves (or an auto-approve rule) → GroundCrew runs the action → ActionRecord → Event.

## Roles

| Role | Lives on | Can propose | Can commit / write |
|---|---|---|---|
| Captain | FlightTower | Yes | Yes |
| Co-Captain | FlightTower | Yes | Yes |
| Passenger | FlightTower | No | No |
| Observer | FlightTower | No | No |
| Pilot | BoardingPass (crew) | Yes | No |
| Co-Pilot | BoardingPass (crew) | Yes | No |
| Crew | BoardingPass (crew) | Yes (limited) | No |

Crew `kind`: human or agent.

## Objects (see `AvalonKit/Sources/Model/Models.swift` for every field)

**Business cards (v0.4):** Hub, Airport and Airline may carry a `contact` BusinessContact (name, jobTitle, organization, phone, email, website, photoURL). This is the firm's public card and may travel in YAML. Personal contact details of Passengers and tower members never do. Photos travel only as https links the app downloads. An Airline may also carry `address` (BusinessAddress: street, optional latitude and longitude; build 27), the firm's public business address for the Stops map.

**Product (sellable):** HubPackage (content refs, JourneyTemplates, Flights, engines, Airports, Airlines, customizedFor), JourneyTemplate (ordered steps: an Airline's Flight, or a Customs step with its own `deliverables`), Flight (template, engineIds, `defaultDeliverables`, optional `url`, optional `waypoints`: FlightWaypoint = title + deliverables), Engine (EngineDescriptor).

**Journey:** Journey (made of legs), Destination, BoardingPass (= a leg: one Flight or a Customs step; status, ETAs, waitingOn, dependsOn, crew, `waypoints`, deliverables, engineIds, `expectedDeliverables` copied from its Flight or step when the journey starts), Waypoint (a stage inside the leg's Flight: title, dueAt, reachedAt, `deliverables`), Deliverable (sent → received → reviewed → filed), WaitingAction (derived, for Orbit: who acts next and its BTS3 ring), Repository (a folder in the Captain's storage, via a Connector), Lounge (members only), AtlasEntry (reserved).

**Flight Builder (device only):** FlightDraft (title, author, status draft/sent), DraftWaypoint, DraftAction (kind ask, media, document, answers, quiz, authorize, verify, arrive; details per kind), QuizSpec (bank, ask count, pass mark, retry, notify after), ArrivalSpec (address, coordinates, radius, window).

**Watch (build 23):** WatchSnapshot (journeys with next leg, legs left and what each waits on; pending Forms), WatchSignature (form, answers, media played, time).

**Derived in the app (not stored):** JourneyInstruments (flight-level legs, fuel, airspeed, tachometer), Advisory (rule-based flight advisory: rule, leg, text, rank), route legs, departure rows and Orbit dots (`Shared/`).

**Governance (device only):** FlightTower (controllers, autoApproveRules, hosts the EngineRunner and GroundCrew), Credential (journey access: permissions read/propose/invite/observe, scope, expiry), ReplyKey (one per file sent to a provider, 30 days, stored only as a fingerprint), StorageGrant (read-only folder access tied to a Credential, expires at landing), Connector (storage or calendar; MVP uses the iOS Files app and the device calendar), Proposal (replaces Update), ActionRequest.

**Log:** Event (immutable, hash-chained), StatusChange, ActionRecord, Finding (engineId, engineType), Manifest (`.avj`, renamed from JourneyPackage; not the Passport Manifest).

**Passport (device only, v0.5):** Passport, PassportForm, PassportStamp, PassportBadge, PassportCredential, ManifestLink; engine rules PassportRules, FormRule, StampRule, BadgeRule, CredentialRule, PassportWhen. See `Passport.swift` and `PassportRules.swift`. FormRule may carry `media`, `questions`, `quiz` and `arrival`; PassportForm adds `answers`, quiz state (`quizAttempts`, `quizUsedIds`, `quizLocked`, `quizPassed`), and for arrival Forms `arrival`, `appointmentAt` and `arrivedAt`.

**Transport:** JetStreamPackage (one small YAML package carried by Jet-Stream; kind `lounge` in build 5).

## Engines (renamed from Plugins in v0.5)

An **Engine** is a set of rules that reads Avalon's YAML. Engines decide; nothing else holds game rules or logic.

- One **EngineRunner** inside the FlightTower. It verifies package engine signatures, loads the engines of the boarding pass being evaluated (engines ride on one Flight), runs them on triggers (onProposal, onEvent, onAppOpen, onSchedule) and collects Findings and Passport requests.
- **EngineType** and run order: security → analytics → contentBehavior.
  - security: block, warning, info
  - analytics: warning, info, may raise a Proposal
  - contentBehavior: info and recommendation only
- Once a security engine blocks, later types do not run.
- **Tiers:** default (ships in the app, always wins) and package (arrives in a HubPackage or an engine file). A package engine can add rules but never replace or weaken a default.
- **Defaults:** Security (permissions, credentials, access control, delay accountability), Flight checks (pre-flight, in-flight, landing; security type because it holds flights), Delay rules (analytics; settings graceHours, staleContactDays).
- Package engines are YAML (settings and Passport rules) plus a JavaScript `evaluate(context)` function run in JavaScriptCore with nothing bridged in. They return Findings and Passport requests only.
- **Engine files (enterprise updates).** Enterprise customers update engines without an app build: an engine file is YAML + JavaScript (`samples/engines/hcs-accelerator-passport.yaml`). Fields: id, name, type, version, signature, settings, passport, flights, script. Imported in Tower → Settings → Engines by a Captain or Co-Captain. An imported file is always a package engine; a newer file with the same id replaces the old one; `flights` attaches it to those flights; every install is an `engine_installed` Event. `signature` is the SHA-256 of `script` (of an empty string for a rules-only engine), standing in for real code signing.
- **Engine lock (build 34).** That signature only shows a script wasn't altered by accident; anyone, an AI agent included, can compute one. So Avalon runs engine code only when it ships in the app (`EngineTrust.shipped`). Any other engine that contains a script is refused, whichever way it arrives: an engine file, a hub file (the whole file is refused, with the reason) or a saved journey. Rules-only engines, including the ones the Flight Builder makes, are not affected. Tower → Settings → Engines lists what was refused. Certified Engineers with real signatures come later (Enterprise).
- **Time limit (build 34).** A script gets 2 seconds. One that runs longer is stopped, reported as a Finding and not run again until the app restarts.
- **Agents (rule for MCP).** No agent can install, change or approve an engine; a future MCP server must not offer such a command.
- Files written before v0.5 (`plugins`, `pluginIds`, `packagePlugins`, `pluginId`, `pluginType`, author `plugin`) still load and are read with the new names. Event hashes keep the old author name so older logs still verify.

## Verified human (build 35)

Some decisions need a person who is present, not only the Captain's role: **installing an engine, adding a hub file, approving a built flight, letting someone in, sharing a folder or issuing a key, changing what approves itself, and (build 37) inviting someone to a Lounge or joining one**. Customs crossings join the list when Crew Bay exists.

- **Attention, then security.** The person drags the item onto the seal, then Face ID, Touch ID or the device passcode unlocks this device's key (Secure Enclave), which signs that exact item. A "Confirm without dragging" button leads to the same check.
- **The tower checks it, not the screen.** `HumanGate` refuses the change without a signature that matches the item, is under two minutes old and hasn't been used. Code or an AI agent calling the tower directly gets a refusal. A tower with no key is locked.
- A Captain's proposal that opens access waits in the Inbox unless it came with a confirmation. Closing access never waits.
- Each confirmation is an event, `human_verified`, with the item in plain words, its fingerprint and the signature.
- Everyday steps (status, ETA, filing) are not affected.
- On Android the equivalents are BiometricPrompt (strong biometric or device credential) and a StrongBox or TEE key.

## Passport (v0.5)

**Passport** is verification of actions completed in journeys, including actions outside Avalon and Jet-Stream ("I attended the Zoom call"). It lives on the person's own device, and is the fifth bottom tab.

**Passport is not Atlas.** Atlas holds the history of journeys: timeline and outcomes. Passport holds proof of the actions inside them.

| Part | What it is |
|---|---|
| Forms | One-step verification of an action. An engine asks, or the person starts one ("Verify an action"); the person answers "Yes, I did this", "It didn't happen" or "Later". |
| Stamps | Timed audit trail of finished actions. Hash-chained (like the Event log), so an edit or gap is detectable. **Created only by a human saying they did it** (v0.6). |
| Badges | A collection of completed actions: a set of Stamps. |
| Credentials | Levels reached by completing Badges (Bronze, Silver...). One record per credential; it moves up in place. Not the journey access `Credential` a Captain issues to crew. |
| Manifest | Links to content, each personal, privately shared or public. Media is not passed through Jet-Stream: it stays on the device (copied into the app's Passport folder) or wherever the person keeps it; the Manifest only links to it. A file on the device cannot be public. |

- **The Passport contains no game rules or logic.** It records what Engines ask for and ignores repeats (the same Form or Stamp at the same journey and boarding pass).
- **Engines hold the rules** (`passport:` in an engine's YAML):
  - `forms`: id, title, prompt, stamp, stampTitle, when, and optionally media, questions, quiz, arrival. A Form without `when` is asked for only by the engine's script.
  - `stamps`: id, title, when. Since v0.6 not placed automatically: the person gets a pre-filled Form ("The journey shows: ... Did you do this?") and the Stamp exists only after their yes.
  - `badges`: id, title, summary, requires (Stamp ids).
  - `credentials`: id, title, badges (Badge ids; default: the engine's own badges), levels (level, title, badges needed).
  - `when`: event (flightDeparted, flightLanded, deliverableFiled, journeyArrived), optional flight (flight id) or step (boarding pass title, for Customs steps). Engines check the journey as it is now, so a rule fires on the first check after it becomes true.
  - A script may return `{ passport: { form: "<form id>" } }` or `{ passport: { stamp: "<id>", title: "<title>" } }`.
- Pipeline: Engine rule or script → PassportRequest → Passport Form (pop-up) → person verifies → Stamp → Engine awards Badges and Credential levels → Passport records them.
- **Verify an action** (v0.6): a person-initiated Form on each boarding pass and in the Passport. Pick a known action (an engine's form or stamp for that flight; counts toward badges) or Other (recorded with the time, counts toward nothing until an engine recognizes it); set when it happened (not in the future); optional note; optional link to a photo or video in the person's own cloud (Instagram, Google Photos, Amazon Photos) with its visibility, attached to the stamp.
- **One Passport and one Atlas per person, across all journeys** (v0.6). Each stamp records its journey and boarding pass.
- Use namespaced ids (`hcs.ah-session`, `pe.trust-signed`): Stamp, Badge and Credential ids are shared across engines.

## Delay rules (default Delay engine)

1. Past ETA + graceHours and not landed, closed or cancelled: the engine raises a Proposal to mark the flight delayed; the `delayRule` auto-approves it.
2. No update for staleContactDays: "No contact from aircraft."
3. Changing the ETA of a delayed flight, or clearing the delay, needs a reason and a cause (enforced by the Security engine, which may block).
4. Blame follows waitingOn, not the airline by default.
5. Every flight downstream on the dependsOn chain shows "Delayed by XX-nnn".

## Flight checks (default engine)

- Pre-flight: previous flights landed, their deliverables filed by the Captain, a Pilot assigned, an ETA set.
- In-flight: overdue waypoints.
- Landing: deliverable sent; Captain review pending.

## Handoff rule

A deliverable that changes firms or needs the Captain's approval is a new BoardingPass or a Customs step. Progress inside one firm is a Waypoint. When a deliverable is sent, the flights that depend on it wait on the Captain until she files it.

## Storage and privacy

- StorageGrants are read-only, folder-scoped, created only by GroundCrew after approval, expire when their boarding pass lands, and every grant and revocation is an Event.
- Agents the Captain points at her own storage (Dash or others) are her choice, outside Avalon.
- When a grant ends, the storage app may still share the folder: iOS can't close a share in Dropbox, Google Drive, OneDrive or iCloud. Avalon says so and keeps it in the Inbox until the Captain confirms they removed it (build 41).
- Snapshots sent to providers are built from a list of allowed fields (`BoardingPass.shared` for their own legs, `BoardingPass.outline` for the rest), so a new field stays private until it is added there. They never include the Lounge, authority requests and their notes, member contacts, where a document is filed, other firms' names or ids, or grants. They carry one key for replying to that file.
- The Passport and the media its Manifest links to never leave the device through Jet-Stream.
- Business cards of hubs, airports and airlines may appear in YAML and snapshots. Passenger and member contact details never do.
- Address book: Avalon reads Contacts only to find a match for a business card (with the person's permission), and adds a card only through Apple's own New Contact screen where the person taps Save. Nothing from Contacts is sent anywhere. Other airlines' flights show code, status and ETA only, never titles.

## Actions (GroundCrew catalog)

notify, addCalendarEvent, updateEta, remindCustoms, verifyDeliverable, shareFolderLink, revokeFolderLink, issueCredential, revokeCredential. Only approved actions run, re-running one is harmless, and access actions can only come from a Captain or Co-Captain.

## Manifest (`.avj`)

YAML file traded by Messages, email or AirDrop. `snapshot` goes from the tower to a credential holder, filtered by that credential. `proposal` comes back carrying the credential id and the file's own reply key; the tower takes identity from the credential, not from the file. A key works for replies to that one file, for 30 days, and stops when the access ends. The same reply is accepted once. The checks run when a proposal arrives and again when it is approved; taking access away stops proposals still waiting. Files sent before build 41 can't be replied to: send a new one.

## Jet-Stream (transport)

Jet-Stream is a Supabase project that carries YAML packages between Avalon apps. It is a plain transport, not a routing or permission layer.

- Every account is just a user. There are no crew or client roles on the server.
- The sending app decides who receives a package (from the boarding pass, or the members of the Lounge) and sends one copy per recipient in a single request.
- The server guarantees only the envelope: the sender cannot be faked, only the addressee (and sender) can read a package, the YAML cannot change after sending, and the server records a SHA-256 of each package.
- The `messages` table is the queue. Each device asks for what it hasn't dealt with (`jetstream_waiting`) and writes a receipt per message (`message_receipts`), so an iPhone and an iPad on one account both get everything (build 43). A package becomes `applied`, which the sender sees as delivered, only after a device accepted it and saved it. A package the app ignored stays `sent`. The server sets the time and the first status; a sender can't.
- Every package carries its own number inside the seal, so a copy of it does nothing (build 43).
- Every app runs an update check once a minute while open; the Lounge checks every few seconds while it is on screen. Realtime and push are not used.
- Packages of a kind an app does not know are left `sent` for a newer build.
- Accounts are set up on first launch: name, unique @username, email, password and an optional photo. The session is kept in the device Keychain. The photo stays on the device and is never sent through Jet-Stream.
- **Pictures next to names (build 42).** Every name in the iPhone and iPad app has one: your own photo; a firm's photo from the person's Contacts (if allowed) or the https link on its business card; otherwise initials in the person's color, or a chip for an AI agent. Nothing is sent to find a picture.
- **Named Lounges (build 37).** A Lounge has a name, an optional journey, one Captain (whoever opened it) and a member list. A message goes to that Lounge's joined members and nobody else.
  - **Getting in.** Only the Captain and Co-Captains invite, by exact @username (no browsable directory); only the Captain names a Co-Captain. Inviting needs the verified-human check, and so does accepting. Members can suggest someone.
  - **Before accepting** the person's device gets only the invitation: who asks, which Lounge, as what, and how many people are in it (build 42). The member list comes after they join. They can join, decline or block. At most three open invitations from one sender.
  - **Who someone is.** The account id comes from the sealed envelope. The app looks up the claimed @username: the name shown is the one on that account, and an invitation whose @username belongs to another account is dropped. Everyone else shows as "Unconfirmed person", in the conversation too, until their account is checked (build 42).
  - **Each device decides** (`LoungeBook`): packages from anyone who isn't a joined member do nothing, a member can't invite or remove, a Co-Captain can't outrank the Captain, and an old list can't bring back someone who was removed or left. Every invitation has its own id; once it has ended, only a new invitation lets the person in again (build 42).
  - **Joined means their own device said so (build 42).** The Captain's list says who is in the Lounge, but someone counts as joined only after a package from their own device. Newcomers and members introduce themselves to each other automatically; messages sent in between are delivered once the person's device has confirmed.
  - **Nothing is lost offline (build 42).** Removals, lists and introductions that couldn't be sent are kept (`LoungeNotice`) and tried again on every check.
  - Removing someone or leaving needs no confirmation. When the Captain leaves, the Lounge closes and becomes read only. New members don't see earlier messages.
  - Package kinds: `lounge`, `loungeInvite`, `loungeRoster`, `loungeJoin`, `loungeDecline`, `loungeLeave`, `loungeRemove`, `loungeSuggest`.
- **Crew Bay (build 47).** A second kind of room, opened by a Lounge's Captain for its crew. Same invitations and sealing as a Lounge, but each person gets a duty: Crew, Pilot, Co-Pilot, Co-Captain, Captain or Brigadier. Passengers and observers of that Lounge can't be in it, and nothing written in one room reaches the other.
  - **The call button.** A passenger's call goes to Crew Bay, not to the Captain first. Ladder: Crew, Pilot and Co-Pilot, Co-Captain, Captain; one hour each; a step nobody holds is skipped. Anyone in Crew Bay may answer early. After the last hour everyone can still answer. An urgent call asks every step at once.
  - **No server clock.** The call reaches every crew device at once with the time it was made, and each device works out whose turn it is. A device that has the call reminds its person when their turn comes. Without push notifications, crew whose Avalon was closed when the call was made see it when they next open it.
  - **The Captain's list (`CallBoard`)** says who answers and who may call, and is sent again when either room changes. Crew devices ignore calls from anyone not on it. Passengers get the names and duties of the crew, never the room.
  - **Set replies.** The crew answers with one of three phrases, so nothing from Crew Bay reaches a passenger unapproved until Customs exists.
  - **Missed calls.** An hour that passes unanswered counts for each person on that step. Crew Bay's people list shows a tier (New until three calls), never a number. This is per person on this device; it isn't part of an airline's trust yet.
  - **The Brigadier** isn't on the ladder. He can answer, or take over a call someone else has, with a reason the crew sees.
  - Package kinds: `callBoard`, `crewCall`, `crewAnswer`, `crewCancel`. Builds before 47 leave them waiting.
- Lounge messages are stored on each device; airlines never receive them. End-to-end encrypted since build 36 (below).
- **Sealed packages (build 36).** Each device makes its own key pair and publishes only the public half (`device_keys`). A package is sealed on the sender's device, once per recipient device (HPKE, Curve25519, authenticated by the sender's device key), and tied to both accounts. The database refuses anything that isn't sealed.
- **What the server still sees:** account email, display name and @username (needed to sign in and be found), who sends to whom, when, and a rough size. Never the text, the thread or its title.
- **Security codes.** People shows a 12-digit code per person. Two people who read each other the same code know nobody swapped a key on the server. A new device gets nothing until the person allows it, after comparing codes (`DeviceTrust`, build 43); messages keep going to the devices already known. Messages from it wait too. The devices someone has when you first meet them are accepted. "Your devices" lists your own and removes a lost one.
- **Switching accounts (build 43).** Anything still on its way when someone signs out is dropped, so it can't land in the next account.
- **Storage (build 43).** A device key is replaced only when it is really gone. A saved file that can't be read is copied aside before anything replaces it, and one that is locked is left alone (`SavedFile`).
- A new device can't open messages sealed before it signed in. The database changes are `spec/supabase/build-36-device-keys.sql` and `build-43-device-receipts.sql`.
- Enterprise may later move roles, fan-out (one package to many) and persistence to the server.

## Flight widget (web, build 45)

`web/flight-widget/` shows an Airport's upcoming flights on any website. It reads a **flight list** (`avalon-flights/1`, JSON), which is separate from the hub file: a hub file's Flight is the service, and a flight list entry is one public offering of it, with a date, place, price, seats, picture, video and booking link. Entries without a date can start any time.

- A flight list is public. It never holds Passengers, contacts, journeys or anything from Jet-Stream. A private address is written as "address after booking".
- Pictures and videos are https links. The widget draws a default picture when there is none.
- **The board (build 50).** On time, Delayed, Boarding, Under way or Cancelled, worked out from the times (`start`, `delayedTo`, `boardingMinutes`) by the same rules in the app and the widget, so it is right without anyone updating it. A delay keeps the planned time beside the new one. "Boards in 3 days 4 hours" counts down. `seats` and `seatsLeft` show as a bar that empties.
- **Every flight of the airport** can go on the list at once, including flights built in the Flight Builder and approved. Each stays private until published.
- **One website may differ.** The code can carry changes on top of the list (`avalon-flight-changes/1`): wording, price text, pictures, links, or leaving a flight out. Dates, delays, seats and cancellations always come from the airport.
- The widget reads the list again every two minutes while someone is looking. If it can't, it says since when it isn't updated.
- **Demo** (`demo="on"`): a fast clock and simulated seats, always labelled, so it can't pass for real availability.
- The widget only reads. It has no key, sets no cookie and reports nothing.
- **Publishing (builds 48 and 51).** The app keeps a draft per airport on the device. Publishing needs the verified-human check, which covers every word of the list and its address. The list is one JSON file with a random address in a public Supabase bucket (`flight-lists`), apart from Jet-Stream. Anyone with the address can read it; nobody can browse for others.
- **The server's three checks (build 51)**, made in the database, not only in the app (`spec/supabase/build-51-flight-lists.sql`, `supabase/functions/flights`):
  1. **Right to publish.** An airport asks under its name, and an operator approves, refuses or stops it. A new name needs a new approval. Stopping an airport takes its list off the web. Operators are added on the server by hand.
  2. **Public or private.** Every flight carries `visibility`. Private flights never leave the device, and the server refuses a list with a flight that isn't marked public.
  3. **Seats.** The airport gives a number. A paid ticket or website payment through its connected Stripe takes a seat; a full refund gives it back. Sending the same number again keeps counting; a new number starts again. Only the server writes the public file, so no app can overwrite the count. Two sales of the last seat can still both go through at Stripe: the airport is told, and can prevent it with Stripe's own limit on a payment link.
- Every airport works the same way. A hub file may hold the address (`flightList` on an Airport), and then everyone with that file sees Upcoming flights in the app.

## Payments (build 49)

Every airport brings its own Stripe account. HCS is set up the same way as any other firm. Avalon has no Stripe key, takes no cut and never touches the money.

- **Paying:** a payment link made in Stripe (`buy.stripe.com/...`) goes in an offering's booking link. That works on websites and in the app with nothing connected.
- **Tickets:** when the airport also connects Stripe's notices, a buyer in the app gets a ticket in the Passport tab. The ticket is a random code on the buyer's device. Stripe gets only its SHA-256 fingerprint and which flight it is for (`client_reference_id`), and the server learns only "this fingerprint was paid". Website payments carry the flight alone.
- **Kept on the server** (`private.payments`): the ticket's fingerprint, the payment's fingerprint (to match a refund), paid or refunded, test or live, and when. Name, email, amount and card details arrive in Stripe's notice and are dropped, never stored or logged.
- **The signing secret** (`whsec_...`) checks that a notice is really from Stripe. It is encrypted in Supabase Vault; no app or account can read it back. It can't move money or read a Stripe account.
- **Only a full refund** ends a ticket. A repeated notice changes nothing.
- **Known limits:** a ticket isn't matched to the exact price, so for expensive flights compare with Stripe before letting someone in. People who pay on a website get Stripe's receipt, not an Avalon ticket. Deleting the app deletes its tickets.
- Server parts: `spec/supabase/build-51-payments.sql` and `supabase/functions/stripe-webhook` (deployed with `verify_jwt` off, because Stripe signs its notices instead of signing in).
- **Apple's rules:** selling digital courses inside an iPhone app may need Apple's own in-app purchase. Settle that before selling courses this way; in-person events and coaching sessions are different.

## MVP limits

- **Many journeys per device** (v0.6): one FlightTower per journey (own boarding passes, crew, credentials, event log, Lounge thread), saved one file per journey. The Journey tab swipes across journeys; the Tower tab follows the selected journey. A .avj reply goes to the journey it names.
- One active BoardingPass per Journey at a time (dependsOn kept for later parallel flights).
- One Hub per Journey; mixing Hubs comes later.
- Folder shares: the iOS Files connector cannot create provider share links, so the Captain is asked to share the folder in her storage app; the grant is still recorded, expires and is logged.
