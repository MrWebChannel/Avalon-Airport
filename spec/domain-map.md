# Domain map v0.19 (builds 1 to 50)

The things Avalon is made of. **Each box has the same name as its Swift type**, so a box can be searched for in Xcode. The rules behind them are in [domain-model.md](domain-model.md); what happens between them is in the [interaction map](interaction-map.md); which file holds each one is in [code-map.md](code-map.md).

## 1. Journeys and the Passport

```mermaid
classDiagram
direction TB
HubIdentity "1" --> "1" HubFile : signs
HubFile "1" --> "*" Hub
HubFile "1" --> "*" HubPackage
HubPackage --> "*" Airport
HubPackage --> "*" JourneyTemplate
HubPackage --> "*" EngineDescriptor
Hub "1" --> "*" Airport : domains
Airport "1" --> "*" Airline : providers
Airport "1" --> "0..1" FlightList : public
FlightList "1" --> "*" FlightOffering
FlightOffering ..> BoardState : by the clock
FlightOffering ..> Flight : one occasion of
FlightList --> "0..1" PaymentAccount : the airport's own
FlightTicket --> FlightOffering : for
FlightTicket --> PaymentAccount : confirmed through
Airline "1" --> "*" Flight : services
Airline --> "0..1" BusinessContact : card
Airline --> "0..1" BusinessAddress
Flight "1" --> "*" FlightWaypoint
JourneyTemplate "1" --> "*" JourneyStep
JourneyStep --> "0..1" Flight
Journey "1" --> "1" Destination : heads to
Journey "1" --> "*" BoardingPass : legs
Journey "1" --> "*" TowerMember
BoardingPass "*" --> "0..1" Flight : flies
BoardingPass "1" --> "*" Waypoint : each delivers
BoardingPass "1" --> "*" Deliverable
BoardingPass "1" --> "*" SettledItem : done or waived
BoardingPass "1" --> "*" CrewMember
BoardingPass "1" --> "0..1" WaitingOn : held by
Journey ..> "*" WaitingAction : worked out
WaitingAction --> BTS3Ring
Journey ..> "0..1" AtlasEntry : when it arrives
Journey ..> JourneyInstruments : worked out
JourneyInstruments ..> "*" Advisory
Journey ..> "0..1" TankBudget : private
FlightDraft "1" --> "*" DraftWaypoint
DraftWaypoint "1" --> "1..*" DraftAction
DraftAction --> "0..1" QuizSpec
QuizSpec --> "*" QuizQuestion
FlightDraft ..> Flight : approved by a Captain
FlightReply ..> FlightDraft : answers
FlightReply --> "0..1" RejectionReason
EngineDescriptor --> "0..1" PassportRules
PassportRules --> "*" FormRule
PassportRules --> "*" StampRule
PassportRules --> "*" BadgeRule
PassportRules --> "*" CredentialRule
PassportRequest ..> PassportForm : becomes
Passport "1" --> "*" PassportForm
Passport "1" --> "*" PassportStamp
PassportStamp --> "0..1" StampBasis : rests on
Passport "1" --> "*" PassportBadge
Passport "1" --> "*" PassportCredential
Passport "1" --> "*" ManifestLink
PassportForm --> "0..1" FormMedia
PassportForm --> "*" FormQuestion
PassportForm --> "0..1" ArrivalSpec
WatchSnapshot ..> Journey : summary
WatchSignature ..> PassportForm : a yes on the watch

class Hub:::core
class HubIdentity:::core
class HubFile:::core
class HubPackage:::core
class FlightList:::core
class FlightOffering:::core
class BoardState:::core
class FlightTicket:::passport
class PaymentAccount:::core
class Airport:::core {
+brigadier
}
class Airline:::core {
+name is the practice
+firm once one signs on
}
class BusinessContact:::core
class BusinessAddress:::core
class Flight:::core
class FlightWaypoint:::core
class JourneyTemplate:::core
class JourneyStep:::core
class Journey:::core
class Destination:::core
class BoardingPass:::core {
one leg
}
class Waypoint:::core
class Deliverable:::core
class SettledItem:::core
class WaitingOn:::core
class TowerMember:::core
class CrewMember:::core
class AtlasEntry:::core
class WaitingAction:::orbit
class BTS3Ring:::orbit
class JourneyInstruments:::instruments
class Advisory:::instruments
class TankBudget:::instruments
class FlightDraft:::builder
class DraftWaypoint:::builder
class DraftAction:::builder
class QuizSpec:::builder
class QuizQuestion:::builder
class FlightReply:::builder
class RejectionReason:::builder
class EngineDescriptor:::passport
class PassportRules:::passport
class FormRule:::passport
class StampRule:::passport
class BadgeRule:::passport
class CredentialRule:::passport
class PassportRequest:::passport
class Passport:::passport
class PassportForm:::passport
class PassportStamp:::passport
class StampBasis:::passport
class PassportBadge:::passport
class PassportCredential:::passport
class ManifestLink:::passport
class FormMedia:::passport
class FormQuestion:::passport
class ArrivalSpec:::passport
class WatchSnapshot:::watch
class WatchSignature:::watch
classDef core fill:#A0C4FB,stroke:#6A8BBF,color:#14315E
classDef passport fill:#B8ACFB,stroke:#7D6DD4,color:#231266
classDef builder fill:#B3E65F,stroke:#84AC43,color:#2F440B
classDef orbit fill:#81E7DE,stroke:#25B6A9,color:#0E4343
classDef instruments fill:#FFB575,stroke:#CA7933,color:#542700
classDef watch fill:#FFC6C6,stroke:#E08080,color:#5E1414
```

