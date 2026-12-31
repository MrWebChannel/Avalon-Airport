# Changelog

One entry per build, newest first. The build number matches `AvalonVersion.build` and the splash screen.

## Build 51 · 2026-12-30 · Claude

The server checks three things before a website sees a flight.
- **May this airport publish?** An airport asks, and an operator approves it by name (drag, then Face ID). Stopping an airport takes its list off the web. HCS asks like everyone else.
- **Is the flight public?** Each flight has a Public switch. Private ones never leave the device, and the server refuses a list with a flight that isn't marked public.
- **How many seats are left?** A paid ticket takes a seat off the board, in the app and on websites. A full refund gives it back. If more are sold than there were, the airport is told.
- Only the server writes the public list now, so nobody can publish around these checks.
- **Database files changed:** `build-51-flight-lists.sql` and `build-51-payments.sql` replace the build 48 and 49 ones, which were never applied. There are two server functions: `flights` and `stripe-webhook`. All need the owner's yes.
- Core 0.28.0, schema 0.20.
- **Test (after the server change):** ask to publish, approve it as the operator, publish, and see the board. Mark a flight private and publish again: it is gone from the website.

## Build 50 · 2026-12-30 · Claude

A real airport board, in the app and on websites.
- **On time, Delayed, Boarding, Under way, Cancelled,** worked out from the times. A delay shows the new time and the old one.
- **"Boards in 3 days 4 hours"** counts down, by the second in the last hour on websites.
- **Seats left** show as a bar that empties.
- **All of an airport's flights** go on its list with one tap, including flights built in the Flight Builder.
- **On the day:** swipe a flight to mark it 30 minutes late, on time again or cancelled, then publish.
- **Widget page:** choose "Avalon" and every website follows the app. Change wording, pictures or links for one website, or leave a flight out. Times and cancellations always come from Avalon. Each new part has its own switch.
- **Play demo** on that page runs a day in about a minute, always labelled as a demo.
- Tickets in the Passport follow a delay or cancellation.
- Not yet: seats counted from bookings. Still needs the build 48 database change to publish.
- Core 0.27.0, schema 0.19.
- **Test:** open the widget page and press Play demo. In the app: add all flights, give one a date, delay it by swiping, and look at Upcoming flights after publishing.

## Build 49 · 2026-12-30 · Claude

A standard way to take payments with Stripe. Nothing to set up until you want it.
- **Each airport uses its own Stripe.** HCS is set up like any other firm. There is no Stripe key in Avalon, and the money never passes through it.
- **"Payments with Stripe"** (Hub, an airport, Flights on your website) walks through it: a payment link per flight, a webhook address to copy, and the signing secret to paste.
- **Tickets in the Passport.** Buying opens Stripe's page. The ticket turns to Paid when Stripe confirms it, and to Refunded after a full refund. Practice payments are marked.
- **Private:** Stripe and the server get only the ticket's fingerprint. Names, emails, amounts and cards are never kept.
- **Needs, with the owner's yes:** `spec/supabase/build-49-payments.sql` and the function `supabase/functions/stripe-webhook`. Until then everything else works, and connecting says payments aren't switched on.
- Not yet: Apple Wallet, checking tickets at the door, seats that count down, receipts for people who pay on a website.
- Core 0.26.0, schema 0.18. New check on GitHub: `payments`.
- **Test without Stripe:** put any booking link on a flight. **With Stripe in test mode:** connect, publish, buy with Stripe's test card, and watch the ticket turn to Paid.

## Build 48 · 2026-12-30 · Claude

Publish flights from the app to your websites.
- **Hub, an airport, "Flights on your website":** add flights with a date, place, price, seats, video, picture and booking link. Start from a flight in the hub or write a new one.
- **You confirm the exact list** (drag, then Face ID) before it goes out. Websites with the widget update by themselves within a few minutes.
- **The code for your website** is on the same screen.
- **"Upcoming flights"** on every airport shows its public list inside Avalon. The address can be in the hub file (`flightList`) or typed in.
- Works the same for every airport and firm. Only the account that published a list can change it.
- **Needs a database change first:** `spec/supabase/build-48-flight-lists.sql`, with the owner's yes. Until then Publish says it isn't switched on; everything else works.
- Core 0.25.0, schema 0.17.
- **Test:** add a flight, publish, copy the code into a web page. Change the price, publish again, and reload the page after a few minutes.

## Build 47 · 2026-12-30 · Claude

Crew Bay and the call button.
- **Crew Bay:** a room for the crew of one Lounge. Its Captain opens it and gives each person a place: Crew, Pilot, Co-Pilot, Co-Captain or Brigadier. Passengers can't be in it and never see it.
- **Call the crew:** a passenger taps the button in the Lounge. Crew is asked first, then the pilots, the Co-Captain and the Captain, one hour each. Missing roles are skipped. Urgent asks everyone at once.
- **Answering:** three set replies. The passenger sees who answered; the first answer stands.
- **The Brigadier** can take over a call at any time, with a reason the crew sees.
- **Missed calls count.** Crew Bay's people list shows how each person does with calls, as a tier.
- No database change. **Everyone involved needs this build.**
- Not yet: Customs (moving something between the rooms with approval), off-duty times, and notifications while Avalon is closed (needs the paid Apple Developer account).
- Core 0.24.0, schema 0.16.
- **Test:** with two accounts, open a Lounge as one, invite the other as Passenger, then open its Crew Bay. The passenger's Lounge shows "Call the crew". Call, and answer from Crew Bay. With a third account as Crew, the call goes there first.

## Build 46 · 2026-12-30 · Claude

Flight widget's adjusting page. Nothing changes inside the app except the build number.
- **"Every button says" changes every button.** Two sample flights had their own text, which overrode it.
- Each flight has its own **Button** box under "Your flights", for when one should differ. The page names the flights that do.
- The page says that the departure board shows no pictures.
- **Test:** type new button text and try all three layouts.

## Build 45 · 2026-12-30 · Claude

A flight widget for websites. Nothing changes inside the app except the build number.
- **`web/flight-widget/`**: shows an Airport's upcoming flights on any website. Past flights leave by themselves.
- **Adjustable:** layout (cards, list, departure board), size, picture shape, font, text size, colors, corners, heading, button. `index.html` there is a page to set these with a live preview, edit the flights and copy the code.
- **Interactive:** a pop-up with a video (YouTube, Vimeo or a video file) and the details; an optional airline filter; a booking button.
- **Safe on other people's sites:** text is never run as code, only https links work, no cookies, and nothing is sent to Avalon. A video site is contacted only when a visitor opens that pop-up.
- **Not yet:** the app does not publish flights. The flight list is written on the adjusting page or by hand until "Publish flights" is built (P-07).
- New check on GitHub: `widget`.
- **Test:** open the adjusting page, pick a style, open a flight's video, change a flight, then copy the code into a web page.

## Build 44 · 2026-12-29 · Claude

Honest completion, stamps and scores. Codex findings 14, 15, 22 and 36.
- **A journey arrives only when what it promised is there.** Each promised item is a filed document, or you mark it done, or you waive it with a reason. Open approvals count too. When every leg has landed, the Inbox lists what is left.
- **Every stamp says what stands behind it:** reported by you, confirmed when asked, quiz passed, arrival noticed, or approved by a Captain or Co-Captain.
- **Approvals, quizzes and arrivals can't be self-reported.** Granting a request now places its stamp. If your phone didn't notice you arrive, you can still say so; that stamp is marked as your own report and earns no badge.
- **Trust scores leave out what isn't the provider's doing:** a Captain's cancellation, legs still ahead, and "no time or money" rejections.
- The demo's approval is no longer dated in the future.
- Core 0.23.0, schema 0.15. Journeys that already arrived stay arrived.
- **Test:** land every leg of a journey. It stays open, and the Inbox shows what is left. Open a leg, mark one item done and waive another. After the last one the journey arrives.

## Build 43 · 2026-12-29 · Claude

