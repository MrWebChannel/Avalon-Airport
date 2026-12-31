// Map
// Does: The screens for public flights: preparing and publishing a list, and seeing what an airport has coming up.
// Domain: FlightList, FlightOffering, BoardState, Airport, Airline
// Interactions: I-48, I-49, I-50, I-54, I-55

import SwiftUI
import UIKit
import Model
import Engine
import JetStream

// MARK: Whoever runs the airport

/// The list for one airport: its flights, what is public now, and the code for a website.
struct FlightListEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    let file: HubFile
    let airport: Airport
    @State private var editing: FlightOffering?
    @State private var working = false
    @State private var copied = false
    @State private var confirmRemove = false
    /// What the server says about this airport's right to publish.
    @State private var state: PublishState?
    @State private var live: FlightList?
    @State private var isOperator = false

    private var key: String { FlightListStore.key(file.id, airport) }
    private var draft: FlightListStore.Draft { model.flightLists.draft(key) }
    private var list: FlightList { FlightList(airport: airport, airlines: file.airlines(in: airport), offerings: draft.offerings, payments: draft.payments, at: Date()) }

    var body: some View {
        let list = list, draft = draft, problems = list.problems()
        let address = JetStream.flightListAddress(draft.listId)
        let changed = draft.publishedDigest != FlightListStore.digest(list)
        List {
            permission
            Section {
                if draft.offerings.isEmpty { Text("Add a flight with its date, place and price. Nothing is public until you publish.").foregroundStyle(.secondary) }
                ForEach(draft.offerings) { offering in
                    Button { editing = offering } label: { OfferingRow(offering: offering, airline: airlineName(offering), showsOver: true) }
                        .foregroundStyle(.primary)
                        // Build 50: the quick changes on the day. They go out with the next Publish.
                        .swipeActions(edge: .leading) {
                            Button(offering.status == .cancelled ? "Not cancelled" : "Cancelled") { change(offering) { $0.status = $0.status == .cancelled ? .open : .cancelled } }
                                .tint(offering.status == .cancelled ? .green : .red)
                            if offering.start != nil, offering.status != .cancelled {
                                Button(offering.delayedTo == nil ? "30 min late" : "+30 min") { change(offering) { $0.delayedTo = $0.startsAt?.addingTimeInterval(1_800) } }.tint(.orange)
                                if offering.delayedTo != nil { Button("On time") { change(offering) { $0.delayedTo = nil } }.tint(.green) }
                            }
                            Button(offering.isPrivate ? "Make public" : "Make private") { change(offering) { $0.visibility = $0.isPrivate ? .isPublic : .isPrivate } }.tint(.indigo)
                        }
                }
                .onDelete { rows in model.flightLists.edit(key) { $0.offerings.remove(atOffsets: rows) } }
                if !missing.isEmpty {
                    Button { addAll() } label: { Label(missing.count == 1 ? "Add \(missing[0].title)" : "Add all \(missing.count) flights of this airport", systemImage: "airplane.departure") }
                }
                Menu {
                    ForEach(file.airlines(in: airport)) { airline in
                        ForEach(file.flights(of: airline.id)) { flight in
                            Button(flight.title) { add(FlightOffering(airlineId: airline.id, title: flight.title, description: flight.description, url: flight.url)) }
                        }
                    }
                    Button("Something else") { add(FlightOffering(airlineId: airport.airlineIds.first, title: "")) }
                } label: { Label("Add a flight", systemImage: "plus.circle") }
            } header: {
                Text("Flights")
            } footer: {
                Text("Swipe a flight to the right to mark it late, cancelled or private, then publish the changes. Private flights stay on this device; the others become public. Leave out guests' names, and write \"address after booking\" for a private place.")
            }

            Section {
                if let problem = problems.first { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                if !jet.isSignedIn { Text("Set up your account in the Lounge tab first. Only that account can change the list later.").foregroundStyle(.secondary) }
                Button { publish(list, listId: draft.listId) } label: {
                    Label(working ? "Publishing…" : draft.publishedAt == nil ? "Publish" : "Publish the changes", systemImage: "globe")
                }
                .disabled(working || !mayPublish || !jet.isSignedIn || !problems.isEmpty || !changed || (list.flights.isEmpty && draft.publishedAt == nil))
                if let at = draft.publishedAt {
                    LabeledContent("Published") { Text(at, format: .dateTime.month().day().hour().minute()) }
                    if !changed { Label("Your websites show this list", systemImage: "checkmark.circle").foregroundStyle(.green) }
                    Button("Take it off the web", role: .destructive) { confirmRemove = true }.disabled(working)
                }
            } footer: {
                Text("You confirm the exact list before it goes out. Websites follow within a few minutes.")
            }

            Section {
                NavigationLink { PaymentSetupView(key: key, airport: airport) } label: {
                    LabeledContent { Text(draft.paymentsOn == true ? "Connected" : "Off") } label: { Label("Payments with Stripe", systemImage: "creditcard") }
                }
                if draft.paymentsOn != true, draft.offerings.contains(where: { StripeLink.isPayment($0.link) }) {
                    Text("Your Stripe links already work for paying. Connect Stripe so buyers also get a ticket in their Passport.").font(.footnote).foregroundStyle(.secondary)
                }
            }

            if draft.publishedAt != nil {
                Section {
                    Text(FlightList.widgetCode(for: address)).font(.caption.monospaced()).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy the code") { UIPasteboard.general.string = FlightList.widgetCode(for: address); copied = true }
                    ShareLink("Share the list's address", item: address)
                    Button("Copy the list") { UIPasteboard.general.string = (try? list.json()).map { String(decoding: $0, as: UTF8.self) } }
                } header: {
                    Text("For your website")
                } footer: {
                    Text("Paste the code once, in an HTML or Embed block. To change its look, or the wording for one website, use the flight widget page: choose \"Avalon\" there and paste the list. To show the list inside Avalon for everyone, put its address in your hub file as flightList.")
                }
            }
        }
        .navigationTitle("Flights on your website")
        .task { await refresh() }
        .refreshable { await refresh() }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { offering in
            OfferingEditorView(offering: offering, airlines: file.airlines(in: airport)) { changed in
                model.flightLists.edit(key) { draft in
                    if let i = draft.offerings.firstIndex(where: { $0.id == changed.id }) { draft.offerings[i] = changed } else { draft.offerings.append(changed) }
                }
            }
        }
        .confirmationDialog("Take the list off the web? Websites will say that flights couldn't be loaded, so remove the code there too.", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Take it off the web", role: .destructive) { unpublish(draft.listId) }
        }
        .alert("Flight list", isPresented: Binding(get: { model.flightLists.errorMessage != nil }, set: { if !$0 { model.flightLists.errorMessage = nil } })) {
            Button("OK") { model.flightLists.errorMessage = nil }
        } message: { Text(model.flightLists.errorMessage ?? "") }
    }

    private var mayPublish: Bool { state?.status == .approved && state?.airport_name == airport.name }

    /// Build 51: the right to publish. HCS asks like everyone else.
    @ViewBuilder private var permission: some View {
        Section {
            if jet.isSignedIn {
                switch state?.airport_name == airport.name ? state?.status : nil {
                case .approved?: Label("\(airport.name) may publish", systemImage: "checkmark.shield").foregroundStyle(.green)
                case .pending?: Label("Waiting for approval", systemImage: "hourglass")
                case .refused?:
                    Label("Not approved", systemImage: "xmark.shield").foregroundStyle(.orange)
                    Button("Ask again") { ask() }.disabled(working)
                case .suspended?: Label("Stopped by Avalon. This list is off the web.", systemImage: "hand.raised").foregroundStyle(.red)
                case nil: Button("Ask to publish as \(airport.name)") { ask() }.disabled(working)
                }
            }
            if isOperator { NavigationLink { PublishersView() } label: { Label("Airports asking to publish", systemImage: "person.badge.shield.checkmark") } }
            ForEach(draft.offerings.filter { (state?.oversold[$0.id] ?? 0) > 0 }) { offering in
                let extra = state?.oversold[offering.id] ?? 0
                Label("\(offering.title): \(extra) more sold than there were seats. Refund in Stripe or add seats.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if draft.publishedAt != nil, let live {
                ForEach(live.flights.filter { $0.seatsLeft != nil }) { flight in LabeledContent(flight.title, value: OfferingWords.seats(flight) ?? "") }
            }
        } header: {
            Text("Right to publish")
        } footer: {
            Text("The server checks this every time. Seats left go down by themselves when a ticket is paid through your connected Stripe.")
        }
    }

    /// Reads the right to publish and the board as the public sees it.
    private func refresh() async {
        guard jet.isSignedIn else { return }
        state = try? await jet.publishState(listId: draft.listId)
        isOperator = await jet.isPublishOperator()
        if state?.live == true { live = try? await model.flightLists.read(JetStream.flightListAddress(draft.listId)) }
    }

    /// Asks for the right to publish under this airport's name.
    private func ask() {
        let listId = draft.listId
        model.flightLists.edit(key) { $0.listId = listId }   // the request belongs to this address from now on
        working = true
        Task {
            do { _ = try await jet.askToPublish(listId: listId, name: airport.name); await refresh() }
            catch { model.flightLists.errorMessage = error.localizedDescription }
            working = false
        }
    }

    /// Flights this airport's airlines offer, including ones approved from the Flight Builder, that aren't on the list yet.
    private var missing: [Flight] {
        let there = Set(draft.offerings.map { "\($0.airlineId ?? "")/\($0.title)" })
        return file.airlines(in: airport).flatMap { file.flights(of: $0.id) }.filter { !there.contains("\($0.airlineId)/\($0.title)") }
    }

    /// Puts them all on the list, without a date. Nothing is public until it is published.
    private func addAll() {
        let new = missing.map { FlightOffering(airlineId: $0.airlineId, title: $0.title, description: $0.description, url: $0.url).cleaned() }
        model.flightLists.edit(key) { $0.offerings += new }
    }

    private func airlineName(_ offering: FlightOffering) -> String? { file.airlines(in: airport).first { $0.id == offering.airlineId }?.displayName }

    /// A quick change to one flight on the list.
    private func change(_ offering: FlightOffering, _ edit: @escaping (inout FlightOffering) -> Void) {
        model.flightLists.edit(key) { draft in
            if let i = draft.offerings.firstIndex(where: { $0.id == offering.id }) { edit(&draft.offerings[i]) }
        }
    }

    /// Opens a new flight. It joins the list when saved.
    private func add(_ offering: FlightOffering) { editing = offering }

    /// Asks for the confirmation, then publishes exactly what was confirmed.
    private func publish(_ list: FlightList, listId: String) {
        copied = false
        model.confirm(.publishFlights(list, to: JetStream.flightListAddress(listId).absoluteString, by: jet.myId ?? "")) { proof in
            working = true
            Task {
                do {
                    try await jet.publishFlights(list, listId: listId, proof: proof, gate: model.human)
                    model.flightLists.edit(key) { $0.listId = listId; $0.publishedAt = Date(); $0.publishedDigest = FlightListStore.digest(list) }
                    model.infoMessage = "Published \(list.flights.count) flight\(list.flights.count == 1 ? "" : "s")"
                } catch { model.flightLists.errorMessage = error.localizedDescription }
                await refresh()
                working = false
            }
        }
    }

    /// Removes the public file. The draft stays.
    private func unpublish(_ listId: String) {
        working = true
        Task {
            do {
                try await jet.unpublishFlights(listId: listId)
                model.flightLists.edit(key) { $0.publishedAt = nil; $0.publishedDigest = nil }
            } catch { model.flightLists.errorMessage = error.localizedDescription }
            working = false
        }
    }
}

/// One flight in a list.
struct OfferingRow: View {
    let offering: FlightOffering
    var airline: String?
    /// Marks flights that are over, for whoever prepares the list.
    var showsOver = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let airline { NamePicture(name: airline, size: 32, kind: .firm) }
            VStack(alignment: .leading, spacing: 2) {
                Text(offering.title.isEmpty ? "New flight" : offering.title).font(.headline)
                if offering.isPrivate { Label("Private, only here", systemImage: "lock").font(.caption).foregroundStyle(.secondary) }
                Text(OfferingWords.when(offering)).font(.subheadline)
                OfferingBoardLine(offering: offering)
                Text([airline, offering.place].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                if showsOver, offering.isOver(at: Date()) { Text("Over, no longer published").font(.caption).foregroundStyle(.orange) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let price = offering.price { Text(price).font(.subheadline.bold()) }
                if let state = OfferingWords.seats(offering) { Text(state).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

/// Build 50: on time, delayed, boarding or cancelled, and how long until boarding.
struct OfferingBoardLine: View {
    let offering: FlightOffering

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let state = offering.board(at: context.date)
            if state != .anyTime, !offering.isOver(at: context.date) {
                HStack(spacing: 6) {
                    Text(state.title).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 2)
                        .foregroundStyle(state == .delayed ? Color.black : Color.white).background(color(state), in: Capsule())
                    if let wait = offering.countdown(at: context.date) { Text(wait).font(.caption).foregroundStyle(.secondary) }
                }
                if offering.delayedTo != nil, state != .cancelled {
                    Text("Was \(OfferingWords.when(offering, planned: true))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func color(_ state: BoardState) -> Color {
        switch state {
        case .onTime, .anyTime: return Color(red: 0.04, green: 0.42, blue: 0.23)
        case .delayed: return Color(red: 1, green: 0.70, blue: 0)
        case .boarding, .underWay: return Color(red: 0.04, green: 0.34, blue: 0.76)
        case .cancelled: return Color(red: 0.70, green: 0.15, blue: 0.12)
        }
    }
}

/// Dates and seats in words, the same as the widget.
enum OfferingWords {
    /// "Thu, Jan 21, 6:30 PM PST", on the clock where it happens.
    static func when(_ o: FlightOffering, planned: Bool = false) -> String {
        guard let start = planned ? o.start : o.startsAt else { return "Start any time" }
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened).weekday(.abbreviated).timeZone(.specificName(.short))
        if let zone = o.timeZone.flatMap(TimeZone.init(identifier:)) { style.timeZone = zone }
        return start.formatted(style)
    }
    /// "3 seats left", "8 of 20 seats left" or "Full".
    static func seats(_ o: FlightOffering) -> String? {
        if o.status == .cancelled { return nil }   // the board line says so
        if o.status == .full || o.seatsLeft == 0 { return "Full" }
        if let left = o.seatsLeft, let seats = o.seats { return "\(left) of \(seats) seats left" }
        return o.seatsLeft.map { "\($0) seat\($0 == 1 ? "" : "s") left" }
    }
}

/// Edits one flight. Nothing is saved until Save.
struct OfferingEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var offering: FlightOffering
    let airlines: [Airline]
    let save: (FlightOffering) -> Void

    /// An optional text field as plain text.
    private func text(_ path: WritableKeyPath<FlightOffering, String?>) -> Binding<String> {
        Binding(get: { offering[keyPath: path] ?? "" }, set: { offering[keyPath: path] = $0.isEmpty ? nil : $0 })
    }
    private var zone: TimeZone { offering.timeZone.flatMap(TimeZone.init(identifier:)) ?? .current }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $offering.title)
                    if airlines.count > 1 {
                        Picker("Airline", selection: $offering.airlineId) { ForEach(airlines) { Text($0.displayName).tag(Optional($0.id)) } }
                    }
                    TextField("Description", text: text(\.description), axis: .vertical).lineLimit(2...8)
                }
                Section {
                    Toggle("Public", isOn: Binding(get: { !offering.isPrivate }, set: { offering.visibility = $0 ? .isPublic : .isPrivate }))
                } footer: {
                    Text(offering.isPrivate ? "This flight stays on this device." : "Everyone can see this flight once you publish.")
                }
                Section("When and where") {
                    Toggle("Has a date", isOn: Binding(get: { offering.start != nil }, set: { on in
                        let soon = Calendar.current.nextDate(after: Date().addingTimeInterval(6 * 86_400), matching: DateComponents(hour: 18, minute: 30), matchingPolicy: .nextTime) ?? Date()
                        offering.start = on ? soon : nil
                        offering.end = on ? soon.addingTimeInterval(5_400) : nil
                        offering.timeZone = on ? TimeZone.current.identifier : nil
                        offering.delayedTo = nil; offering.boardingMinutes = on ? 30 : nil
                    }))
                    if offering.start != nil {
                        DatePicker("Starts", selection: Binding(get: { offering.start ?? Date() }, set: { new in
                            // The length stays the same when the start moves.
                            if let start = offering.start, let end = offering.end { offering.end = new.addingTimeInterval(end.timeIntervalSince(start)) }
                            // A delay keeps its length too.
                            if let start = offering.start, let late = offering.delayedTo { offering.delayedTo = new.addingTimeInterval(late.timeIntervalSince(start)) }
                            offering.start = new
                        }))
                        DatePicker("Ends", selection: Binding(get: { offering.end ?? offering.start ?? Date() }, set: { offering.end = $0 }))
                        Picker("Boarding opens", selection: Binding(get: { offering.boardingMinutes ?? 0 }, set: { offering.boardingMinutes = $0 })) {
                            Text("At the start").tag(0)
                            ForEach(Array(Set([5, 10, 15, 30, 45, 60, 90, 120, offering.boardingMinutes ?? 0]).subtracting([0])).sorted(), id: \.self) { Text("\($0) min before").tag($0) }
                        }
                        Toggle("Delayed", isOn: Binding(get: { offering.delayedTo != nil }, set: { offering.delayedTo = $0 ? offering.start?.addingTimeInterval(1_800) : nil }))
                        if offering.delayedTo != nil {
                            DatePicker("New time", selection: Binding(get: { offering.delayedTo ?? Date() }, set: { offering.delayedTo = $0 }))
                        }
                        LabeledContent("Time zone", value: zone.localizedName(for: .generic, locale: .current) ?? zone.identifier)
                    } else {
                        Text("People can start any time, such as an online course.").font(.footnote).foregroundStyle(.secondary)
                    }
                    TextField("Place, such as Online", text: text(\.place))
                }
                .environment(\.timeZone, zone)
                Section {
                    TextField("Price, such as $45 or Free", text: text(\.price))
                    TextField("Seats in total (empty: not shown)", text: Binding(get: { offering.seats.map(String.init) ?? "" }, set: { offering.seats = Int($0) })).keyboardType(.numberPad)
                    TextField("Seats left", text: Binding(get: { offering.seatsLeft.map(String.init) ?? "" }, set: { offering.seatsLeft = Int($0) })).keyboardType(.numberPad)
                    Picker("Status", selection: Binding(get: { offering.status ?? .open }, set: { offering.status = $0 })) {
                        ForEach(OfferingStatus.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    link("Booking or payment link, https://", \.url)
                    TextField("Button, such as Book a seat", text: text(\.button))
                } header: { Text("Booking") }
                Section {
                    link("Video: YouTube, Vimeo or .mp4 link", \.video)
                    link("Picture link, https://", \.image)
                    if offering.image != nil { TextField("What the picture shows", text: text(\.imageAlt)) }
                } header: {
                    Text("Video and picture")
                } footer: {
                    Text("Links only. Without a picture, the widget draws one.")
                }
                let problems = offering.problems()
                if !problems.isEmpty { Section("To fix") { ForEach(problems, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) } } }
            }
            .navigationTitle(offering.title.isEmpty ? "New flight" : offering.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(offering.cleaned()); dismiss() }.disabled(!offering.problems().isEmpty) }
            }
        }
        .interactiveDismissDisabled()
    }

    private func link(_ prompt: String, _ path: WritableKeyPath<FlightOffering, String?>) -> some View {
        TextField(prompt, text: text(path)).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}

