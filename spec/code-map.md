# Code map

Which code does what. **Made by `scripts/maps.py` from the code itself; don't edit it by hand.** Read it with the [interaction map](interaction-map.md) and the [domain map](domain-map.md).

## From an interaction to the code

| # | Interaction | Function | File |
|---|---|---|---|
| I-01 | Build a flight | `update` | [App/FlightBuilderStore.swift](../App/FlightBuilderStore.swift) |
| I-02 | Send a built flight to a Captain | `exportForCaptain` | [App/FlightBuilderStore.swift](../App/FlightBuilderStore.swift) |
| I-03 | Approve or reject a built flight | `merge` | [AvalonKit/Sources/Engine/FlightPublisher.swift](../AvalonKit/Sources/Engine/FlightPublisher.swift) |
| I-03 | Approve or reject a built flight | `approve` | [App/HubLibrary.swift](../App/HubLibrary.swift) |
| I-04 | Read the Captain's reply | `apply` | [App/FlightBuilderStore.swift](../App/FlightBuilderStore.swift) |
| I-05 | Add or replace a hub file | `install` | [App/HubLibrary.swift](../App/HubLibrary.swift) |
| I-06 | Start a journey | `create` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-06 | Start a journey | `startJourney` | [App/AppModel.swift](../App/AppModel.swift) |
| I-07 | Add crew to a leg | `addCrew` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-08 | Send a journey snapshot | `snapshotManifest` | [AvalonKit/Sources/Engine/Manifest+Tower.swift](../AvalonKit/Sources/Engine/Manifest+Tower.swift) |
| I-08 | Send a journey snapshot | `exportSnapshot` | [App/AppModel.swift](../App/AppModel.swift) |
| I-09 | Propose an update | `receive` | [AvalonKit/Sources/Engine/Manifest+Tower.swift](../AvalonKit/Sources/Engine/Manifest+Tower.swift) |
| I-09 | Propose an update | `exportReply` | [App/AppModel.swift](../App/AppModel.swift) |
| I-10 | Decide a proposal | `submit` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-10 | Decide a proposal | `approve` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-10 | Decide a proposal | `reject` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-10 | Decide a proposal | `commit` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-11 | Run the Engines | `run` | [AvalonKit/Sources/Engine/EngineRunner.swift](../AvalonKit/Sources/Engine/EngineRunner.swift) |
| I-11 | Run the Engines | `tick` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-12 | Install an engine | `register` | [AvalonKit/Sources/Engine/EngineRunner.swift](../AvalonKit/Sources/Engine/EngineRunner.swift) |
| I-12 | Install an engine | `installEngine` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-12 | Install an engine | `importEngine` | [App/PassportModel.swift](../App/PassportModel.swift) |
| I-13 | Ask for a Form | `passportRequests` | [AvalonKit/Sources/Engine/EnginePassport.swift](../AvalonKit/Sources/Engine/EnginePassport.swift) |
| I-13 | Ask for a Form | `receive` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-13 | Ask for a Form | `syncPassport` | [App/PassportModel.swift](../App/PassportModel.swift) |
| I-14 | Answer a Form | `verify` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-14 | Answer a Form | `decline` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-14 | Answer a Form | `verifyForm` | [App/PassportModel.swift](../App/PassportModel.swift) |
| I-15 | Record something you did | `verifyAction` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-15 | Record something you did | `verifyAction` | [App/PassportModel.swift](../App/PassportModel.swift) |
| I-16 | Earn Badges and Credentials | `passportAwards` | [AvalonKit/Sources/Engine/EnginePassport.swift](../AvalonKit/Sources/Engine/EnginePassport.swift) |
| I-16 | Earn Badges and Credentials | `record` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-17 | Arrive at a place | `arrived` | [App/ArrivalMonitor.swift](../App/ArrivalMonitor.swift) |
| I-18 | Grade a quiz | `grade` | [AvalonKit/Sources/Engine/QuizGrader.swift](../AvalonKit/Sources/Engine/QuizGrader.swift) |
| I-18 | Grade a quiz | `checkQuiz` | [App/QuizModel.swift](../App/QuizModel.swift) |
| I-19 | See where a journey stands | `flightBoard` | [AvalonKit/Sources/Engine/FlightBoard.swift](../AvalonKit/Sources/Engine/FlightBoard.swift) |
| I-19 | See where a journey stands | `advisories` | [Shared/JourneyAdvisories.swift](../Shared/JourneyAdvisories.swift) |
| I-20 | Ask a human for permission | `initiateAuthority` | [AvalonKit/Sources/Engine/FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) |
| I-20 | Ask a human for permission | `sendAuthority` | [AvalonKit/Sources/Engine/FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) |
| I-21 | Answer a permission request | `grantAuthority` | [AvalonKit/Sources/Engine/FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) |
| I-21 | Answer a permission request | `rejectAuthority` | [AvalonKit/Sources/Engine/FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) |
| I-21 | Answer a permission request | `expireAuthority` | [AvalonKit/Sources/Engine/FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) |
| I-21 | Answer a permission request | `recordApproval` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) |
| I-21 | Answer a permission request | `grantAuthority` | [App/PassportModel.swift](../App/PassportModel.swift) |
| I-22 | Carry out an approved action | `execute` | [AvalonKit/Sources/Engine/GroundCrew.swift](../AvalonKit/Sources/Engine/GroundCrew.swift) |
| I-23 | Score an airline's trust | `profiles` | [AvalonKit/Sources/Engine/TrustEngine.swift](../AvalonKit/Sources/Engine/TrustEngine.swift) |
| I-24 | Confirm it's you | `check` | [AvalonKit/Sources/Engine/HumanGate.swift](../AvalonKit/Sources/Engine/HumanGate.swift) |
| I-24 | Confirm it's you | `sign` | [App/HumanCheck.swift](../App/HumanCheck.swift) |
| I-24 | Confirm it's you | `confirm` | [App/HumanCheck.swift](../App/HumanCheck.swift) |
| I-25 | Create an account or sign in | `signUp` | [App/JetStream.swift](../App/JetStream.swift) |
| I-25 | Create an account or sign in | `signIn` | [App/JetStream.swift](../App/JetStream.swift) |
| I-26 | Seal and send a package | `seal` | [AvalonKit/Sources/JetStream/SealedPackage.swift](../AvalonKit/Sources/JetStream/SealedPackage.swift) |
| I-26 | Seal and send a package | `deliver` | [App/JetStream.swift](../App/JetStream.swift) |
| I-27 | Check for packages and open them | `receive` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) |
| I-27 | Check for packages and open them | `open` | [AvalonKit/Sources/JetStream/SealedPackage.swift](../AvalonKit/Sources/JetStream/SealedPackage.swift) |
| I-27 | Check for packages and open them | `check` | [App/JetStream.swift](../App/JetStream.swift) |
| I-28 | Open a Lounge | `open` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) |
| I-28 | Open a Lounge | `openLounge` | [App/JetStream.swift](../App/JetStream.swift) |
| I-29 | Invite someone to a Lounge | `inviting` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) |
| I-29 | Invite someone to a Lounge | `invite` | [App/JetStream.swift](../App/JetStream.swift) |
| I-30 | Join, decline or block | `join` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) |
| I-30 | Join, decline or block | `accept` | [App/JetStream.swift](../App/JetStream.swift) |
| I-30 | Join, decline or block | `decline` | [App/JetStream.swift](../App/JetStream.swift) |
| I-31 | Talk in a Lounge | `sendLounge` | [App/JetStream.swift](../App/JetStream.swift) |
| I-32 | Leave, remove or close | `leave` | [App/JetStream.swift](../App/JetStream.swift) |
| I-32 | Leave, remove or close | `remove` | [App/JetStream.swift](../App/JetStream.swift) |
| I-33 | Suggest someone | `suggest` | [App/JetStream.swift](../App/JetStream.swift) |
| I-34 | Sign a Form on the watch | `sign` | [Watch/AvalonWatchApp.swift](../Watch/AvalonWatchApp.swift) |
| I-35 | Show a summary in widgets | `publish` | [App/WidgetBridge.swift](../App/WidgetBridge.swift) |
| I-36 | Show journeys on Apple TV | `reload` | [TV/AvalonTVApp.swift](../TV/AvalonTVApp.swift) |
| I-37 | Track a document | `recordDeliverable` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-37 | Track a document | `markDeliverable` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-38 | Take access away | `revokeCredential` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-39 | Confirm a share is gone | `confirmShareRemoved` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-40 | Allow a person's new device | `allowNew` | [AvalonKit/Sources/JetStream/DeviceTrust.swift](../AvalonKit/Sources/JetStream/DeviceTrust.swift) |
| I-40 | Allow a person's new device | `allowDevices` | [App/JetStream.swift](../App/JetStream.swift) |
| I-41 | Remove one of your devices | `removeDevice` | [App/JetStream.swift](../App/JetStream.swift) |
| I-42 | Settle a promised item | `settle` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) |
| I-43 | Open a Crew Bay | `openCrewBay` | [App/JetStream.swift](../App/JetStream.swift) |
| I-44 | Call the crew | `calling` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) |
| I-44 | Call the crew | `callCrew` | [App/JetStream.swift](../App/JetStream.swift) |
| I-45 | Answer a call | `answering` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) |
| I-45 | Answer a call | `answer` | [App/JetStream.swift](../App/JetStream.swift) |
| I-46 | Take over a call | `answering` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) |
| I-46 | Take over a call | `answer` | [App/JetStream.swift](../App/JetStream.swift) |
| I-47 | Cancel a call | `cancel` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) |
| I-47 | Cancel a call | `cancelCall` | [App/JetStream.swift](../App/JetStream.swift) |
| I-48 | Publish flights | `publishFlights` | [App/JetStream.swift](../App/JetStream.swift) |
| I-49 | Take flights off the web | `unpublishFlights` | [App/JetStream.swift](../App/JetStream.swift) |
| I-50 | Read an airport's upcoming flights | `read` | [App/FlightListStore.swift](../App/FlightListStore.swift) |
| I-51 | Connect Stripe | `connectPayments` | [App/JetStream.swift](../App/JetStream.swift) |
| I-52 | Buy a ticket | `buy` | [App/Payments.swift](../App/Payments.swift) |
| I-53 | Check a ticket | `refresh` | [App/Payments.swift](../App/Payments.swift) |
| I-54 | Ask to publish | `askToPublish` | [App/JetStream.swift](../App/JetStream.swift) |
| I-55 | Decide who may publish | `decidePublisher` | [App/JetStream.swift](../App/JetStream.swift) |