Accounts, devices and delivery. Codex findings 3, 7, 8, 9, 10 and 19.
- **Needs a database change first:** `spec/supabase/build-43-device-receipts.sql`, with the owner's yes. Without it this build can't receive messages. Builds 36 to 42 keep working after it.
- **A contact's new device gets nothing until you allow it.** The Lounge's people list shows it with a security code to compare. Messages keep going to the devices you know.
- **Your devices** (Lounges, bottom) lists where your account is signed in. Remove a lost phone there.
- **iPhone and iPad on one account both get every message.**
- **"Delivered" means accepted and saved** on their device. A copied or replayed message does nothing.
- **Signing out drops whatever was still on its way,** so nothing lands in the next account's conversation.
- **Files and keys are handled carefully:** a file that can't be read is copied aside, never overwritten; a locked one is left alone; old conversations move only to the account that wrote them; a device key is replaced only when it is really gone.
- The server, not the sender, sets a message's time and first status.
- Core 0.22.0, schema 0.14.
- **Test:** sign in to one account on two devices and send it a message from another account: both get it. Then sign in that other account on a new device: the first account sees "New device, not allowed yet" in the people list.

## Build 42 · 2026-12-29 · Claude

Lounge membership, and a picture next to every name. Codex findings 2, 4, 5, 6, 31, 32 and 34.
- **An invitation holds only the invitation:** who asks, for which Lounge, as what, and how many people are in it. The member list arrives after joining.
- **Someone who left stays out.** An old member list can't bring them back; only a new invitation can. A removal made offline is sent to the others as soon as you're online.
- **"Joined" means their own device said so,** not only the Captain's list. Members and newcomers introduce themselves automatically, and messages sent in between follow.
- **No unchecked names.** Until an account is checked it shows "Unconfirmed person", with the warning beside the message too.
- Joining confirms the exact invitation and role. If the invitation changes while you confirm, Avalon refuses.
- **Your text stays in the box until it is sent.** If one person couldn't get it, the message says who.
- Finding someone by @username ignores an answer for text you have since changed.
- VoiceOver reads the @username, role, warnings, time and delivery of a message.
- **Pictures next to names:** your own photo; a firm's photo from your Contacts (if you allow it) or its business card; otherwise initials, or a chip for an AI agent. Nothing is sent to find one.
- Core 0.21.0, schema 0.13. **Everyone in a Lounge needs this build** for introductions to work.
- **Test:** with three accounts, invite two people, one after the other. Before the second accepts, the invitation shows a number and no other names. After they accept, all three see each other and can talk.

## Build 41 · 2026-12-29 · Claude

What providers receive, and what they may still change. First of the fixes from the Codex review of build 40 (findings 1, 11, 12, 13, 20 and 21).
- **The file you send a provider holds only what it should.** It is now built from a list of allowed fields. Another firm's leg shows its code, status and ETA; before, it could also carry private approval notes and ids that gave the leg away. Your folder paths and approval notes stay out of every file.
- **Each file has its own reply key,** good for 30 days. The same reply is accepted once, and keys no longer appear in the history. **Files sent before this build can't be replied to; send a new one.**
- **Ending a shared folder is honest.** iPhone can't stop a share in Dropbox, Google Drive, OneDrive or iCloud, so the Inbox lists the folder under "Remove in your storage app" until you tap "I removed it".
- **Approving checks again.** If the provider lost access, or the flight rules no longer allow the change, Approve refuses and says why. Taking access away stops what they had waiting.
- A blocked update no longer counts as recent contact.
- An approval request can't be answered after its deadline, even if Avalon stayed open. The label now says "Captain or Co-Captain".
- Core 0.20.0, schema 0.12.
- **Test:** open a leg with crew, tap Send .avj and look at the file: other legs show only code, status and ETA. Then share a folder with a provider (Tower, Settings, Credentials, Actions), choose Revoke, and find the folder in the Inbox.

## Build 40 · 2026-12-29 · Claude

Documentation only; the app behaves exactly as in build 39.
- **Every Swift file says what it does**, in plain language, at the top: what it's for, which domain objects it holds and which interactions it carries out. Every type, and every function other files can call, has a one-line description.
- **Interaction map** (`spec/interaction-map.md`), brought up from build 29: 38 interactions, each with a number that never changes, who does it, what happens and the rule that protects it. The same number is in the code on the function that does it.
- **Domain map** (`spec/domain-map.md`), brought up from build 29: every box is named like its Swift type.
- **Code map** (`spec/code-map.md`), made from the code: from an interaction to the function, from a domain object to the file, and from a file to the maps.
- **They can't drift apart unnoticed:** `scripts/maps.py` compares them, and GitHub runs it on every pull request (new `maps` check). AGENTS.md tells every AI to keep them in step.
- `core` and `schema` unchanged: only comments and the build number changed in Swift.
- **Test:** open `spec/interaction-map.md` on GitHub, pick a number such as I-07, and search for it in Xcode (Shift-Command-F). It leads to `addCrew`.

## Build 39 · 2026-12-28 · Claude

The HCS file in its new shape.
- **HCS is now an airport, not four hubs.** Hub: Business Transformation. Airport: HCS, with Dr. K as Brigadier. Airlines: Sales Transformation (Anti-Hustle), Leadership Transformation (Lighthouse Leadership) and Human Transformation (Moonshot-Missions).
- **A firm can take over an airline by changing one field.** With the firm filled in, "Sales Transformation" shows as "Firm-Sales Transformation" everywhere; its flights stay the same.
- **Each flight is delivered in three waypoints:** Hyper-Learning course, live session, 1-1 coaching. The airport screen lists them.
- Journeys to start: Learn Anti-Hustle, Lighthouse Leadership, Moonshot-Missions, and Business Transformation Sprint, which crosses two airlines.
- The Passport's debrief Form now follows Anti-Hustle; the engine file is version 1.1.
- The other thirteen books, the Udemy and LinkedIn Learning flights, and the Profit off Dysfunction diagnostic are no longer in the app. The books are listed in the spec until they have a flight.
- Journeys already started keep their old flights. Flights you approved from the Flight Builder move into the new airport.
- Core 0.19.0, schema 0.11. The app replaces the old HCS file by itself on first launch.
- **Test:** Hub → HCS → Business Transformation → HCS. Check the Brigadier, the three airlines and their flights. Start "Business Transformation Sprint": legs from Sales Transformation and Leadership Transformation with your decision between them.

## Build 38 · 2026-12-28 · Claude

- **Open a Lounge:** the journey is picked first, and the Lounge takes its name. Before, the name stayed on the first journey while the menu showed another, so a "Protected Estate" Lounge could belong to "Explore SoCal". You can still type a name of your own.
- **Test:** Lounge → Open a Lounge → pick another journey: the name changes with it. Type a name, pick another journey: your name stays.

## Build 37 · 2026-12-28 · Claude

Named Lounges with invitations, from the owner's first live Lounge test.
- **Every Lounge has a name, an optional journey, a Captain and a member list.** Messages go only to that Lounge's members. Before this, every message went to everyone you had added.
- **Nobody gets in, or adds you, without a yes.** The Captain or a Co-Captain invites by @username and confirms with Face ID, Touch ID or passcode. The person invited sees who is asking and for which Lounge, and confirms the same way to join, or declines or blocks. Until then nothing else from them is shown. Before this, anyone who knew your @username could write to you.
- **Names can't be faked.** The name shown is the one on the account behind the @username. An invitation that uses someone else's @username is dropped.
- **You can see who is talking:** initials in the person's own color, name, @username and role on every message, "You" on yours, and lines when someone is invited, joins, leaves or is removed.
- Members can suggest someone; the Captain sees it under People. The Captain can remove people and close the Lounge.
- Each account on a device keeps its own Lounges. Messages from earlier builds move to "Earlier messages", read only. Everyone needs to be invited again.
- Fixed: the simulator hint names the right menu and mentions Touch ID; the clock at the top left of the Lounge moved to "Last checked"; the @username could disappear after an hour; two Xcode warnings; Xcode's Package.resolved no longer shows up as a change.
- Core 0.18.0, schema 0.10. New `LoungeBook` (LoungeRooms.swift); tests in `LoungeRoomTests`. No database change.
- **Test:** run build 37 on two simulators, each signed in to its own account. On one: Lounge → Open a Lounge → People → Invite someone → the other's @username → Invite, and confirm. On the other: Lounge shows the invitation → Join, and confirm. Send a message each way. Then try Decline, Block, Remove and Close.
- Both devices need build 37. A build 36 device shows an error for these messages.

