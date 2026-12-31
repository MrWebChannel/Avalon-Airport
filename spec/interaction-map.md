# Interaction map v0.15 (builds 1 to 44)

Who does what with whom, as built. **Every interaction has a number that never changes.** The same number is in the code, on the function that carries it out:

```swift
/// Interaction I-07: Add crew to a leg.
```

- **From the map to the code:** find the number in [code-map.md](code-map.md), or search for `I-07` in Xcode (Find in Project, Shift-Command-F).
- **From the code to the map:** each Swift file starts with a `Map` block naming its interactions and [domain objects](domain-map.md).
- Humans decide. Engines and rules only ask or advise. The Captain's iPhone or iPad is the only place a journey changes.

```mermaid
flowchart LR
  subgraph Providers
    PIL[Pilot or Brigadier]
    AIR[Airline crew, person or agent]
  end
  subgraph Captain[Captain's iPhone or iPad]
    FB[Flight Builder]
    REV[Review a built flight]
    HUB[Hub]
    ME[The person confirms: Face ID, Touch ID or passcode]
    TWR[FlightTower: the only writer]
    ENG[Engines]
    GC[Ground Crew]
    PAS[Passport]
    GEO[Arrival check]
    VIEW[Journey views]
    TRU[Trust Engine]
    LNG[Lounges]
  end
  OTH[Other people's Avalon]
  JET[(Jet-Stream: sealed packages)]
  EXTS[Files, Calendar, Notifications]
  WATCH[Apple Watch]
  WID[Widgets]
  TV[Apple TV]
  WEB[Public flight list and websites]
  PAY[The airport's own Stripe]

  PIL -- I-01 build --> FB
  FB -- I-02 send --> REV
  REV -- I-03 approve or reject --> HUB
  REV -- I-04 reply --> PIL
  HUB -- I-05 add a hub file --> HUB
  HUB -- I-06 start a journey --> TWR
  TWR -- I-07 add crew, I-08 snapshot, I-38 take access away --> AIR
  AIR -- I-09 propose, I-37 document sent --> TWR
  TWR -- I-10 decide --> TWR
  TWR -- I-11 run --> ENG
  ENG -- I-12 install an engine --> TWR
  ENG -- I-13 ask for a Form --> PAS
  PAS -- I-14 say yes, I-15 record, I-16 earn --> PAS
  GEO -- I-17 you arrived --> PAS
  ENG -- I-18 grade a quiz --> PAS
  TWR -- I-19 see where it stands --> VIEW
  TWR -- I-39 share is gone, I-42 settle a promised item --> TWR
  AIR -- I-20 ask permission --> TWR
  TWR -- I-21 answer --> AIR
  TWR -- I-22 carry out --> GC --> EXTS
  TWR -- I-23 score --> TRU
  ME -- I-24 confirm it's you --> TWR
  ME -- I-24 confirm it's you --> LNG
  LNG -- I-25 sign in, I-26 seal and send --> JET
  JET -- I-27 check and open --> LNG
  LNG -- I-43 open a Crew Bay, I-45 answer a call, I-46 take over --> OTH
  OTH -- I-44 call the crew, I-47 cancel --> LNG
  LNG -- I-28 open, I-29 invite, I-31 talk, I-32 leave or remove --> OTH
  OTH -- I-30 join or decline, I-33 suggest --> LNG
  ME -- I-40 allow a new device, I-41 remove my device --> LNG
  HUB -- I-54 ask to publish, I-55 decide who may --> WEB
  HUB -- I-48 publish flights, I-49 take them off --> WEB
  WEB -- I-50 upcoming flights --> HUB
  HUB -- I-51 connect Stripe, I-52 buy a ticket --> PAY
  PAY -- I-53 paid or refunded --> PAS
  WATCH -. I-34 sign on the watch, pairing planned .-> PAS
  TWR -- I-35 summary --> WID
  TWR -. I-36 demo journeys until sync .-> TV
```

## Built