## From a domain object to the code

| Object | Declared in | Also used in |
|---|---|---|
| `ActionRecord` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | GroundCrew.swift |
| `ActionRequest` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | GroundCrew.swift |
| `Advisory` | [Shared/JourneyAdvisories.swift](../Shared/JourneyAdvisories.swift) | InstrumentsModel.swift |
| `Airline` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | SampleCatalog.swift, AddressBook.swift, FindViews.swift, FlightListViews.swift, HubViews.swift, NamePictures.swift |
| `Airport` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | SampleCatalog.swift, FindViews.swift, FlightListStore.swift, FlightListViews.swift, HubViews.swift |
| `ArrivalSpec` | [AvalonKit/Sources/Model/FormContent.swift](../AvalonKit/Sources/Model/FormContent.swift) | ArrivalMonitor.swift, FlightBuilderEditors.swift, ProviderMap.swift |
| `AtlasEntry` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | AppModel.swift, TowerViews.swift |
| `AuthorityRequest` | [AvalonKit/Sources/Model/Authority.swift](../AvalonKit/Sources/Model/Authority.swift) | FlightTower+Authority.swift, AuthorityViews.swift, PassportModel.swift |
| `AuthorityState` | [AvalonKit/Sources/Model/Authority.swift](../AvalonKit/Sources/Model/Authority.swift) | - |
| `BadgeRule` | [AvalonKit/Sources/Model/PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | - |
| `BoardingPass` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | DemoJourneys.swift, FlightBoard.swift, FlightTower.swift, JourneyVisuals.swift, BoardViews.swift, JourneyScreens.swift, LegCards.swift, ProviderMap.swift, JourneyAdapters.swift |
| `BoardState` | [AvalonKit/Sources/Model/FlightList.swift](../AvalonKit/Sources/Model/FlightList.swift) | FlightListViews.swift |
| `BTS3Ring` | [AvalonKit/Sources/Model/Orbit.swift](../AvalonKit/Sources/Model/Orbit.swift) | OrbitView.swift, OrbitScreen.swift |
| `BusinessAddress` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | ProviderMap.swift |
| `BusinessContact` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | AddressBook.swift, NamePictures.swift |
| `CallAnswer` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | JetStream.swift, CrewBayViews.swift |
| `CallBoard` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | JetStream.swift |
| `CallRung` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | CrewBayViews.swift |
| `Connector` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | GroundCrew.swift, Services.swift |
| `Credential` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | FlightTower.swift, Manifest+Tower.swift, TowerViews.swift |
| `CredentialRule` | [AvalonKit/Sources/Model/PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | - |
| `CrewCall` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | JetStream.swift, CrewBayViews.swift, JetStream.swift |
| `CrewCalls` | [AvalonKit/Sources/JetStream/CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | JetStream.swift |
| `CrewDuty` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | - |
| `CrewMember` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | BoardViews.swift, NamePictures.swift |
| `Deliverable` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | FlightTower.swift, LegCards.swift, TowerViews.swift |
| `DeliverableNotice` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | ProviderView.swift |
| `Destination` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | JourneyVisuals.swift, BoardViews.swift |
| `DeviceKey` | [AvalonKit/Sources/JetStream/SealedPackage.swift](../AvalonKit/Sources/JetStream/SealedPackage.swift) | JetStream.swift |
| `DeviceTrust` | [AvalonKit/Sources/JetStream/DeviceTrust.swift](../AvalonKit/Sources/JetStream/DeviceTrust.swift) | JetStream.swift |
| `DraftAction` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | FlightBuilderEditors.swift, FlightBuilderView.swift |
| `DraftWaypoint` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | FlightBuilderView.swift |
| `EngineDescriptor` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | DefaultEngines.swift, EngineRunner.swift, EngineTrust.swift, FlightTower.swift, SampleCatalog.swift, EngineFile.swift, PassportModel.swift |
| `Event` | [AvalonKit/Sources/Model/EventLog.swift](../AvalonKit/Sources/Model/EventLog.swift) | FlightTower.swift |
| `EventLog` | [AvalonKit/Sources/Model/EventLog.swift](../AvalonKit/Sources/Model/EventLog.swift) | - |
| `Finding` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | DefaultEngines.swift, EngineRunner.swift |
| `Flight` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | FlightPublisher.swift, SampleCatalog.swift, FindViews.swift, HubLibrary.swift, HubViews.swift |
| `FlightDraft` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | FlightPublisher.swift, FlightDraft+YAML.swift, FlightBuilderStore.swift, FlightBuilderView.swift, FlightReviewView.swift |
| `FlightList` | [AvalonKit/Sources/Model/FlightList.swift](../AvalonKit/Sources/Model/FlightList.swift) | FlightListStore.swift, FlightListViews.swift, JetStream.swift |
| `FlightOffering` | [AvalonKit/Sources/Model/FlightList.swift](../AvalonKit/Sources/Model/FlightList.swift) | FlightListStore.swift, FlightListViews.swift |
| `FlightReply` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | FlightDraft+YAML.swift, FlightBuilderStore.swift, FlightReviewView.swift |
| `FlightTicket` | [AvalonKit/Sources/Model/Payments.swift](../AvalonKit/Sources/Model/Payments.swift) | JetStream.swift, Payments.swift |
| `FlightTower` | [AvalonKit/Sources/Engine/FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) | FlightTower+Authority.swift, main.swift, AppModel.swift, TowerViews.swift |
| `FlightWaypoint` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | - |
| `FormMedia` | [AvalonKit/Sources/Model/FormContent.swift](../AvalonKit/Sources/Model/FormContent.swift) | FormMediaViews.swift |
| `FormQuestion` | [AvalonKit/Sources/Model/FormContent.swift](../AvalonKit/Sources/Model/FormContent.swift) | FormMediaViews.swift |
| `FormRule` | [AvalonKit/Sources/Model/PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | FlightPublisher.swift |
| `Hub` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | SampleCatalog.swift, HubViews.swift |
| `HubFile` | [AvalonKit/Sources/Model/HubFile.swift](../AvalonKit/Sources/Model/HubFile.swift) | FlightPublisher.swift, SampleCatalog.swift, HubFile+YAML.swift, HubLibrary.swift |
| `HubIdentity` | [AvalonKit/Sources/Model/HubFile.swift](../AvalonKit/Sources/Model/HubFile.swift) | HubLibrary.swift, HubViews.swift |
| `HubPackage` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | SampleCatalog.swift |
| `HumanGate` | [AvalonKit/Sources/Engine/HumanGate.swift](../AvalonKit/Sources/Engine/HumanGate.swift) | - |
| `HumanProof` | [AvalonKit/Sources/Engine/HumanGate.swift](../AvalonKit/Sources/Engine/HumanGate.swift) | HumanCheck.swift |
| `HumanRequest` | [AvalonKit/Sources/Engine/HumanGate.swift](../AvalonKit/Sources/Engine/HumanGate.swift) | HumanCheck.swift |
| `JetStreamPackage` | [AvalonKit/Sources/JetStream/JetStream.swift](../AvalonKit/Sources/JetStream/JetStream.swift) | SealedPackage.swift, JetStream.swift |
| `Journey` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | DemoJourneys.swift, FlightTower.swift, main.swift, AppModel.swift, FindViews.swift, JourneyScreens.swift, AvalonTVApp.swift |
| `JourneyInstruments` | [Shared/JourneyAdapters.swift](../Shared/JourneyAdapters.swift) | InstrumentPanel.swift, InstrumentsModel.swift, JourneyAdvisories.swift, AvalonTVApp.swift |
| `JourneyStep` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | - |
| `JourneyTemplate` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | SampleCatalog.swift |
| `LoungeBook` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | JetStream.swift |
| `LoungeCard` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | - |
| `LoungeMember` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | JetStream.swift, LoungeViews.swift |
| `LoungeNotice` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | JetStream.swift |
| `LoungeRoom` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | CrewBayViews.swift, JetStream.swift, LoungeViews.swift |
| `LoungeSuggestion` | [AvalonKit/Sources/JetStream/LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | LoungeViews.swift |
| `Manifest` | [AvalonKit/Sources/Model/Manifest.swift](../AvalonKit/Sources/Model/Manifest.swift) | Manifest+Tower.swift, Manifest+YAML.swift, AppModel.swift, ProviderView.swift |
| `ManifestLink` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | Passport.swift, PassportModel.swift, PassportViews.swift |
| `Passport` | [AvalonKit/Sources/Passport/Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) | PassportModel.swift, PassportViews.swift |
| `PassportBadge` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | EnginePassport.swift, Passport.swift, PassportViews.swift |
| `PassportCredential` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | EnginePassport.swift, Passport.swift, PassportViews.swift |
| `PassportForm` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | Passport.swift, ArrivalMonitor.swift, LegCards.swift, PassportModel.swift, PassportViews.swift, QuizModel.swift |
| `PassportRequest` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | EnginePassport.swift, EngineRunner.swift |
| `PassportRules` | [AvalonKit/Sources/Model/PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | EnginePassport.swift |
| `PassportStamp` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | Passport.swift, PassportModel.swift, PassportViews.swift, VerifyViews.swift |
| `PaymentAccount` | [AvalonKit/Sources/Model/Payments.swift](../AvalonKit/Sources/Model/Payments.swift) | FlightList.swift, Payments.swift |
| `Proposal` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | EngineRunner.swift, FlightTower.swift, Manifest+Tower.swift, AppModel.swift, ProviderView.swift, TowerViews.swift |
| `QuizQuestion` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | QuizDraw.swift |
| `QuizSpec` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | QuizGrader.swift, QuizDraw.swift, FlightBuilderEditors.swift, QuizModel.swift |
| `RejectionReason` | [AvalonKit/Sources/Model/FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | FlightReviewView.swift |
| `ReplyKey` | [AvalonKit/Sources/Model/Manifest.swift](../AvalonKit/Sources/Model/Manifest.swift) | Manifest+Tower.swift |
| `Repository` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | Services.swift |
| `SettledItem` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | BoardViews.swift |
| `StampBasis` | [AvalonKit/Sources/Model/PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | Passport.swift |
| `StampRule` | [AvalonKit/Sources/Model/PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | - |
| `StatusChange` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | BoardViews.swift |
| `StorageGrant` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | FlightTower.swift, GroundCrew.swift, TowerViews.swift |
| `TankBudget` | [App/Tank.swift](../App/Tank.swift) | InstrumentsModel.swift |
| `TowerMember` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | - |
| `TrustProfile` | [AvalonKit/Sources/Model/Trust.swift](../AvalonKit/Sources/Model/Trust.swift) | TrustEngine.swift, TrustViews.swift |
| `TrustTier` | [AvalonKit/Sources/Model/Trust.swift](../AvalonKit/Sources/Model/Trust.swift) | TrustEngine.swift, TrustViews.swift |
| `WaitingAction` | [AvalonKit/Sources/Model/Orbit.swift](../AvalonKit/Sources/Model/Orbit.swift) | OrbitView.swift, LegCards.swift, OrbitScreen.swift, JourneyAdapters.swift, AvalonTVApp.swift |
| `WaitingOn` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | FlightBoard.swift |
| `WatchSignature` | [AvalonKit/Sources/Model/WatchSnapshot.swift](../AvalonKit/Sources/Model/WatchSnapshot.swift) | AvalonWatchApp.swift |
| `WatchSnapshot` | [AvalonKit/Sources/Model/WatchSnapshot.swift](../AvalonKit/Sources/Model/WatchSnapshot.swift) | WidgetBridge.swift, AvalonWatchApp.swift, AvalonWidgets.swift |
| `Waypoint` | [AvalonKit/Sources/Model/Models.swift](../AvalonKit/Sources/Model/Models.swift) | LegCards.swift |

## From a file to the maps

### AvalonKit/Sources/Engine

| File | What it does | Interactions |
|---|---|---|
| [DefaultEngines.swift](../AvalonKit/Sources/Engine/DefaultEngines.swift) | The three Engines that ship in the app: security, flight checks and delays. | I-11 |
| [DemoJourneys.swift](../AvalonKit/Sources/Engine/DemoJourneys.swift) | Builds the five demo journeys, each stuck in a different way. | I-36 |
| [EnginePassport.swift](../AvalonKit/Sources/Engine/EnginePassport.swift) | Turns an Engine's Passport rules into requests for Forms, and into earned Badges. | I-13, I-16 |
| [EngineRunner.swift](../AvalonKit/Sources/Engine/EngineRunner.swift) | Runs the Engines in order and limits what each may do. Engines only report; they never change a journey. | I-11, I-12 |
| [EngineTrust.swift](../AvalonKit/Sources/Engine/EngineTrust.swift) | The engine lock: only engine code that ships with Avalon may run. | I-12 |
| [FlightBoard.swift](../AvalonKit/Sources/Engine/FlightBoard.swift) | Works out each leg's line on the flight board, and what is holding it. | I-19 |
| [FlightPublisher.swift](../AvalonKit/Sources/Engine/FlightPublisher.swift) | Turns an approved built flight into hub content, and takes it out again. | I-03 |
| [FlightTower+Authority.swift](../AvalonKit/Sources/Engine/FlightTower+Authority.swift) | Asking for permission on a leg, and answering. Only a human answers. | I-20, I-21 |
| [FlightTower.swift](../AvalonKit/Sources/Engine/FlightTower.swift) | The only place a journey can change. Everyone proposes; a Captain or Co-Captain decides; everything is recorded. | I-06, I-07, I-10, I-11, I-12, I-37, I-38, I-39, I-42 |
| [GroundCrew.swift](../AvalonKit/Sources/Engine/GroundCrew.swift) | Carries out approved actions from a fixed list, checking access again at that moment. | I-22 |
| [HumanGate.swift](../AvalonKit/Sources/Engine/HumanGate.swift) | Checks that a person, not only a role or a program, confirmed a sensitive decision. | I-24 |
| [Manifest+Tower.swift](../AvalonKit/Sources/Engine/Manifest+Tower.swift) | Makes the snapshot a provider may see, and takes in their reply. | I-08, I-09 |
| [QuizGrader.swift](../AvalonKit/Sources/Engine/QuizGrader.swift) | Grades a quiz. The answer key stays with the Engine. | I-18 |
| [TrustEngine.swift](../AvalonKit/Sources/Engine/TrustEngine.swift) | Scores each airline in each hub from what this device recorded. | I-23 |

### AvalonKit/Sources/JetStream

| File | What it does | Interactions |
|---|---|---|
| [CrewCalls.swift](../AvalonKit/Sources/JetStream/CrewCalls.swift) | The call button: who is asked, in what order and for how long, who answered, and who missed a call. | I-44, I-45, I-46, I-47 |
| [DeviceTrust.swift](../AvalonKit/Sources/JetStream/DeviceTrust.swift) | Which of a person's devices get my messages. A new one waits until I allow it. | I-26, I-40 |
| [JetStream.swift](../AvalonKit/Sources/JetStream/JetStream.swift) | One message package: what kind it is and what it carries. | I-26, I-27 |
| [LoungeRooms.swift](../AvalonKit/Sources/JetStream/LoungeRooms.swift) | The rules of Lounges: who may invite, join, speak or remove, and what an arriving package may change. | I-27, I-28, I-29, I-30, I-32, I-33 |
| [SealedPackage.swift](../AvalonKit/Sources/JetStream/SealedPackage.swift) | Seals each message so only the recipient's devices can open it. | I-26, I-27 |

### AvalonKit/Sources/Model

| File | What it does | Interactions |
|---|---|---|
| [Authority.swift](../AvalonKit/Sources/Model/Authority.swift) | Requests for a human's permission, and what they unlock. | I-20, I-21 |
| [EventLog.swift](../AvalonKit/Sources/Model/EventLog.swift) | The permanent record of a journey. Each entry seals the one before it, so changes show. | - |
| [FlightDraft.swift](../AvalonKit/Sources/Model/FlightDraft.swift) | A flight while it is being built, and the Captain's reply to it. | I-01, I-03, I-04 |
| [FlightList.swift](../AvalonKit/Sources/Model/FlightList.swift) | The public list of an Airport's upcoming flights, as websites and the web widget read it, with its checks. | - |
| [FormContent.swift](../AvalonKit/Sources/Model/FormContent.swift) | What a Form can carry: media, questions, and a place to arrive at. | I-14, I-17 |
| [HubFile.swift](../AvalonKit/Sources/Model/HubFile.swift) | A hub file: who stands behind it, its hubs, airports, airlines and flights, and the checks before it is used. | I-05 |
| [Manifest.swift](../AvalonKit/Sources/Model/Manifest.swift) | The .avj file sent between a Captain and a provider. | I-08, I-09 |
| [Models.swift](../AvalonKit/Sources/Model/Models.swift) | The domain model: hubs, airports, airlines, flights, journeys, legs, people, proposals and records. | - |
| [Orbit.swift](../AvalonKit/Sources/Model/Orbit.swift) | Works out who has to act next on every leg, using the BTS3 rings. | I-19 |
| [PassportParts.swift](../AvalonKit/Sources/Model/PassportParts.swift) | The parts of a Passport: Forms, Stamps, Badges, Credentials and links. | I-13, I-14, I-16 |
| [PassportRules.swift](../AvalonKit/Sources/Model/PassportRules.swift) | The rules an Engine carries for Forms, Stamps, Badges and Credentials. | I-13, I-16 |
| [Payments.swift](../AvalonKit/Sources/Model/Payments.swift) | Payment links and tickets: what makes a link a Stripe payment link, and the code that proves a ticket is yours. | - |
| [QuizDraw.swift](../AvalonKit/Sources/Model/QuizDraw.swift) | Picks which quiz questions to ask, avoiding ones already used. | I-18 |
| [SampleCatalog.swift](../AvalonKit/Sources/Model/SampleCatalog.swift) | The hub files that ship with the app: HCS, and three fictional firms for the demo. | I-05 |
| [TowerError.swift](../AvalonKit/Sources/Model/TowerError.swift) | Why the tower refused something, in words for the person. | - |
| [Trust.swift](../AvalonKit/Sources/Model/Trust.swift) | An airline's trust tier in one hub. | I-23 |
| [Version.swift](../AvalonKit/Sources/Model/Version.swift) | The build, core and schema numbers. | - |
| [WatchSnapshot.swift](../AvalonKit/Sources/Model/WatchSnapshot.swift) | A small summary of journeys for the watch and the widgets. | I-34, I-35 |

### AvalonKit/Sources/Passport

| File | What it does | Interactions |
|---|---|---|
| [Passport.swift](../AvalonKit/Sources/Passport/Passport.swift) | The Passport itself: records what a person verified. It holds results, never rules. | I-13, I-14, I-15, I-16, I-21 |

### AvalonKit/Sources/Visuals

| File | What it does | Interactions |
|---|---|---|
| [BuildBadge.swift](../AvalonKit/Sources/Visuals/BuildBadge.swift) | The build number badge, and colors every app shares. | - |
| [InstrumentPanel.swift](../AvalonKit/Sources/Visuals/InstrumentPanel.swift) | Draws the Altitude chart and the dials. | I-19 |
| [InstrumentSurface.swift](../AvalonKit/Sources/Visuals/InstrumentSurface.swift) | Keeps the instruments dark in light mode, like a cockpit. | - |
| [JourneyVisuals.swift](../AvalonKit/Sources/Visuals/JourneyVisuals.swift) | Draws the route map, the altitude profile and the departures board. | I-19 |
| [OrbitView.swift](../AvalonKit/Sources/Visuals/OrbitView.swift) | Draws Orbit: waiting actions circling the destination on three rings. | I-19 |

### AvalonKit/Sources/YAML

| File | What it does | Interactions |
|---|---|---|
| [EngineFile.swift](../AvalonKit/Sources/YAML/EngineFile.swift) | Reads and writes an engine file. | I-12 |
| [FlightDraft+YAML.swift](../AvalonKit/Sources/YAML/FlightDraft+YAML.swift) | Reads and writes a built flight and the Captain's reply. | I-02, I-04 |
| [HubFile+YAML.swift](../AvalonKit/Sources/YAML/HubFile+YAML.swift) | Reads and writes a hub file. | I-05 |
| [LegacyKeys.swift](../AvalonKit/Sources/YAML/LegacyKeys.swift) | Lets files from build 7 and earlier still open, by translating old names. | - |
| [Manifest+YAML.swift](../AvalonKit/Sources/YAML/Manifest+YAML.swift) | Reads and writes an .avj file. | I-08, I-09 |

### AvalonKit/Sources/avalon-demo

| File | What it does | Interactions |
|---|---|---|
| [main.swift](../AvalonKit/Sources/avalon-demo/main.swift) | A command-line tour of the engine: one journey from start to finish, with no app. | - |

### App

| File | What it does | Interactions |
|---|---|---|
| [AddressBook.swift](../App/AddressBook.swift) | Business cards: show a firm's public card and, if the person wants, save it to their own contacts. | - |
| [AppModel.swift](../App/AppModel.swift) | The app's main state: the person's journeys, their Passport and Atlas, and every change routed through a FlightTower. | I-06, I-08, I-09, I-10, I-19 |
| [ArrivalMonitor.swift](../App/ArrivalMonitor.swift) | Notices when the person arrives at a place a Form names, within its time window, and opens that Form. | I-17 |
| [AuthorityViews.swift](../App/AuthorityViews.swift) | Screens for asking a human for permission, and for answering. | I-20, I-21 |
| [AvalonApp.swift](../App/AvalonApp.swift) | Where the app starts: the splash, first-run setup, the five tabs and app-wide alerts. | - |
| [BoardViews.swift](../App/BoardViews.swift) | The flight board, one leg's details, adding crew, changing a status, and the list of stops. | I-07, I-08, I-10, I-19, I-42 |
| [CrewBayViews.swift](../App/CrewBayViews.swift) | The call button in a Lounge, and what the crew sees in Crew Bay: open calls, whose turn it is, answering. | I-43, I-44, I-45, I-46, I-47 |
| [FindViews.swift](../App/FindViews.swift) | Find (Command-K) across hubs and journeys, and a hub's map of airports. | I-19 |
| [FlightBuilderEditors.swift](../App/FlightBuilderEditors.swift) | The forms for filling in a placed tile: a question, media, a quiz or a place. | I-01 |
| [FlightBuilderStore.swift](../App/FlightBuilderStore.swift) | Keeps the flights someone is building, sends one to a Captain, and records the reply. | I-01, I-02, I-04 |
| [FlightBuilderView.swift](../App/FlightBuilderView.swift) | The Flight Builder: drag tiles onto a flight path to design a service, with almost no typing. | I-01, I-02 |
| [FlightListStore.swift](../App/FlightListStore.swift) | Keeps the public flight lists prepared on this device, where each is published, and the lists being followed. | I-50 |
| [FlightListViews.swift](../App/FlightListViews.swift) | The screens for public flights: preparing and publishing a list, and seeing what an airport has coming up. | I-48, I-49, I-50, I-54, I-55 |
| [FlightReviewView.swift](../App/FlightReviewView.swift) | The Captain reads a flight someone built, then approves it into a hub or rejects it with a reason. | I-03 |
| [FormMediaViews.swift](../App/FormMediaViews.swift) | Plays the media on a Form and asks its questions. | I-14 |
| [HubLibrary.swift](../App/HubLibrary.swift) | The hub files on this device: install, replace, remove, and add a flight the Captain approved. | I-03, I-05 |
| [HubViews.swift](../App/HubViews.swift) | The Hub tab: providers, hubs, airports, airlines and flights, and where hub files are managed. | I-05, I-06 |
| [HumanCheck.swift](../App/HumanCheck.swift) | The "Confirm it's you" screen: drag the item, then Face ID, Touch ID or passcode signs it. | I-24 |
| [InstrumentsModel.swift](../App/InstrumentsModel.swift) | The Altitude screen: how complex the journey is, its dials, and plain advisories. | I-19 |
| [JetStream.swift](../App/JetStream.swift) | Messages between people: the account, this device's sealing key, Lounges, sending, and checking for new packages. | I-25, I-26, I-27, I-28, I-29, I-30, I-31, I-32, I-33, I-40, I-41, I-43, I-44, I-45, I-46, I-47, I-48, I-49, I-51, I-54, I-55 |
| [JourneyScreens.swift](../App/JourneyScreens.swift) | The different pictures of a journey, and the departures board. | I-19 |
| [LegCards.swift](../App/LegCards.swift) | The Route picture with a card for each leg: status, who it waits on, what it delivers, and Forms to sign. | I-14, I-19 |
| [LoungeViews.swift](../App/LoungeViews.swift) | The Lounge tab: the list of Lounges, invitations, the conversation, the people, and inviting. | I-28, I-29, I-30, I-31, I-32, I-33, I-40, I-41 |
| [NamePictures.swift](../App/NamePictures.swift) | The small picture next to every name: a photo when there is one, otherwise initials or an icon. | - |
| [OnboardingView.swift](../App/OnboardingView.swift) | First-run setup: create an account or sign in. | I-25 |
| [OrbitScreen.swift](../App/OrbitScreen.swift) | The Orbit screen: every waiting action, on the ring of whoever must act next. | I-19 |
| [PassportModel.swift](../App/PassportModel.swift) | The person's Passport in the app: receives requests from Engines, records answers, and imports engine files. | I-12, I-13, I-14, I-15, I-16, I-21 |
| [PassportViews.swift](../App/PassportViews.swift) | The Passport tab: Forms, Stamps, Badges, Credentials and links. | I-14 |
| [Payments.swift](../App/Payments.swift) | Connecting an airport's own Stripe, and the tickets bought on this device. | I-51, I-52, I-53 |
| [ProviderMap.swift](../App/ProviderMap.swift) | The Stops map: a pin for each leg whose airline has a public address. | I-19 |
| [ProviderView.swift](../App/ProviderView.swift) | Provider mode: an airline's crew reads the snapshot a Captain sent and sends an update back. | I-09, I-37 |
| [QuizModel.swift](../App/QuizModel.swift) | Quizzes on live journeys: checks answers, holds the leg after too many fails, and lets the pilot reset. | I-18 |
| [SavedFile.swift](../App/SavedFile.swift) | Reads and writes this app's files on the device so that a damaged or locked file is never overwritten. | - |
| [Services.swift](../App/Services.swift) | Connects Avalon to the iPhone's Files, Calendar and Notifications. | I-22 |
| [SplashView.swift](../App/SplashView.swift) | The opening screen, with the build number. | - |
| [Tank.swift](../App/Tank.swift) | Tank: the Captain's private budget for a journey. Never shared or sent. | I-19 |
| [TowerViews.swift](../App/TowerViews.swift) | The Tower tab: dashboard, inbox, documents, Atlas and settings, and the screen that starts a journey. | I-06, I-10, I-12, I-22, I-37, I-38, I-39, I-42 |
| [TrustViews.swift](../App/TrustViews.swift) | Provider trust: each airline's tier in each hub, always with its flight count. | I-23 |
| [VerifyViews.swift](../App/VerifyViews.swift) | "I did this": the person records something they completed without being asked. | I-15 |
| [WidgetBridge.swift](../App/WidgetBridge.swift) | Hands a small summary to the Home Screen widgets. | I-35 |

### Shared

| File | What it does | Interactions |
|---|---|---|
| [JourneyAdapters.swift](../Shared/JourneyAdapters.swift) | Turns journey data into what the pictures need. Shared by iPhone, iPad and Apple TV. | I-19 |
| [JourneyAdvisories.swift](../Shared/JourneyAdvisories.swift) | Plain, rule-based advisories about a journey. Never AI. | I-19 |

### TV

| File | What it does | Interactions |
|---|---|---|
| [AvalonTVApp.swift](../TV/AvalonTVApp.swift) | The Apple TV app: read-only boards, showing demo journeys for now. | I-36 |

### Watch

| File | What it does | Interactions |
|---|---|---|
| [AvalonWatchApp.swift](../Watch/AvalonWatchApp.swift) | The Apple Watch app: next legs, waiting actions, and saying yes to a Form. | I-34 |

### Widgets

| File | What it does | Interactions |
|---|---|---|
| [AvalonWidgets.swift](../Widgets/AvalonWidgets.swift) | Home Screen widgets: the next leg, and your moves. | I-35 |