// MARK: Everyone else

/// What an airport has coming up, read from its public list.
struct UpcomingFlightsView: View {
    @Environment(AppModel.self) private var model
    let airport: Airport
    @State private var list: FlightList?
    @State private var problem: String?
    @State private var typed = ""

    var body: some View {
        List {
            if let list {
                let flights = list.upcoming(at: Date())
                if flights.isEmpty { Text("No upcoming flights right now.").foregroundStyle(.secondary) }
                ForEach(flights) { offering in
                    Section { OfferingCard(offering: offering, list: list, airport: airport) }
                }
            } else if model.flightLists.address(for: airport) != nil, problem == nil {
                ProgressView("Loading flights")
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            if FlightList.webAddress(airport.flightList) == nil {
                Section {
                    TextField("https://", text: $typed).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Use this address") { model.flightLists.follow(typed, for: airport); Task { await load() } }
                        .disabled(FlightList.webAddress(typed) == nil)
                } header: {
                    Text("Address of the flight list")
                } footer: {
                    Text("Ask \(airport.name) for it. Its hub file can also hold it, and then you don't need this.")
                }
            }
        }
        .navigationTitle("Upcoming flights")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { typed = model.flightLists.followed[airport.id] ?? ""; await load() }
    }

    private func load() async {
        guard let address = model.flightLists.address(for: airport) else { return }
        do {
            let latest = try await model.flightLists.read(address)
            list = latest; problem = nil
            model.tickets.follow(latest)   // a bought ticket shows a delay or a cancellation
        }
        catch is CancellationError {}
        catch { problem = error.localizedDescription }
    }
}

/// One upcoming flight, with its links.
struct OfferingCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let offering: FlightOffering
    let list: FlightList
    let airport: Airport
    @State private var soldOut: String?