## Build 36 · 2026-12-26 · Claude

Safety 3 of 3: Jet-Stream encryption.
- **Lounge messages are sealed on the sender's device and only the recipient's devices can open them.** Supabase stores scrambled text: no message, thread name or sender name. There is no key on the server to hand over or leak.
- Each device has its own key, kept in its Keychain. Only the public half is published.
- The database refuses anything that isn't sealed, and signed-in accounts can no longer read other people's profiles.
- People shows a security code for each person and for you. If two people read each other matching codes, nobody swapped a key. A person's new device is pointed out.
- **Needs a database change first:** run `spec/supabase/build-36-device-keys.sql` on the Jet-Stream project when this is merged. Until then the Lounge can't send, and after it older builds can't.
- Still visible to the server: account email, name and @username, who messages whom, when, and a rough size.
- Core 0.17.0. New `JetStreamSeal`; tests in `SealTests`.
- **Test (after the database change):** sign in on two simulators with two accounts, add each other, send both ways. In Supabase, open the `messages` table: `yaml_body` starts with `sealed: 1` and nothing in it is readable. Compare the security codes in People.

## Build 35 · 2026-12-26 · Claude

Safety 2 of 3: the verified human. Drag for attention, Face ID for security.
- These now need a person, not only a tap: installing an engine, adding a hub file, approving a built flight, adding crew, sharing a folder or issuing a key (including from the Inbox), and changing auto-approve rules.
- The person drags the item onto a seal, then confirms with Face ID, Touch ID or the device passcode. That unlocks a key in the phone's Secure Enclave, which signs that exact item. "Confirm without dragging" is there for anyone who can't drag.
- **The tower checks the signature itself**, so code or an AI agent that skips the screen is refused. Each yes works once, for one item, for two minutes, and is written to the event log.
- Everyday steps (status, ETA, filing, approving routine proposals) are unchanged. Removing someone's access never waits.
- Schema 0.9 (new event `human_verified`), Core 0.16.0. New `HumanGate`, `App/HumanCheck.swift`, tests in `HumanGateTests`; Face ID wording in `Info.plist`.
- **Test:** in the simulator turn on Features → Face ID → Enrolled, then open a leg → Add crew → Add. Drag the card onto the seal, then Features → Face ID → Matching Face: the crew member appears. Repeat with Non-matching Face or Cancel: nothing changes. Tower → Settings → Event log shows `human_verified`.

## Build 34 · 2026-12-26 · Claude

Safety 1 of 3: the engine lock.
- **Only engine code that ships with Avalon runs.** An engine's signature is just a fingerprint of its own script, so anyone (or any AI agent) could make a valid one. Any other engine that contains code is now refused, whichever way it arrives: an engine file, inside a hub file, or in a journey saved earlier. A hub file carrying such an engine is refused as a whole, with the reason.
- **Rules-only engines still work**: Forms, stamps, badges, and everything the Flight Builder makes.
- **Time limit.** An engine script gets 2 seconds. One that runs longer is stopped, so it can't freeze the app, and isn't run again until Avalon restarts.
- Tower → Settings → Engines lists any engine that was refused or stopped, and why.
- Core 0.15.0. New `EngineTrust`; tests in `EngineLockTests`. Spec and AGENTS.md updated.
- **Test:** Tower → Settings → Engines → Import engine file: `samples/engines/hcs-accelerator-passport.yaml` still installs. Copy that file, change a word inside `script`, import it: refused. In the Flight Builder, build and approve a flight, start it: its Forms still appear.

## Build 33 · 2026-12-23 · Claude

- **Tank: your own budget, display only.** Journeys → Altitude now has a Tank dial under Fuel, Airspeed and Tachometer: set a budget for the journey and what you've spent on each leg, and the dial shows what's left (E to F, red when low). Tap it to edit; "Remove Tank" deletes it. Avalon doesn't pay anyone, give financial advice or share it: the numbers stay in a file on this device (protected), never in YAML, Jet-Stream, the Watch or widgets.
- **Widgets (iPhone and iPad).** A new widget extension, AvalonWidgets, embedded in the app: **Next leg** (the most urgent next leg and who's holding it; Home Screen small and medium, Lock Screen rectangular and inline) and **Your moves** (what's waiting on you and Forms to sign; small, medium, Lock Screen circular and rectangular). Instrument colors, always dark.
- **Data:** the app writes the same snapshot the Watch uses to the App Group `group.studio.hcs.avalon` and refreshes the widgets after every change. **The App Group needs your Apple developer account**, so it isn't turned on yet: until then the widgets show the sample journeys, marked "Sample". Turning it on later is two checkboxes (App Groups on the Avalon and AvalonWidgets targets) and nothing else in code.
- Project: new target AvalonWidgets (bundle `studio.hcs.avalon.widgets`, iOS 17), its Info.plist and shared scheme; the app embeds it. This build edits `project.pbxproj` for the new target.
- Visuals: `DialKind.tank`. Test added for the snapshot round trip. Spec updated (Tank no longer deferred; Widgets).
- **Test:** Journeys → Altitude → Add Tank, enter a budget and some spent amounts, Save. Then long-press the Home Screen → + → Avalon to add the widgets.

## Build 32 · 2026-12-23 · Claude

- **Trust Engine.** Each provider (airline) gets a standing per hub, as a tier, never a number, always with the flight count: **New** (blue, fewer than 3 completed flights: neutral, not a judgment), **Training** (brown), **Fine** (bronze), **Good** (silver), **Great** (gold).
- Four components, each a tier too: **Credibility** (completed and Stamp-verified legs, experience; "unclear purpose" rejections count against), **Reliability** (on-time landings, completion, authority granted vs rejected), **Intimacy** (journeys and Captains served), **Self-Orientation** ("no interest" rejections and abandonment; Great means their actions serve the outcome).
- **Abandonment** (a leg cancelled by its crew) follows your grace rules: in a provider's first 90 days, 5 a month don't count (no pool); counted over a rolling 12 months.
- **Where:** Hub → **Provider trust** (by hub, with the four components), and a badge next to the airline on leg cards ("Fine · 4 flights").
- It only knows this device's journeys for now, so the demo's providers mostly show New; the record grows as journeys complete, and later with co-signed flight summaries through Jet-Stream.
- Model: `TrustTier`, `TrustProfile`; Engine: `TrustEngine`. Tests added. Spec updated.
- **Test:** Hub → Provider trust; then Journeys → Route and open a leg card to see the badge.

## Build 31 · 2026-12-23 · Claude

- **Authority requests, in code.** States: **Initiated** (started, not yet sent), **Requested** (sent, waiting for a human, with a deadline), **Granted**, **Rejected** (with one of the three reasons and an optional note), **Expired** (nobody answered by the deadline).
- **Who does what:** anyone may start and send a request, a person or an agent; only a Captain or Co-Captain grants or rejects; the Tower expires unanswered requests on its regular check. Every step is recorded in the journey's event log.
- **Tower → Inbox** now opens with "Authority waiting for you" (Grant, or Reject with a reason and note), "Initiated, not sent" (Send for an answer, Discard), and the authority record. **Request authority** (key button) starts one on a leg: what needs a yes, the move it unlocks, who answers, and how many days to answer; keep it as initiated or send it now.
- **Built flights:** a Request authorization tile now raises an authority request on its leg when the flight departs, instead of a Passport Form.
- **Everywhere else:** a waiting request is the Captain's move on Orbit (inner ring) and shows on its leg card with Grant / Reject; it adds a hand to the leg's flight level; expired or expiring-within-a-day authority shows as fog; a new advisory, "Authority expiring", says who is waiting for your answer.
- **Demo:** Protected Estate has a request waiting ("Pay the county recording fee", expires within a day) and Heart Health Check a granted one. Tap Hub → Manage hubs → Load demo journeys to get them.
- Model: `AuthorityRequest`, `AuthorityState`, `MotionState`; `BoardingPass.authority`; `FormRule.authorizer` and `PassportRequest.authorizer`; `WaitingAction.authorityId`. Tests added. Spec updated (Authority and Trust).
- **Test:** Load demo journeys, then Tower → Inbox on Protected Estate: grant or reject the recording fee (try Reject: pick a reason). Start your own request with the key button, keep it as initiated, then send it.