| # | Interaction | Who | What happens | Rule that protects it |
|---|---|---|---|---|
| I-01 | Build a flight | Pilot or Brigadier | Places tiles on waypoints in the Flight Builder | Every waypoint must deliver something |
| I-02 | Send a built flight to a Captain | Pilot or Brigadier | Shares a `.avflight.yaml` file | A flight with an empty waypoint can't be sent |
| I-03 | Approve or reject a built flight | Captain | The flight joins a hub, or goes back with a reason | Approving needs I-24 |
| I-04 | Read the Captain's reply | Pilot or Brigadier | The draft shows approved or rejected, with the note | |
| I-05 | Add or replace a hub file | Captain | A provider's hubs, airports, airlines and flights appear | The file is checked first; needs I-24; no unknown engine code |
| I-06 | Start a journey | Captain | A template becomes a journey with legs | |
| I-07 | Add crew to a leg | Captain or Co-Captain | A person or agent gets access to one leg | Needs I-24; crew can only propose |
| I-08 | Send a journey snapshot | Captain or Co-Captain | Shares an `.avj` file | Built from a list of allowed fields; other firms' legs show code, status and ETA only |
| I-09 | Propose an update | Airline crew | Sends an `.avj` reply | Each file has its own reply key, good for 30 days; nothing changes until I-10 |
| I-10 | Decide a proposal | Captain or Co-Captain | The change is committed, or rejected with a note | Engines check when it arrives and again when it is approved; every step is an Event |
| I-11 | Run the Engines | Avalon | Engines report findings on proposals, events, opening and schedule | Engines never change a journey |
| I-12 | Install an engine | Captain or Co-Captain | An engine file joins the journey | Needs I-24; only code that ships with Avalon runs |
| I-13 | Ask for a Form | Engine | The Passport receives a question | An engine can ask, never stamp |
| I-14 | Answer a Form | The person | Yes places a Stamp; no closes the Form | Only a human's yes makes a Stamp; a quiz needs a pass; an arrival the phone didn't notice is only a report |
| I-15 | Record something you did | The person | A Stamp without being asked | Marked "Reported by you"; never an approval, a quiz or an arrival; not in the future, not twice |
| I-16 | Earn Badges and Credentials | Engine | Stamps add up to Badges and levels | Rules live in the Engine, results in the Passport |
| I-17 | Arrive at a place | The phone | Entering the circle in the time window opens the Form | Location never leaves the phone |
| I-18 | Grade a quiz | Engine | Pass, fail, or lock and ask the pilot | The answer key stays with the Engine |
| I-19 | See where a journey stands | The person | Board, Route, Altitude, Orbit and advisories | Advisories are rules, never AI |
| I-20 | Ask a human for permission | Anyone verified, or an agent | A request with a deadline waits in the Inbox | |
| I-21 | Answer a permission request | Captain or Co-Captain | Granted, rejected with a reason, or expired | Only a person answers, and never after the deadline |
| I-22 | Carry out an approved action | Ground Crew | Notify, calendar, share or stop sharing a folder, access | Fixed list; approval and access checked again; repeats do nothing |
| I-23 | Score an airline's trust | Trust Engine | A tier per airline per hub | Always shown with the flight count; a Captain's cancellation and "no time or money" count toward nothing |
| I-24 | Confirm it's you | The person | Drag, then Face ID, Touch ID or passcode signs that exact item | Good once, for two minutes |
| I-25 | Create an account or sign in | The person | A Jet-Stream account on this device | |
| I-26 | Seal and send a package | Avalon | One sealed copy per person | The server refuses anything readable |
| I-27 | Check for packages and open them | Avalon | Opens what was sealed for this device | Changed, repeated or unknown packages do nothing; each of your devices gets its own copy |
| I-28 | Open a Lounge | Captain | A named conversation, usually for a journey | |
| I-29 | Invite someone to a Lounge | Captain or Co-Captain | One person, by exact @username | Needs I-24 |
| I-30 | Join, decline or block | The person invited | Until they join their device gets only who asks, for which Lounge, as what, and how many are in it | Joining needs I-24 for that exact invitation and role; the inviter's @username is checked |
| I-31 | Talk in a Lounge | Members | A message to that Lounge's members only | Sealed; strangers' messages show nothing; the text stays until it is sent |
| I-32 | Leave, remove or close | Members; Captain or Co-Captain | Leaving, removing someone, or closing it | Nobody removes the Captain; an old list can't bring anyone back; the others are told again until they know |
| I-33 | Suggest someone | Members | The Captain sees a suggestion | |
| I-34 | Sign a Form on the watch | The person | A yes kept on the watch | Becomes a Stamp once pairing is built |
| I-35 | Show a summary in widgets | Avalon | Next leg and your moves | No contacts, answers or budgets |
| I-36 | Show journeys on Apple TV | Avalon | Demo journeys, read only | The TV changes nothing |
| I-37 | Track a document | Airline crew; Captain | Sent, received, reviewed, filed | Avalon never holds the file |
| I-38 | Take access away | Captain or Co-Captain | Ends a Credential and every folder under it | Never waits for a confirmation; what they sent and is still waiting is stopped |
| I-39 | Confirm a share is gone | Captain or Co-Captain | Says the folder was removed in the storage app | Avalon can't close that share, so it stays listed until then |
| I-40 | Allow a person's new device | The person | Messages go to that person's new device too | Nothing goes there before the yes; both screens show the same security code |
| I-41 | Remove one of your devices | The person | A lost phone gets no new messages | Only your own devices; not the one in your hand |
| I-42 | Settle a promised item | Captain or Co-Captain | Marks something a leg promised as done, or waives it with a reason | The journey arrives only when nothing promised is open; a waiver needs a reason |
| I-43 | Open a Crew Bay | Captain | A room for the crew of one Lounge | Only that Lounge's Captain; passengers can't be in it |
| I-44 | Call the crew | A passenger | A call that starts at Crew and climbs: Pilot, Co-Captain, Captain, one hour each | Only people the Captain lists; one open call at a time; urgent asks everyone at once |
| I-45 | Answer a call | Anyone in Crew Bay | The passenger and the crew see who answered | Set replies only; the first answer stands |
| I-46 | Take over a call | Brigadier | He handles the call instead | Needs a reason the crew sees |
| I-47 | Cancel a call | The passenger who called | The crew stops being asked | Nobody else can cancel it |
| I-48 | Publish flights | Whoever runs the airport, signed in | The airport's flight list is on the web, and websites with the widget show it | Needs I-24 for those exact words and that address; the server checks that the airport is approved and every flight is marked public |
| I-49 | Take flights off the web | The account that published them | The public list is gone | The draft stays on the device |
| I-50 | Read an airport's upcoming flights | Anyone | The list, with videos and booking links | Read only; no account, key or cookie |
| I-51 | Connect Stripe | Whoever runs the airport, signed in | Stripe can tell Avalon which tickets are paid | The airport's own Stripe; only a signing secret, encrypted on the server; never a Stripe key |
| I-52 | Buy a ticket | Anyone | A ticket starts on the device, and Stripe's page opens | Stripe gets only the ticket's fingerprint; Avalon never sees the card or the name |
| I-53 | Check a ticket | Avalon | Paid, refunded or not paid yet | Only the server's answer makes it paid; no answer never undoes a payment |
| I-54 | Ask to publish | Whoever runs the airport, signed in | The airport waits for approval under its name | A new name needs a new approval; HCS asks like everyone else |
| I-55 | Decide who may publish | An operator | The airport may publish, or its list goes off the web | Needs I-24 for that airport, that name and that answer; operators are added on the server, never in the app |

## Planned, not in the code

| # | Interaction | Roadmap |
|---|---|---|
| P-02 | Customs: cross between the Lounge and Crew Bay with the Captain's approval | Step 4 |
| P-03 | Hyper-Learning: send a course pack, bring back chosen work | Step 5 |
| P-04 | Tickets in Apple Wallet, and checking a ticket at the door | Step 6 |
| P-05 | Event page, QR code and phone bump | Step 7 |
| P-06 | The Brigadier overrides a Captain's decisions on a flight (taking over a call is I-46) | After Customs |

A planned interaction gets the next free I-number when it is built. Numbers are never reused.