    var body: some View {
        OfferingRow(offering: offering, airline: list.airlineName(offering))
        if let text = offering.description { Text(text).font(.subheadline) }
        if let video = FlightList.webAddress(offering.video) { Link(destination: video) { Label("Watch the video", systemImage: "play.rectangle") } }
        if let ticket = model.tickets.ticket(for: offering, in: list) {
            Label("\(ticket.status.title). Your ticket is in your Passport.", systemImage: "ticket").font(.subheadline)
        }
        if let soldOut { Text(soldOut).font(.subheadline).foregroundStyle(.orange) }
        if offering.canBook, StripeLink.isPayment(offering.link), list.payments != nil {
            // Build 49: a ticket starts here, then Stripe's own page takes the payment.
            Button { buy() } label: { Label(offering.button ?? "Buy a ticket", systemImage: "creditcard") }
            Text("You pay \(list.airport.name) on Stripe's page. Avalon never sees your card or your name.").font(.caption).foregroundStyle(.secondary)
        } else if offering.canBook, let link = offering.link {
            Link(destination: link) { Label(offering.button ?? "Book", systemImage: "ticket") }
        }
    }

    /// Build 51: looks at the board once more before sending someone to pay. If it can't be read, Stripe still can.
    private func buy() {
        soldOut = nil
        Task {
            if let address = model.flightLists.address(for: airport), let now = try? await model.flightLists.read(address),
               now.flights.first(where: { $0.id == offering.id })?.canBook != true {
                soldOut = "This flight just filled up or changed. Pull down to refresh."
                return
            }
            if let page = model.tickets.buy(offering, in: list) { openURL(page) }
        }
    }
}

