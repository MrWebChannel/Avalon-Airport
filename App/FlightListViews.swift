// Map
// Does: The screens for public flights: preparing and publishing a list, and seeing what an airport has coming up.
// Domain: FlightList, FlightOffering, Airport, Airline
// Interactions: I-48, I-49, I-50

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

    private var key: String { FlightListStore.key(file.id, airport) }
    private var draft: FlightListStore.Draft { model.flightLists.draft(key) }
    private var list: FlightList { FlightList(airport: airport, airlines: file.airlines(in: airport), offerings: draft.offerings, payments: draft.payments, at: Date()) }

    var body: some View {
        let list = list, draft = draft, problems = list.problems()
        let address = JetStream.flightListAddress(draft.listId)
        let changed = draft.publishedDigest != FlightListStore.digest(list)
        List {
            Section {
                if draft.offerings.isEmpty { Text("Add a flight with its date, place and price. Nothing is public until you publish.").foregroundStyle(.secondary) }
                ForEach(draft.offerings) { offering in
                    Button { editing = offering } label: { OfferingRow(offering: offering, airline: airlineName(offering), showsOver: true) }
                        .foregroundStyle(.primary)
                }
                .onDelete { rows in model.flightLists.edit(key) { $0.offerings.remove(atOffsets: rows) } }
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
                Text("Everything here becomes public. Leave out guests' names, and write \"address after booking\" for a private place.")
            }

            Section {
                if let problem = problems.first { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                if !jet.isSignedIn { Text("Set up your account in the Lounge tab first. Only that account can change the list later.").foregroundStyle(.secondary) }
                Button { publish(list, listId: draft.listId) } label: {
                    Label(working ? "Publishing…" : draft.publishedAt == nil ? "Publish" : "Publish the changes", systemImage: "globe")
                }
                .disabled(working || !jet.isSignedIn || !problems.isEmpty || !changed || (list.flights.isEmpty && draft.publishedAt == nil))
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
                } header: {
                    Text("For your website")
                } footer: {
                    Text("Paste the code once, in an HTML or Embed block. To change its look, use the flight widget page with \"Pull them from a flight list on the web\". To show the list inside Avalon for everyone, put its address in your hub file as flightList.")
                }
            }
        }
        .navigationTitle("Flights on your website")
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

    private func airlineName(_ offering: FlightOffering) -> String? { file.airlines(in: airport).first { $0.id == offering.airlineId }?.displayName }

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
                Text(OfferingWords.when(offering)).font(.subheadline)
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

/// Dates and seats in words, the same as the widget.
enum OfferingWords {
    /// "Thu, Jan 21, 6:30 PM PST", on the clock where it happens.
    static func when(_ o: FlightOffering) -> String {
        guard let start = o.start else { return "Start any time" }
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened).weekday(.abbreviated).timeZone(.specificName(.short))
        if let zone = o.timeZone.flatMap(TimeZone.init(identifier:)) { style.timeZone = zone }
        return start.formatted(style)
    }
    /// "3 seats left", "Full" or "Cancelled".
    static func seats(_ o: FlightOffering) -> String? {
        if o.status == .cancelled { return "Cancelled" }
        if o.status == .full || o.seatsLeft == 0 { return "Full" }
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
                Section("When and where") {
                    Toggle("Has a date", isOn: Binding(get: { offering.start != nil }, set: { on in
                        let soon = Calendar.current.nextDate(after: Date().addingTimeInterval(6 * 86_400), matching: DateComponents(hour: 18, minute: 30), matchingPolicy: .nextTime) ?? Date()
                        offering.start = on ? soon : nil
                        offering.end = on ? soon.addingTimeInterval(5_400) : nil
                        offering.timeZone = on ? TimeZone.current.identifier : nil
                    }))
                    if offering.start != nil {
                        DatePicker("Starts", selection: Binding(get: { offering.start ?? Date() }, set: { new in
                            // The length stays the same when the start moves.
                            if let start = offering.start, let end = offering.end { offering.end = new.addingTimeInterval(end.timeIntervalSince(start)) }
                            offering.start = new
                        }))
                        DatePicker("Ends", selection: Binding(get: { offering.end ?? offering.start ?? Date() }, set: { offering.end = $0 }))
                        LabeledContent("Time zone", value: zone.localizedName(for: .generic, locale: .current) ?? zone.identifier)
                    } else {
                        Text("People can start any time, such as an online course.").font(.footnote).foregroundStyle(.secondary)
                    }
                    TextField("Place, such as Online", text: text(\.place))
                }
                .environment(\.timeZone, zone)
                Section {
                    TextField("Price, such as $45 or Free", text: text(\.price))
                    TextField("Seats left (empty: not shown)", text: Binding(get: { offering.seatsLeft.map(String.init) ?? "" }, set: { offering.seatsLeft = Int($0) })).keyboardType(.numberPad)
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
                    Section { OfferingCard(offering: offering, list: list) }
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
        do { list = try await model.flightLists.read(address); problem = nil }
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

    var body: some View {
        OfferingRow(offering: offering, airline: list.airlineName(offering))
        if let text = offering.description { Text(text).font(.subheadline) }
        if let video = FlightList.webAddress(offering.video) { Link(destination: video) { Label("Watch the video", systemImage: "play.rectangle") } }
        if let ticket = model.tickets.ticket(for: offering, in: list) {
            Label("\(ticket.status.title). Your ticket is in your Passport.", systemImage: "ticket").font(.subheadline)
        }
        if offering.canBook, StripeLink.isPayment(offering.link), list.payments != nil {
            // Build 49: a ticket starts here, then Stripe's own page takes the payment.
            Button { if let page = model.tickets.buy(offering, in: list) { openURL(page) } } label: { Label(offering.button ?? "Buy a ticket", systemImage: "creditcard") }
            Text("You pay \(list.airport.name) on Stripe's page. Avalon never sees your card or your name.").font(.caption).foregroundStyle(.secondary)
        } else if offering.canBook, let link = offering.link {
            Link(destination: link) { Label(offering.button ?? "Book", systemImage: "ticket") }
        }
    }
}