## Build 30 · 2026-12-23 · Claude

- **Follow System.** The iPhone/iPad app now follows the system's light or dark appearance. Tower → Settings → **Appearance** offers Follow system (default), Dark or Light. Instruments stay dark either way, like a cockpit display: the Departures board, Route map, Altitude chart and dials, Orbit, leg cards and the Flight Builder. Apple TV and Apple Watch stay dark.
- **Adjustable advisory thresholds.** Tower → Settings → **Flight advisories**: "complex leg due within" (3 to 30 days, default 10), "outside party holding over" (1 to 21 days, default 5), "low fuel under" (10 to 60%, default 35), and Restore defaults. Saved on this device.
- **Rejection replies.** When a Captain rejects a built flight, they pick the reason, see what it means, add an optional note, and Avalon makes a reply file to send back the way the flight came. Approving makes a reply too. When the builder opens it, their draft shows **Rejected: <reason>** (or Approved) with the note, in the list and at the top of the builder; they fix it and send it again.
- `RejectionReason` moved into Model (authority requests will use it in build 31). New `FlightReply`; `FlightDraft` gains `reply` and the statuses approved and rejected. Tests added.
- Spec updated (Flight Builder replies, appearance, thresholds).
- **Test:** switch the simulator to light mode (Settings → Developer → Dark Appearance off, or Shift-Cmd-A in the Simulator) and look around; instruments should stay dark. Change a threshold and watch Altitude's advisories change. Build a flight, send it, open it as the Captain, reject it with a note, share the reply to Files, then open the reply file: the draft shows the rejection.

## Build 29 · 2026-12-09 · Claude

Documentation and versions only; no app behaviour changes.
- **Domain model v0.8** (`spec/domain-model.md`) brought in line with the code from builds 21 to 28: version history; quizzes graded by the Engine; course as journey shown by the demo; Orbit picture (tilted elliptical tracks, drift) and `WaitingAction` ids; Flight Builder tiles (names, Arrive), the deliverable rule, authorization and arrival Forms, `Flight.waypoints`; fog from missed arrivals and the briefing panels; Objects list now names Waypoint deliverables, FlightWaypoint, BusinessAddress, `expectedDeliverables`, JourneyStep deliverables, the Flight Builder and Watch types, and what the app derives (instruments, advisories); Passport fields for media, quizzes and arrivals.
- Versions: `core` 0.14.0 (AvalonKit changed in builds 17 to 28 without a bump) and `schema` 0.8 to match the domain model (AGENTS.md: schema changes with the data model). Every field added since 0.6 is optional, so 0.6 files still load; nothing compares schema versions when loading.
- Miro: domain model diagram v0.8, interaction map and Bot-Board updated.

## Build 28 · 2026-12-09 · Claude

Fixes for what showed on the iPad in build 27:
- **Orbit dots fell out of the picture** in a column below it. They're drawn in one layer the size of the Orbit again, inside their tracks.
- **Duplicate rows and dots** ("Trust Rewrite" twice, several B2s): waiting actions in different journeys shared an id (every journey has a "BP-2"), so one journey's row was drawn in another's place. Ids now include the journey. This was older than build 27, but the new Orbit made it obvious.
- **Stops map said "No provider addresses yet"** for journeys you'd already started: the app found the stored older copy of the hub first, which has no addresses, and stopped there. It now takes the address from whichever copy has one.
- Tests for both data fixes.

## Build 27 · 2026-12-09 · Claude