/// Build 51, for operators: which airports may publish.
struct PublishersView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @State private var requests: [PublishRequest] = []
    @State private var problem: String?
    @State private var loaded = false

    var body: some View {
        List {
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            if loaded, requests.isEmpty { Text("No airport has asked yet.").foregroundStyle(.secondary) }
            ForEach(requests) { request in
                Section {
                    NameLine(name: request.airport_name).font(.headline)
                    LabeledContent("Asked by", value: request.username.map { "@\($0)" } ?? "an account without an @username")
                    LabeledContent("Now", value: words(request))
                    if request.status != .approved { Button("Approve") { decide(request, .approved) } }
                    if request.status == .pending { Button("Refuse", role: .destructive) { decide(request, .refused) } }
                    if request.status == .approved { Button("Stop publishing", role: .destructive) { decide(request, .suspended) } }
                }
            }
        }
        .navigationTitle("Who may publish").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    /// The status in words.
    private func words(_ r: PublishRequest) -> String {
        switch r.status {
        case .pending: return "Waiting for you"
        case .approved: return r.live ? "Approved, list on the web" : "Approved"
        case .refused: return "Refused"
        case .suspended: return "Stopped"
        }
    }

    private func load() async {
        do { requests = try await jet.publishRequests(); problem = nil } catch { problem = error.localizedDescription }
        loaded = true
    }

    /// Confirmed with Face ID, for exactly this airport and this answer.
    private func decide(_ request: PublishRequest, _ status: PublishStatus) {
        model.confirm(.decidePublisher(request.id, name: request.airport_name, status: status.rawValue, by: jet.myId ?? "")) { proof in
            Task {
                do { try await jet.decidePublisher(request, status: status, proof: proof, gate: model.human); await load() }
                catch { await load(); problem = error.localizedDescription }
            }
        }
    }
}