## 2. Decisions, safety and messages

```mermaid
classDiagram
direction TB
FlightTower "1" *-- "1" Journey : the only writer
FlightTower --> "1" HumanGate : checks a person
FlightTower "1" --> "*" Proposal
FlightTower "1" --> "*" Credential
FlightTower "1" --> "*" StorageGrant
FlightTower "1" --> "*" Connector
FlightTower "1" *-- "1" EventLog
EventLog "1" --> "*" Event : hash chained
FlightTower ..> EngineDescriptor : runs
EngineDescriptor ..> "*" Finding : reports
Finding ..> "0..1" Proposal : may raise
Proposal --> "0..1" StatusChange
Proposal --> "0..1" DeliverableNotice
Proposal --> "*" ActionRequest
ActionRequest ..> ActionRecord : when carried out
StorageGrant --> Credential
StorageGrant --> Repository
Repository --> Connector
Manifest ..> Credential : filtered by
Manifest ..> Proposal : brings back
Manifest --> "1" ReplyKey : one per file
ReplyKey --> Credential
Proposal ..> Credential : arrived with
BoardingPass "1" --> "*" AuthorityRequest
AuthorityRequest --> AuthorityState
AuthorityRequest --> "0..1" RejectionReason
TrustProfile --> TrustTier
TrustProfile ..> Airline : per hub
HumanGate ..> HumanRequest : what is confirmed
HumanProof ..> HumanRequest : signs exactly this
LoungeBook "1" --> "*" LoungeRoom
LoungeRoom "1" --> "*" LoungeMember
LoungeRoom "1" --> "*" LoungeSuggestion
LoungeBook "1" --> "*" LoungeNotice : still to send
CrewCalls "1" --> "*" CrewCall
CrewCalls "1" --> "*" CallBoard : from the Captain
CallBoard "1" --> "*" CallRung : who answers
CrewCall "1" --> "*" CallRung : the ladder
CrewCall "1" --> "*" CallAnswer
CallRung --> CrewDuty
LoungeMember --> "0..1" CrewDuty : in Crew Bay
CrewCalls ..> LoungeRoom : a Crew Bay
CrewCalls ..> TrustTier : who answers
LoungeRoom ..> LoungeCard : as it travels
JetStreamPackage --> "0..1" LoungeCard
DeviceKey ..> JetStreamPackage : seals and opens
DeviceTrust ..> DeviceKey : accepts others
HumanGate ..> LoungeRoom : inviting and joining

class FlightTower:::core
class Journey:::core
class BoardingPass:::core
class Airline:::core
class Proposal:::core
class StatusChange:::core
class DeliverableNotice:::core
class ActionRequest:::core
class ActionRecord:::core
class Credential:::core
class StorageGrant:::core
class Repository:::core
class Connector:::core
class Manifest:::core
class ReplyKey:::core
class EventLog:::core
class Event:::core
class EngineDescriptor:::passport
class Finding:::passport
class AuthorityRequest:::trust
class AuthorityState:::trust
class RejectionReason:::trust
class TrustProfile:::trust
class TrustTier:::trust
class HumanGate:::safety
class HumanRequest:::safety
class HumanProof:::safety
class DeviceKey:::safety
class DeviceTrust:::safety
class JetStreamPackage:::lounge
class LoungeBook:::lounge
class LoungeRoom:::lounge
class LoungeMember:::lounge
class LoungeSuggestion:::lounge
class LoungeNotice:::lounge
class LoungeCard:::lounge
class CrewCalls:::lounge
class CrewCall:::lounge
class CallBoard:::lounge
class CallRung:::lounge
class CallAnswer:::lounge
class CrewDuty:::lounge
classDef core fill:#A0C4FB,stroke:#6A8BBF,color:#14315E
classDef passport fill:#B8ACFB,stroke:#7D6DD4,color:#231266
classDef trust fill:#FFE08A,stroke:#C9A53A,color:#4A3800
classDef safety fill:#FFC6C6,stroke:#E08080,color:#5E1414
classDef lounge fill:#81E7DE,stroke:#25B6A9,color:#0E4343
```

**Not in the code yet:** Customs between rooms, checking a ticket at the door, Apple Wallet, event page, and the Brigadier's override of a Captain's decisions. `Airport.brigadier` is a name only.
