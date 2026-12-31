// Map
// Does: Connecting an airport's own Stripe, and the tickets bought on this device.
// Domain: FlightTicket, PaymentAccount
// Interactions: I-51, I-52, I-53

import Foundation
import Observation
import SwiftUI
import UIKit
import Model
import JetStream

// Build 49. HCS sets this up exactly like any other airport. There is no Stripe key anywhere in Avalon.

/// Tickets on this device. They aren't part of any journey and are never sent.
@Observable
final class TicketStore {
    private(set) var tickets: [FlightTicket] = []
    var errorMessage: String?
    private var fileURL: URL { URL.documentsDirectory.appending(path: "avalon-tickets.json") }

    init() { tickets = SavedFile.loadJSON([FlightTicket].self, from: fileURL) ?? [] }

    /// My latest ticket for a flight, unless it was refunded.
    func ticket(for offering: FlightOffering, in list: FlightList) -> FlightTicket? {
        tickets.last { $0.offering.id == offering.id && $0.account == list.payments && $0.status != .refunded }
    }

    /// Starts a ticket, or picks up the unpaid one, and returns the page to pay on.
    /// Interaction I-52: Buy a ticket.
    func buy(_ offering: FlightOffering, in list: FlightList) -> URL? {
        // An unpaid ticket is reused only for exactly the same offer.
        if let open = tickets.last(where: { $0.offering.id == offering.id && $0.offering.url == offering.url && $0.offering.price == offering.price && $0.account == list.payments && $0.status == .started }) { return open.paymentPage }
        guard let ticket = FlightTicket(for: offering, in: list, at: Date()), let page = ticket.paymentPage else { errorMessage = "This flight can't be paid for here."; return nil }
        tickets.append(ticket)
        // Not saved means the proof could be lost, so nobody is sent off to pay.
        guard save() else { tickets.removeLast(); return nil }
        return page
    }

    /// Asks the server about tickets that can still change.
    /// Interaction I-53: Check a ticket.
    @MainActor
    func refresh(_ jet: JetStream) async {
        for ticket in tickets where ticket.status != .refunded && ticket.offering.isOver(at: Date().addingTimeInterval(-30 * 86_400)) == false {
            guard let answer = try? await jet.ticketStatus(ticket), let i = tickets.firstIndex(where: { $0.id == ticket.id }) else { continue }
            tickets[i].update(status: answer.status, test: answer.test, at: Date())
        }
        if !tickets.isEmpty { save() }
    }

    /// Build 50: brings delays and cancellations from the airport's list to the tickets for its flights.
    func follow(_ list: FlightList) {
        var changed = false
        for i in tickets.indices where tickets[i].account == list.payments {
            guard let latest = list.flights.first(where: { $0.id == tickets[i].offering.id }), latest != tickets[i].offering else { continue }
            tickets[i].follow(latest); changed = true
        }
        if changed { save() }
    }

    /// Removes an unpaid ticket, or one that is over.
    func remove(_ ticket: FlightTicket) { tickets.removeAll { $0.id == ticket.id }; save() }

    @discardableResult
    private func save() -> Bool {
        do { try SavedFile.writeJSON(tickets, to: fileURL, options: .completeFileProtection); return true }
        catch { errorMessage = "Your tickets couldn't be saved. \(error.localizedDescription)"; return false }
    }
}

/// Tickets in the Passport tab.
struct TicketsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if !model.tickets.tickets.isEmpty {
            Section {
                ForEach(model.tickets.tickets.reversed()) { ticket in
                    NavigationLink { TicketView(ticketId: ticket.id) } label: { TicketRow(ticket: ticket) }
                }
            } header: { Text("Tickets") } footer: { Text("Kept on this device. Deleting Avalon deletes them.") }
            // Back from Stripe's page, or opened again later.
            .task(id: scenePhase) { if scenePhase == .active { await model.tickets.refresh(jet) } }
        }
    }
}

/// One ticket in the list.
struct TicketRow: View {
    let ticket: FlightTicket
    var body: some View {
        HStack(spacing: 12) {
            NamePicture(name: ticket.airline ?? ticket.host, size: 32, kind: .firm)
            VStack(alignment: .leading, spacing: 2) {
                Text(ticket.offering.title).font(.headline)
                Text(OfferingWords.when(ticket.offering)).font(.caption).foregroundStyle(.secondary)
                OfferingBoardLine(offering: ticket.offering)
            }
            Spacer()
            TicketBadge(ticket: ticket)
        }
    }
}

/// Paid, not paid yet or refunded, and whether it was only practice.
struct TicketBadge: View {
    let ticket: FlightTicket
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Label(ticket.status.title, systemImage: symbol).font(.caption.bold()).foregroundStyle(color)
            if ticket.isTest { Text("Practice").font(.caption2).foregroundStyle(.orange) }
        }
    }
    private var symbol: String { ticket.status == .paid ? "checkmark.seal.fill" : ticket.status == .refunded ? "arrow.uturn.backward" : "clock" }
    private var color: Color { ticket.status == .paid ? .green : .secondary }
}