- **Stops: a map of the providers.** Under the list in portrait, beside it in landscape. Pins are numbered by leg and coloured by status (two legs at one firm share a pin, "1·4"); Arrive places show with their circle. Tap a pin to highlight its stop; tap the pin button on a stop to find it on the map.
- **Airlines can have a business address** (`address` in hub files: street, optional coordinates; missing coordinates are looked up on the device). The sample providers have fictional firms at Los Angeles addresses; journeys already started pick them up when the app opens.
- **Route: every leg as a stacked card.** Collapsed cards show status, who acts next (ring colour), a Form flag and an advisory flag; tap one to open it (waypoints, deliverables, Forms, its advisory). Landscape: map left, cards right.
- **Altitude: the briefing.** Under the chart and dials: up to three **flight advisories**, the **fog** list (always visible) and the **hands on each leg**. Advisories are fixed rules on complexity and dates, never AI: high flight level due within 10 days; slipped ETA and what moves with it; low fuel; an outside party holding more than 5 days; an arrival due today with no time set.
- **Orbit: broad tilted elliptical tracks** that fill the screen (also on Apple TV and Apple Watch). Dots sway along their track around their legs-to-land spot, faster and with a longer trail the longer they've waited. Reduce Motion keeps them still.
- Spec: new section "Journey views on iPad". Core unchanged, schema 0.6 (new fields optional).
- **Test:** iPad, portrait and landscape: Journeys → Stops (map), Route (stacked cards), Altitude (scroll to the advisories), Orbit (watch the outer ring's long waits sway).

## Build 26 · 2026-12-09 · Claude

- **Arrival checks (geofence).** A new **Arrive** tile (map pin) in the Flight Builder: enter the address, tap **Find on the map** (map preview with the circle), pick how close counts (200 m, 500 m or 1 km) and the **time window**: 30 minutes to 4 hours, in 30-minute steps, either side of the appointment. It delivers "Arrival verified".
- **On the journey:** the arrival Form doesn't pop up when the flight departs. On the leg card it shows the address and **Set appointment time**; the check is armed for that time ± the window (or all day on the due day if no time is set). Arriving within range inside the window sends a "You've arrived" notification and opens the Form; the person's yes is the Stamp. Location never stamps on its own, never leaves the phone, and no trail is kept.
- **Missed arrivals are fog:** still unconfirmed after the window closes, the leg's Altitude fog reads "Arrival not confirmed at <address>", and the leg card says so in red. It can still be confirmed late.
- Avalon now asks for location permission the first time an arrival check is armed (While Using, then Always so it works with the app closed).
- Spec: new section "Arrival checks". Core unchanged, schema 0.6 (new fields optional).
- **Test (simulator):** Flight Builder → new flight → waypoint → **Arrive** tile → address (e.g. Apple Park, 1 Apple Park Way, Cupertino) → Find on the map → Send to Captain → approve it (Hub → Review a flight a pilot sent) → start the journey from the Hub → mark its flight departed in the Tower. On the leg card tap **Set appointment time**. Then in the Simulator menu: **Features → Location → Custom Location** and enter the same coordinates; the notification and Form appear. Allow location when asked.

## Build 25 · 2026-12-08 · Claude

- **Naming settled:** a Journey is made of **legs** (one Flight each, one service from one airline; the dots on the Route map); a Flight is made of **waypoints**; each waypoint delivers something, so every leg delivers.
- **Route:** the card now reads "Leg 2 of 4", with Previous leg / Next leg arrows.
- **Leg cards show their waypoints:** when a leg's Flight has waypoints, its card groups what it delivers under each one ("Waypoint · Section 1: Foundations" → Section 1 watched), with that waypoint's Forms and Sign buttons beside its deliverables. A waypoint's diamond turns teal once everything in it has arrived.
- **Flights can list their waypoints** (`waypoints` in hub files, each with its deliverables). An approved built flight keeps the waypoints laid out in the Flight Builder, still as one leg. Hub files are rejected if a Flight's waypoint delivers nothing.
- **Samples:** the Anti-Hustle Udemy course (Section 1: Foundations, Section 2: Practice, Certificate) and the Anti-Hustle Persuasion Workshop (Intake, Coaching session, Wrap-up) now have waypoints. Journeys already started pick them up when the app opens.
- Spec: "Waypoints deliver" now opens with the naming. Core unchanged, schema 0.6 (new fields optional).
- **Test:** Journeys → Route → Learn Anti-Hustle: the first leg's card shows its three waypoints; step to the last leg (the workshop) for Intake, Coaching session, Wrap-up.

## Build 24 · 2026-12-08 · Claude

- **Every waypoint delivers something.** A waypoint marks a deliverable, not time passing, and every Flight Builder tile counts as one (questions and authorizations too).
- **Flight Builder enforces it:**
  - Drop or tap a new waypoint and the tray switches to deliverables only ("What does waypoint 2 deliver?"), with the waypoint pulsing until you add a tile. Cancel, tap another waypoint, or leave, and the empty waypoint is removed.
  - Removing a waypoint's last tile asks: **Swap it for another tile**, **Delete the waypoint**, or Keep it. Swiping away the last tile is disabled, and moving it to another waypoint is refused until there's a second one.
  - An empty waypoint shows red; **Send to Captain** stays off while one exists. The Captain's review shows "No deliverable" and won't approve such a flight.
  - A Request authorization tile now becomes a Form its authorizer answers.
- **Route: the waypoint card.** The empty lower third now holds a card for the selected waypoint: status, due date (and the original date if it slipped), who it waits on in its BTS3 ring colour, and **Delivers**: what the flight (or the Flight Builder) set for it, each marked Expected / Received / Filed, plus its Passport Forms with **Sign** (or Stamped). Tap a waypoint on the map to bring its card up; arrows and dots step through the rest; a gold edge means a Form is waiting on you. "Open this flight" goes to the full flight.
- **Samples follow the rule:** Explore SoCal outings deliver check-ins (the kayak also a signed waiver), the community sample's events deliver attendance check-ins, and every customs step delivers its decision ("Focus area chosen", "Care plan agreed", "Signed trust"...). Journeys you already started get their deliverables filled in from the hub when the app opens.
- Spec: new section "Waypoints deliver". Core unchanged, schema 0.6 (new fields optional).
- **Test:** Journeys → Route on Protected Estate and Learn Anti-Hustle; tap each waypoint and use the arrows. Flight Builder → New flight → tap Waypoint (watch the tray switch and the waypoint pulse) → Cancel waypoint; add one with a tile, then drag that tile to the tray.

## Build 23 · 2026-12-08 · Claude

- **The Apple Watch app.** Four pages; turn the Digital Crown to move between them:
  - **Next legs:** each journey's next flight with its status (Delayed, Holding, In flight...), date and who is holding it. Tap one for progress, legs to land, and everyone it is waiting on.
  - **Sign:** Forms waiting for your yes. A Form can play its video or audio right on the watch (a "played" Form unlocks only at the end), show a picture, and ask its question; then **Yes, done**. Forms whose link is a web page say "Sign this one on your iPhone".
  - **Orbit:** the BTS3 rings in miniature, with how many actions wait on each ring.
  - **Your actions:** Forms to sign, and everything waiting on you (Inner ring).
- For now the watch shows sample journeys and Forms, and keeps your yeses until it can hand them to the iPhone. Linking it to the iPhone app (Watch Connectivity) needs the watch app bundled inside the iPhone app; that comes once your Apple developer account is sorted, so you can test on real devices. Complications and the Smart Stack come with the Widgets target.
- New in Model: `WatchSnapshot` (what the iPhone will send) and `WatchSignature` (what the watch sends back), with tests.
- Core unchanged, schema 0.6.
- **Test:** pick the **AvalonWatch** scheme and an Apple Watch simulator, Run. Scroll with the Crown (or trackpad). On Sign, open "Session 1 done?", play the intro to the end, pick an answer, Yes, done. When all are signed, Reset demo Forms brings them back.

## Build 22 · 2026-12-08 · Claude

- **The Apple TV app**, read-only and driven by the Siri Remote (swipe to move, click to choose):
  - **Departures:** the full-screen board for every journey, held-up flights in red with who is holding them; it pages itself every 10 seconds like an airport screen, with the clock.
  - **Orbit (BTS3):** the three rings with every waiting action. Show All or tick the journeys you want; the bars and callout say which ring holds most of the waiting. Moving through the "Waiting now" list lights up that dot and shows who has to act.
  - **Journeys:** pick a journey card, then **Route** (the route map) or **Altitude** (complexity chart plus the Fuel, Airspeed and Tachometer dials). The fog causes are listed beside the chart, since there is nothing to tap on a TV.
  - **About:** hubs, the build badge, and Reload demo journeys.
  - Shows the five demo journeys until sync from the iPhone/iPad exists.
- Under the hood: a new `Shared/` folder used by both the iPhone/iPad and TV apps (route legs, departure rows, Orbit dots, instruments), and the TV app now links Engine. No change to how the iPhone/iPad app looks.
- Core unchanged, schema 0.6.
- **Test:** pick the **AvalonTV** scheme and an Apple TV simulator, Run. Use the arrow keys (or the on-screen Siri Remote, I/O → Show Apple TV Remote) to move and Return to click. Check each tab; on Orbit, move down the Waiting now list and watch the dots.

## Build 21 · 2026-12-08 · Claude

- **Flight Builder, easier editing:**
  - **Names under every tray tile** (Waypoint, Ask questions, Watch media, Review document, Collect answers, Quiz, Request authorization, Verify).
  - **Remove an action:** tap it on the path, then **Remove from waypoint** at the bottom of its details. Or open the waypoint and swipe the action left.
  - **Delete a waypoint:** tap the waypoint (once to highlight, again to open it), then **Delete waypoint and its actions**.
  - The waypoint screen lists its actions; tap one to edit it. Dragging back to the tray still works too.
  - **The tray explains itself:** labelled TRAY, with "Drag a tile up onto the path to add it (or just tap it)" and "To remove: hold a tile or waypoint on the path and drag it back down here". It turns red with "Let go to remove it from the flight" while something is held over it.
- Core unchanged, schema 0.6.
- **Test:** Flight Builder → open a flight. Check the tray names; tap a Quiz tile on the path → Remove from waypoint; tap a waypoint twice → swipe an action, then Delete waypoint.

## Build 20 · 2026-12-08 · Claude

- **Altitude v2: the instrument panel** (Journey → Altitude). The height now means coordination complexity: each leg sits at FL1 to FL5 (green to red gridlines, axis labelled "Complexity") by how many hands are on it, with its label ("FL4 · attorney, county office, you") tied to its point by a thin dotted line. **Fog** sits behind legs where things are going wrong (rescheduled, delayed or holding, an outside provider silent for days, a failed quiz); tap it for the causes. Three **dials** split into thirds: **Fuel** (schedule buffer: "4 of 16 days"), **Airspeed** (how long waits on others have been open) and **Tachometer** (your average response to Forms). Computed from the journey's own data; Tank (budget) stays deferred. The old altitude curve is retired; the chart and dials live in AvalonKit Visuals for Apple TV.
- **Delete a built flight:** trash button in the Flight Builder (with a confirmation), and an Edit button on the Flight Builder list. **Remove an approved flight:** Hub → Manage hubs → Approved flights → swipe to remove (journeys already started keep running).
- Core 0.13.0, schema 0.6.
- **Test:** load the demo journeys, then Journey → Altitude on Protected Estate and Heart Health Check (fog and fuel show there); rotate the iPad for the dials in a row. Flight Builder → open a flight → trash. Manage hubs → Approved flights → swipe.

## Build 19 · 2026-12-08 · Claude

- **Captain approval of built flights.** Open a `.avflight.yaml` a Pilot or Brigadier sent (from Files, Messages, Mail or AirDrop), or Hub → Provider mode → **Review a flight a pilot sent**. The review shows every Waypoint and action (media, quiz settings, who authorizes, missing details); pick the Hub and Airport in HCS and **Approve**, or **Reject** with a reason (no interest, resource conflict, unclear purpose).
- **Approving** adds the builder as a pilot airline, the flight, a one-step journey template you can start from the Hub, and a package Engine with one Form per action (media, document, questions, verify, quiz), asked when the flight departs. Approved flights survive hub updates.
- **Graded quizzes in live journeys.** The Engine holds the answer key; the Form shows drawn questions. **Check answers**: a pass unlocks signing; a fail shows the score and gives new questions (or the same ones reshuffled), and signing stays locked. After the set number of fails (default 3) the step shows **Waiting on the pilot**, the leg waits on its airline (middle ring on Orbit), and the pilot's options appear: **Reset attempts**, or **Mark passed**, which the Captain grants. Editing the quiz = the pilot sends an updated flight.
- Core 0.12.0, schema 0.6 (new fields optional).
- **Test (one device is enough):** Flight Builder → build a flight with a Quiz (3 questions, ask 2, pass 2) and a Watch media tile → Send to Captain → Save to Files. Hub → Review a flight a pilot sent → pick it → Approve into Business Accelerators. Start the new journey from the Hub, mark its flight departed in the Tower, open the Passport Form: fail the quiz 3 times to see Waiting on the pilot (and the Orbit middle ring), then Reset or Mark passed.

## Build 18 · 2026-12-08 · Claude

- **Flight Builder fix: dragging didn't start.** The tray tiles had a long-press menu (to show their name), and on iOS that long press opens the menu instead of starting a drag. The menu is gone; the drag preview now shows the tile with its name.
- **Tap to add:** tap a tray tile to add it without dragging. A Waypoint tile adds a Waypoint at the end; an action tile goes to the highlighted Waypoint (white ring; tap a Waypoint once to highlight it, again to edit it). Dragging still works for placing between Waypoints, reordering and removing.
- Bigger drop spots between Waypoints.
- Core unchanged, schema 0.6.
- **Test:** iPhone and iPad simulators: Hub → Flight Builder → New flight. Tap the diamond in the tray (a Waypoint appears), tap a Quiz tile (it lands on the highlighted Waypoint). Then press and hold a tray tile, wait for it to lift, and drag it into a gap on the path.

## Build 17 · 2026-12-08 · Claude

- **Spec only, no app change:** new section "Journey instruments: Altitude v2" in `spec/domain-model.md`: Altitude as coordination complexity (FL1 green to FL5 red, labelled "Complexity", thin leader lines to each Waypoint), Fog for problems, and three dials split into thirds: Fuel (schedule buffer), Airspeed (everyone else's turnaround) and Tachometer (the Captain's turnaround). Tank (budget) is deferred. Planned, not yet in code; schema stays 0.6.
- **Test:** splash shows Build 17; nothing else changes.

## Build 16 · 2026-12-08 · Claude

- **Flight Builder** (Hub → Provider mode → Flight Builder): build flights by dragging tiles, no YAML. A tray at the bottom holds a Waypoint and seven Form actions (Ask questions, Watch media, Review document, Collect answers, Quiz, Request authorization, Verify), icons only, long-press for the name. Drag a tile into a gap on the path to add a Waypoint (an action dropped in a gap gets its own Waypoint), onto a Waypoint to add the action there, along the path to reorder, and back onto the tray to remove. Tiles that still need details show an orange dot.
- **iPhone:** a vertical line, LAND at the top. **iPad:** a curved path like the Route Map.
- **Tap a tile to fill it in:** question text, media link with Optional / Opened / Played to the end (with the warning when a link can't report playback), document link, who must authorize (Captain or Co-Captain), stamp title, and the **quiz settings**: question bank with the right answer per question, ask per attempt, pass mark, retry style (new questions or reshuffle) and notify-after-fails.
- **Send to Captain** writes the flight as a YAML file (`*.avflight.yaml`) and opens the share sheet; drafts stay on the device until then. Captain approval into the HCS hub comes next.
- **Model:** `FlightDraft`, `DraftWaypoint`, `DraftAction`, `QuizSpec`, `QuizQuestion` (AvalonKit Model; YAML read/write in YAML). Spec: Flight Builder and the quiz rules.
- Core 0.11.0, schema 0.6.
- **Test:** iPad (landscape) and iPhone: Hub → Flight Builder → New flight. Drag the diamond up into a gap, drag a Quiz tile onto a Waypoint, tap it and set 3 questions / pass 2 of 3, drag a tile back to the tray to remove it, then Send to Captain.

## Build 15 · 2026-12-07 · Claude

- **Demo journeys:** Hub → Manage hubs → **Load demo journeys** (also offered when there are no journeys yet) adds five fictional journeys in different states: Protected Estate (delayed, waiting on the county recorder's office), Explore SoCal (a flight in progress, the next waiting on a kayak rental), Heart Health Check (holding for insurance pre-approval; a later leg waiting on you to book), Business Acceleration Sprint (your decision step is open) and Learn Anti-Hustle (course under way, waiting on the airline). Together they fill all three Orbit rings, the Route and Altitude views, Departures and the Tower. Reset demo removes them.
- **Tower journey switcher is larger:** a full-width card with the journey title, "Journey 2 of 5 · tap to switch" and an up/down chevron, so it reads as a switch.
- Core unchanged (0.10.0), schema 0.6.
- **Test:** Hub → Manage hubs → Load demo journeys. Then Journey → Orbit (All), Route, Altitude; Departures; Tower → tap the journey card to switch.

## Build 14 · 2026-12-07 · Claude

- **Orbit (BTS3)** in the Journey tab: three coloured rings named by who acts next (outer slate = outside providers, middle teal = orgs: crew and pilots, inner gold = captains and passengers), each with its count. Waiting actions are dots coloured by journey and labelled journey letter + flight number (e.g. B3); angle = legs left, counted back from LAND at 12 o'clock. Show **All / Chosen / One** journeys (checklist for Chosen), bottleneck bars by ring with a callout naming the busiest ring, a list of what's waiting, and a card when you tap a dot (who, how long, legs to land). The Orbit picture is in AvalonKit `Visuals` for Apple TV and Watch.
- **Model:** `BTS3Ring`, `WaitingAction`, `Journey.waitingActions()` (ring from `waitingOn`; see the spec).
- **Forms with media and questions:** a Form can carry media (image, audio, video, pre-roll, lesson) and quiz questions. "Played" for audio and video unlocks signing only when Apple's player reaches the end; other links count once opened, with a warning. Lesson pages open in an in-app browser. Answers are recorded on the Form; scoring by the Engine comes later. Signing stays disabled until the steps are done.
- **Sample:** the HCS "Anti-Hustle workshop session" Form now has a pre-roll (Apple's public test video stands in) and one question. The HCS hub file is now version 1.1, so it replaces the installed copy.
- Core 0.10.0, schema 0.6 (new fields are optional; older files load unchanged).
- **Test:** Journey → Orbit; try All / Chosen / One and tap a dot. For the Form: start a new "Anti-Hustle" journey from the HCS hub, move the workshop flight to departed (Tower), open the Passport Form, play the video to the end, answer the question, then sign.

## Build 13 · 2026-12-07 · Claude

- **Spec only, no app change:** new section "Authority and Trust" in `spec/domain-model.md`: the HITL authority queue, motion and authority tracks on every flight, rejection reasons, waypoints, "who is my person", the Trust Engine with tiers (New, Training, Fine, Good, Great), minimal Jet-Stream traffic, cancellations and abandonment (90-day grace, rolling 12 months), and MVP identity checks. Planned, not yet in code; schema stays 0.6.
- **Test:** splash shows Build 13; nothing else changes.

## Build 12 · 2026-12-07 · Claude

- **Journey tab has four views** (segmented control, remembered): Stops (the list, as before), **Route** (flight arcs: solid = flown, dashed = still to fly, plane at the current leg, holds named in gold), **Altitude** (climb, cruise, descent, landing; a gold band over each delayed leg names what it is waiting on) and **Orbit** (placeholder until build 13). Swiping between journeys works in every view.
- **Departures** (Journey tab, top right): every leg of every journey on one split-flap style board, open legs first by date; delayed rows show their bottleneck. Fewer columns on iPhone.
- **Find** (magnifying glass in the Hub, or **⌘K** anywhere on iPad with a keyboard): airports, airlines, flights and journeys across all installed hubs. Prefixes `a:` airports, `l:` airlines, `f:` flights, `#` journeys. Three columns on iPad, a list on iPhone. Same shapes everywhere: square airport, circle airline, triangle flight.
- **Airports map** (open a hub, map button top right): the hub's airports on a ring, bigger = more airlines. On iPad the selected airport's airlines and flights show alongside; on iPhone tapping opens it.
- **iPad sidebar:** on iPadOS 18 the five tabs become a sidebar (iPhone keeps the tab bar).
- The Route Map, Altitude Profile and Departures Board live in AvalonKit `Visuals` so the Apple TV app can reuse them in build 14. The Avalon app target now links Visuals.
- Core 0.9.0, schema 0.6. Real journey data only; no sample journeys added.
- **Test:** iPad simulator (landscape): sidebar on the left; Journey → try Route and Altitude, swipe between journeys; Departures; Hub → a hub → map button; ⌘K → type `a: anti`. iPhone simulator: same screens with the tab bar.

## Build 11 · 2026-12-07 · Claude

- **Fixes Build 10 so it compiles.** `TowerError` moved from Engine to Model (the Passport module throws it and cannot depend on Engine). `JetStream.swift` now imports Model (it uses `AvalonVersion`).
- No behavior change. Core 0.8.1, schema 0.6.
- **Test:** iPhone and iPad simulators, scheme Avalon: splash shows **Build 11** and everything works as in build 9. AvalonTV and AvalonWatch schemes show Build 11.

## Build 10 · 2026-12-02 · Claude

- **Restructured for four devices; no visible change on iPhone.** `AvalonCore` is now the local Swift package **AvalonKit** with six modules: `Model` (Hub, Airport, Airline, Flight, Journey, BoardingPass, Passport parts, sample data; no Yams), `YAML` (hub files, `.avj` manifests, engine files), `Engine` (EngineRunner with JavaScriptCore, default engines, FlightTower, GroundCrew), `JetStream` (package format), `Passport` (the Passport holder), `Visuals` (shared SwiftUI: `BuildBadge`, `SummaryRow`). Code moved without behavior changes; the only code edits are explicit `public init`s where a struct is now built from another module (same parameters as the old memberwise init), `LegacyKeys` made public, and the YAML read/write functions moved into `YAML` as extensions.
- **New app targets** (thin shells, placeholder home with the build number and the shipped hubs): `AvalonTV` (Apple TV, `TV/`) and `AvalonWatch` (Apple Watch, watch-only for now, `Watch/`). Neither links `Engine`. Widget extension code is in `Widgets/`; the target is added by hand in Xcode (steps in the pull request).
- **iPad prefers landscape** (landscape listed first in the iPad orientations).
- **GitHub:** `.github/workflows/simulators.yml` builds Avalon, AvalonTV, AvalonWatch and (once it exists) AvalonWidgets for their simulators on every pull request. `test.yml` now runs in `AvalonKit/`.
- **Spec:** device roles, AvalonKit modules, Form media, quizzes, course as journey, BTS3 Orbit rings. The last four are specified only; schema stays 0.6 until they are in code.
- Core 0.8.0, schema 0.6. Project changes: package path `../AvalonKit`, new targets AvalonTV and AvalonWatch with shared schemes, iPad orientation order.
- **Test:** iPhone and iPad simulators: splash shows **Build 10** and everything works as in build 9 (iPad opens in landscape when the simulator is rotated). Apple TV simulator: scheme AvalonTV shows Build 10 and the hubs list. Apple Watch simulator: scheme AvalonWatch shows Build 10 and the hubs.
- **Not verified:** written without a Swift compiler, Xcode or simulator here.

## Build 9 · 2026-11-30 · Claude

- **Hubs come from hub files, one per identity.** Hub → Manage hubs: import a hub file (YAML), export any hub to edit it elsewhere and import it again, remove a hub (journeys already started keep running), restore the samples. Example: `samples/hubs/community-sample.yaml`.
- **Hub screen grouped by identity.** Providers (HCS and firms) are listed on top; touch and hold to pin one to the top (HCS is pinned by default); tap to expand its hubs. Shared hubs (many independent providers) are listed below. A hub opens to its airports (domains of expertise), each airport to its airlines with their business cards and flights.
- **Gold flight-wing pin** on identities whose hub file is signed by its owner (stand-in signing). HCS ships signed; the demo identities do not.
- **HCS: four hubs, sixteen airports**, named as in your list: Business Accelerators, Human Transformers, Organizational Navigators, Culture Futures. Anti-Hustle has the Coaching and Course airlines; the Course airline has the Udemy and LinkedIn Learning flights. New journey: Learn Anti-Hustle.
- **Fictional demo identities:** Harborview Wealth Partners (financial advisor, Protected Estate), Seabright Concierge Medicine (medical boutique, Heart Health Check), SoCal Explorers (Meetup organizer with three exploring meetups, Explore SoCal). Every firm, person and number is made up.
- **Many journeys at once.** Starting a journey no longer replaces the one you have. The Journey tab swipes across all your journeys; the Tower tab follows the selected one (a menu at the top switches when you have more than one). The Tower badge totals all journeys. Your build 8 journey moves over automatically.
- **One Passport and one Atlas across all journeys.**
- **Stamps only from a human.** Engines no longer place stamps: what the journey shows becomes a pre-filled Form ("The journey shows: Trust reviewed and signed. Did you do this?").
- **Verify an action:** on each flight (Passport section) and at the top of the Passport. Pick a known action (counts toward badges) or Other, set when it happened, add a note and an optional photo or video link with its visibility. "Yes, I did this" places a timed stamp.
- **Reset demo** (Manage hubs): deletes every journey, the Passport and the Atlas; hubs stay.
- Core 0.7.0, schema 0.6, spec v0.6: `HubFile`, `HubIdentity`, `Airport.summary`, `Flight.url`, `Passport.verifyAction`, `EngineRunner.knownActions`. 9 new tests. No project setting changes. New app files: `App/HubLibrary.swift`, `App/HubViews.swift`, `App/VerifyViews.swift`.
- **Later:** Face ID to confirm a stamp; real signing and paid verification for the gold wings.
- **Test (simulator):** splash shows **Build 9**. Hub: HCS is on top with gold wings; tap it, open Business Accelerators, check the four airports, open Anti-Hustle. Start **Learn Anti-Hustle**, then go back and start **Explore SoCal** (SoCal Explorers) and **Heart Health Check** (Seabright). Journey tab: swipe across the three. On the Explore SoCal journey, tap the hike, add a Pilot, set it departed and then landed: the "Did you attend..." form pops up; say yes, and the Passport shows the stamp, the **Trailblazer** badge and **SoCal Explorer: Bronze**. Tap any flight → Verify an action → Other → "Attended the kickoff call" → Yes. Then drag `samples/hubs/community-sample.yaml` from the repo onto the simulator, save it in Files, and import it in Hub → Manage hubs: a Shared hubs section appears.
- **Not verified:** written without a Swift compiler or simulator here; the GitHub check is the first compile.

## Build 8 · 2026-11-29 · Claude

- **"Plugin" is now "Engine"** everywhere: code, YAML, screens and docs. An Engine is the set of rules that reads Avalon's YAML. Towers saved by build 7 and older `.avj` files still load (old key names are read as the new ones, and older event logs still verify).
- **Passport (new fifth tab, at the bottom: Hub, Tower, Journey, Lounge, Passport).** Verification of actions completed in journeys, kept on this iPhone only:
  - **Forms**: a one-step pop-up when an engine needs you to confirm something you did ("Did you attend the debrief call on Zoom?"). Yes, I did this / It didn't happen / Later. Pending forms show as a badge on the Passport tab.
  - **Stamps**: each finished action gets a stamp with date and time. The stamp trail is hash-chained like the event log.
  - **Badges**: awarded by engines when the right stamps are in.
  - **Credentials**: levels reached by completing badges (Bronze, Silver...).
  - **Manifest**: links to content, each Personal, Privately shared or Public. Pick a file on the iPhone and it is copied into the app's own Passport folder and linked (never public, never sent through Jet-Stream).
- **The Passport holds no rules.** Engines decide when to ask for a form, place a stamp, or award a badge or level (`passport:` rules in the engine's YAML, or the engine's JavaScript). **Passport is not Atlas**: Atlas stays the history of journeys in the Tower.
- **Engine files for enterprise customers (YAML + JavaScript).** Tower → Settings → Engines → **Import engine file (YAML)**. A newer version replaces the old one, the signature must match, a file can never replace a default engine, and every install is logged. Example: `samples/engines/hcs-accelerator-passport.yaml`.
- Sample engines: **HCS Accelerator Passport** (Business Acceleration Sprint: debrief call and workshop session forms, a practice-conversation form asked by the script, a focus-area stamp, two badges, Business Accelerator credential) and **Estate Passport** (Protected Estate: advisor meeting and attorney intake forms, trust-signed stamp, two badges, Estate Ready credential).
- Core 0.6.0, schema 0.5: `Passport.swift`, `PassportRules.swift`, `LegacyKeys.swift`; `PluginEngine` → `EngineRunner`; `FlightTower.engine` → `runner`; new event `engine_installed`. 11 new tests; the demo ends with a Passport walk-through.
- No project setting changes. New app files: `App/PassportModel.swift`, `App/PassportViews.swift`.
- **Test:** splash shows **Build 8**; a fifth tab, Passport, is at the bottom. Delete the journey (Tower → Settings) and start **Protected Estate** from the Hub. Tap PE-101, add a Pilot, then mark it departed and then landed. After landing, a form pops up: "Did you meet with your wealth advisor...". Tap **Yes, I did this**: the Passport shows a stamp with the time. Tap PE-201, add a Pilot and mark it departed: the attorney intake form pops up; verify it and the **Estate in Motion** badge and **Estate Ready: Started** credential appear. In Passport, tap **Add a link or file** and link a web page to that stamp.
- **Not verified:** written without a Swift compiler or simulator here; the GitHub checks are the first compile.

## Build 7 · 2026-11-25 · Claude

- **Business cards.** Hubs, airports and airlines can carry a business card in their YAML: name, job title, firm, phone, email, website and a photo link (https only). Rule agreed with the owner: business cards may travel; Passenger and member contact details never do. `AGENTS.md` and the spec say so.
- **Address book.** Each card shows call, email and website links and an **Add to Contacts** button that opens Apple's own New Contact screen, pre-filled (with the photo, if the card has one). You check it and tap Done; Avalon never adds or edits contacts on its own.
- **Already in Contacts?** Tap **Check my Contacts** once to allow Avalon to look. Cards that match by email or phone show a green badge, use your own photo of that person, and offer **View in Contacts**. Nothing from Contacts is sent anywhere.
- Cards appear when starting a journey ("Who you'll work with"), on each flight's detail ("Business card"), and on a hub if it has one. The sample firms have example cards (555 numbers, example.com addresses).
- Engine (core 0.5.0, schema 0.4): `BusinessContact` on Hub, Airport and Airline, with `sanitized()`. Older files without cards still load. 3 new tests.
- New project setting: `INFOPLIST_KEY_NSContactsUsageDescription` (the text iOS shows when asking for Contacts access).
- **Test:** Hub → Protected Estate: two business cards. Tap Add to Contacts on one and save it. Tap Check my Contacts and allow: the saved card shows the green badge and View in Contacts.

## Build 6 · 2026-11-25 · Claude

- **Onboarding screen.** After the splash on first launch, Avalon asks you to set up: your name, a unique @username (checked as you type), email, password (entered twice) and an optional photo. "I have an account" signs in instead. "Not now" lets you look around; the Lounge offers setup again later.
- **Photo stays on the phone.** It is shrunk to a small image and kept on this device only. Avalon still never sends images through Jet-Stream.
- **Lounge:** add people by email or @username. The People sheet shows your photo, name and @username. Fixed two alerts trying to open at once.
- **Journey start** fills in the Captain name from your profile.
- Jet-Stream (server): profiles now hold a unique username; a username availability check signed-out apps can call (yes/no only); lookup by email or username.
- No engine change (core 0.4.0). No project setting changes.
- **Test:** delete the app from the simulator (so it acts like a first install), run, and after the splash the setup screen should appear. Create an account with a photo, then open Lounge → People: your photo and @username show. On a second simulator, add the first account by @username and chat.

## Build 5 · 2026-11-25 · Claude

- **Jet-Stream (Supabase) is live.** Avalon apps now exchange YAML packages through the Avalon-Airport Supabase project. Plain HTTPS, no new dependency; the sign-in session is kept in the Keychain.
- **Lounge is a real chat.** Create a Jet-Stream account (or sign in) in the Lounge tab, add people by email with the People button, and messages go to each of them. Bubbles show sent, then delivered once the other app has picked the message up. People who message you are added automatically so you can reply.
- **Update checks:** every 4 seconds while the Lounge is open, once a minute elsewhere while the app is active. New Lounge messages show as a badge on the Lounge tab.
- **App icon:** control tower with a plane on a dotted flight path (navy, matches the splash). Needed one new build setting, `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`.
- Engine (core 0.4.0): `JetStreamPackage`, the YAML format Jet-Stream carries. 2 new tests.
- The old on-device Lounge list is no longer shown; messages are now kept per device by Jet-Stream.
- **Before testing:** in the Supabase dashboard, Authentication → Sign In / Providers → Email, turn off **Confirm email** for the pilot. Otherwise each new account must click a confirmation email first.
- **Test:** splash shows **Build 5** and the home screen shows the tower icon. Run two simulators (or a simulator and your phone), create an account in each Lounge, add each other by email, and chat. Each message should arrive within about 4 seconds and change from sent to delivered.

## Build 4 · 2026-11-23 · Claude

- Dark mode throughout, including system screens.
- Launch screen is dark navy (no white flash) and leads straight into the splash.
- Splash fixed: the 3-second countdown only runs while the app is on screen and active, so a slow launch under Xcode no longer uses it up. Tap to skip.
- The notification permission prompt now appears when you start a journey, not over the splash.
- GitHub launches the app in an iPhone simulator on every pull request and records screenshots of the launch.
- **Test:** the splash should show **Build 4** for about 3 seconds after the navy launch screen.

## Build 3 · 2026-11-23 · Claude

- The Xcode project now lives in the repo: `AvalonApp/Avalon.xcodeproj`. Open it instead of creating one by hand. It syncs the `App/` folder automatically, links AvalonCore, and includes the calendar permission and the `.avj` file type.
- Xcode's Integrate → Pull now works, because the project is inside the repo.
- GitHub builds this exact Xcode project for iOS on every pull request.
- **Test:** open `AvalonApp/Avalon.xcodeproj`, Cmd-R, splash says Build 3.

## Build 2 · 2026-11-23 · Claude

- Splash screen: fixed colors (white on dark blue) so the text is always visible, and the build number is now the largest line.
- Bottom navigation is now **Hub, Tower, Journey, Lounge**.
  - Hub: the Airport Hub (hubs and packages) plus Provider mode.
  - Tower: Dashboard (flight board), Inbox, Documents, Atlas and Settings, switched at the top.
  - Journey: the journey map, each flight as a stop on the way to the destination.
  - Lounge: private conversation for tower members; airlines never see it.
- Engine (core 0.3.2): Atlas entries recorded at arrival, Lounge posting for members only. 25 tests.
- **Test:** pull, run, check the splash says Build 2; open each tab.
- **No new files in App/.**

## Build 1 · 2026-11-23 · Claude

- Domain model v0.3: AvalonCore engine (FlightTower, PluginEngine, GroundCrew, default plugins Security, Flight checks and Delay), `.avj` manifests, sample hubs and the Protected Estate package.
- 23 tests and the `avalon-demo` walk-through.
- SwiftUI app: Board, Inbox, Documents, Packages, Tower, Provider tabs.
- Splash screen with version, build, core and schema.
- Repeatable process: `AGENTS.md`, `PROCESS.md`, pull request template, automatic checks on GitHub.
- **Test:** `cd AvalonCore && swift run avalon-demo && swift test`. In the app, start Protected Estate from Packages.
- **Not verified:** written without a Swift compiler; the GitHub check is the first real compile.