/// One ticket, with what can still be done about it.
struct TicketView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    let ticketId: String
    @State private var checking = false

    var body: some View {
        if let ticket = model.tickets.tickets.first(where: { $0.id == ticketId }) {
            List {
                Section {
                    TicketRow(ticket: ticket)
                    LabeledContent("From") { NameLine(name: ticket.host) }
                    if let place = ticket.offering.place { LabeledContent("Place", value: place) }
                    if let price = ticket.offering.price { LabeledContent("Price", value: price) }
                }
                Section {
                    if ticket.status == .started, let page = ticket.paymentPage { Button("Go to the payment page") { openURL(page) } }
                    Button(checking ? "Checking…" : "Check again") { checking = true; Task { await model.tickets.refresh(jet); checking = false } }.disabled(checking)
                    if let at = ticket.checkedAt { LabeledContent("Last checked") { Text(at, format: .dateTime.month().day().hour().minute()) } }
                } footer: {
                    Text(ticket.status == .started ? "After paying, this can take a minute. If it stays like this, \(ticket.host) can find your payment in Stripe." : "For a receipt or a refund, contact \(ticket.host).")
                }
                if ticket.status != .paid || ticket.offering.isOver(at: Date()) {
                    Button("Remove this ticket", role: .destructive) { model.tickets.remove(ticket); dismiss() }
                }
            }
            .navigationTitle("Ticket").navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("This ticket was removed", systemImage: "ticket")
        }
    }
}

// MARK: Whoever runs the airport

/// Connects one airport to its own Stripe account.
struct PaymentSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    let key: String
    let airport: Airport
    @State private var secret = ""
    @State private var working = false
    @State private var copied = false
    @State private var problem: String?
    @State private var lastNotice: Date?
    @State private var confirmRemove = false

    private var draft: FlightListStore.Draft { model.flightLists.draft(key) }
    private static let events = "checkout.session.completed\ncheckout.session.async_payment_succeeded\ncharge.refunded"

    var body: some View {
        List {
            Section {
                LabeledContent("Stripe", value: draft.paymentsOn == true ? "Connected" : "Not connected")
                if draft.paymentsOn == true {
                    LabeledContent("Last notice from Stripe") { if let lastNotice { Text(lastNotice, format: .dateTime.month().day().hour().minute()) } else { Text("None yet") } }
                }
            } footer: {
                Text("\(airport.name) uses its own Stripe account. The money goes straight there. Avalon has no Stripe key, takes no cut and never sees who paid.")
            }
            if !jet.isSignedIn {
                Text("Set up your account in the Lounge tab first.").foregroundStyle(.secondary)
            } else if let id = draft.paymentId {
                Section("1. In Stripe, make a payment link") {
                    Text("One per flight. Put it in the flight's \"Booking or payment link\". Start in Stripe's test mode: those links begin with buy.stripe.com/test_ and move no money.")
                }
                Section {
                    Text(JetStream.noticeAddress(id).absoluteString).font(.caption.monospaced()).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy the address") { UIPasteboard.general.string = JetStream.noticeAddress(id).absoluteString; copied = true }
                    Text(Self.events).font(.caption.monospaced()).textSelection(.enabled)
                } header: {
                    Text("2. Add a webhook with this address and these three events")
                } footer: { Text("In Stripe: Developers, Webhooks. A webhook is how Stripe tells Avalon that a ticket was paid. Test mode and live mode each need their own.") }
                Section {
                    SecureField("whsec_…", text: $secret).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(working ? "Saving…" : draft.paymentsOn == true ? "Replace the signing secret" : "Connect") { connect(id) }
                        .disabled(working || !secret.trimmingCharacters(in: .whitespaces).hasPrefix("whsec_"))
                } header: {
                    Text("3. Paste the webhook's signing secret")
                } footer: {
                    Text("It starts with whsec_. It goes to the server, is encrypted there, and isn't kept on this device. It can only check notices; it can't move money. Never paste a key that starts with sk_ or rk_ here.")
                }
                if draft.paymentsOn == true {
                    Section {
                        Text("Publish your flight list again so buyers get tickets.")
                        Button("Disconnect Stripe", role: .destructive) { confirmRemove = true }.disabled(working)
                    }
                }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
        }
        .navigationTitle("Payments with Stripe").navigationBarTitleDisplayMode(.inline)
        .task {
            if draft.paymentId == nil { model.flightLists.edit(key) { $0.paymentId = UUID().uuidString.lowercased() } }
            await refresh()
        }
        .refreshable { await refresh() }
        .confirmationDialog("Disconnect? Tickets already sold can no longer be checked in Avalon. Payments in Stripe aren't changed.", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Disconnect Stripe", role: .destructive) { disconnect() }
        }
    }

    private func connect(_ id: String) {
        working = true; problem = nil
        Task {
            do {
                try await jet.connectPayments(id, signingSecret: secret)
                secret = ""
                model.flightLists.edit(key) { $0.paymentsOn = true }
            } catch { problem = error.localizedDescription }
            working = false
        }
    }

    private func disconnect() {
        guard let id = draft.paymentId else { return }
        working = true; problem = nil
        Task {
            do { try await jet.disconnectPayments(id); model.flightLists.edit(key) { $0.paymentsOn = false } }
            catch { problem = error.localizedDescription }
            working = false
        }
    }

    /// Asks the server, so this screen is right on every device of the account.
    private func refresh() async {
        guard jet.isSignedIn, let id = draft.paymentId, draft.paymentsOn == true, let state = try? await jet.paymentsStatus(id) else { return }
        lastNotice = state.lastNotice
        if !state.connected { model.flightLists.edit(key) { $0.paymentsOn = false } }
    }
}
