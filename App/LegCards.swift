// Map
// Does: The Route picture with a card for each leg: status, who it waits on, what it delivers, and Forms to sign.
// Domain: BoardingPass, Waypoint, Deliverable, PassportForm, WaitingAction
// Interactions: I-14, I-19

import SwiftUI
import Model
import Visuals

// Build 24: the Route screen's lower third. Build 25 naming: the dots on the Route map are legs (one Flight
// each, one service from one airline); a Flight is made of waypoints; each waypoint delivers something, so
// every leg delivers. Every leg has a card: its status, who it waits on (BTS3 ring colour), and what it
// delivers, grouped by its waypoints when its Flight has them, plus its Passport Forms with a Sign button.
// Tap a leg on the map to bring its card to the front; step through the cards with the arrows.

/// Route map plus the leg cards, sharing one selection.
struct RouteWithCardsView: View {
    @Environment(AppModel.self) private var model
    let journey: Journey
    @State private var selectedId: String?

    var body: some View {
        let legs = model.legs(for: journey.id)
        let current = selectedId ?? defaultSelection
        let map = RouteMapView(legs: legs, destination: journey.destination.title, selectedId: current) { id in
            withAnimation(.snappy) { selectedId = id }
        }
        // Build 27: every leg as a card, stacked vertically; the selected one is open.
        let cards = LegCardColumn(journey: journey, selectedId: Binding(get: { current }, set: { selectedId = $0 }))
        // Landscape (wide): map left, cards right. Portrait: map on top, cards below.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                map.frame(minWidth: 540, idealWidth: 540, maxWidth: .infinity, minHeight: 420)
                cards.frame(minWidth: 540, idealWidth: 540, maxWidth: .infinity)
            }
            VStack(spacing: 14) {
                map.frame(minHeight: 320)
                cards
            }
        }
        .onChange(of: journey.id) { _, _ in selectedId = nil }
    }

    /// First the leg with a Form waiting on you, then one waiting on you, then the current one.
    private var defaultSelection: String? {
        let open = journey.boardingPasses.filter { !$0.status.isTerminal }
        let pendingForms = Set(model.passport.forms.filter { $0.status == .pending && $0.ref?.journeyId == journey.id }
            .compactMap { $0.ref?.boardingPassId })
        if let bp = open.first(where: { pendingForms.contains($0.id) }) { return bp.id }
        if let w = journey.waitingActions().first(where: { $0.ring == .inner }) { return w.boardingPassId }
        return open.first?.id ?? journey.boardingPasses.last?.id
    }
}

/// The cards one at a time, for narrow screens.
struct LegCardStack: View {
    @Environment(AppModel.self) private var model
    let journey: Journey
    @Binding var selectedId: String?

    private var passes: [BoardingPass] { journey.boardingPasses.filter { $0.status != .cancelled } }

    var body: some View {
        let passes = passes
        let index = passes.firstIndex { $0.id == selectedId } ?? 0
        if passes.isEmpty {
            EmptyView()
        } else {
            VStack(spacing: 8) {
                LegCard(journey: journey, pass: passes[index], number: index + 1, of: passes.count)
                    .id(passes[index].id)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    .background {
                        // The cards behind: slivers of the next two, like a stack.
                        ZStack {
                            ForEach([2, 1], id: \.self) { depth in
                                if index + depth < passes.count {
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill(AvalonPalette.navyLine)
                                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08)))
                                        .padding(.horizontal, CGFloat(depth) * 14)
                                        .offset(y: CGFloat(depth) * 9)
                                        .opacity(depth == 1 ? 0.9 : 0.6)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 18)
                HStack {
                    Button {
                        withAnimation(.snappy) { selectedId = passes[max(index - 1, 0)].id }
                    } label: { Label("Previous leg", systemImage: "chevron.left").labelStyle(.iconOnly) }
                    .disabled(index == 0)
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(Array(passes.enumerated()), id: \.element.id) { i, bp in
                            Circle()
                                .fill(i == index ? AvalonPalette.gold : Color.secondary.opacity(0.35))
                                .frame(width: 7, height: 7)
                                .overlay {
                                    if hasPendingForm(bp) && i != index {
                                        Circle().stroke(AvalonPalette.gold, lineWidth: 1.5).frame(width: 11, height: 11)
                                    }
                                }
                        }
                    }
                    Spacer()
                    Button {
                        withAnimation(.snappy) { selectedId = passes[min(index + 1, passes.count - 1)].id }
                    } label: { Label("Next leg", systemImage: "chevron.right").labelStyle(.iconOnly) }
                    .disabled(index == passes.count - 1)
                }
                .font(.title3.bold())
                .padding(.horizontal, 8)
            }
        }
    }

    private func hasPendingForm(_ bp: BoardingPass) -> Bool {
        model.passport.forms.contains { $0.status == .pending && $0.ref?.journeyId == journey.id && $0.ref?.boardingPassId == bp.id }
    }
}

/// Build 27: all legs in route order. Collapsed cards show one line each (status, who acts next in its
/// ring colour, an advisory flag); tapping one opens it and folds the rest.
struct LegCardColumn: View {
    @Environment(AppModel.self) private var model
    let journey: Journey
    @Binding var selectedId: String?

    var body: some View {
        let passes = journey.boardingPasses.filter { $0.status != .cancelled }
        let advisories = model.advisories(for: journey.id)
        let waiting = journey.waitingActions()
        VStack(spacing: 8) {
            ForEach(Array(passes.enumerated()), id: \.element.id) { i, bp in
                let advisory = advisories.first { $0.boardingPassId == bp.id }
                if bp.id == selectedId {
                    LegCard(journey: journey, pass: bp, number: i + 1, of: passes.count, advisory: advisory)
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                } else {
                    CollapsedLegCard(pass: bp, waiting: waiting.first { $0.boardingPassId == bp.id && $0.authorityId == nil }
                                     ?? waiting.first { $0.boardingPassId == bp.id },
                                     airline: journey.airline(bp.airlineId)?.displayName,
                                     trust: model.trust(airlineId: bp.airlineId, hubId: journey.hubId),
                                     hasPendingForm: model.passport.forms.contains { $0.status == .pending && $0.ref?.journeyId == journey.id && $0.ref?.boardingPassId == bp.id },
                                     advisory: advisory)
                        .onTapGesture { withAnimation(.snappy) { selectedId = bp.id } }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "flag.checkered").foregroundStyle(AvalonPalette.gold)
                Text("Destination · \(journey.destination.title)").font(.caption.bold())
                Spacer()
            }
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4])).foregroundStyle(.secondary))
        }
    }
}

/// A leg's card when it isn't the selected one.
struct CollapsedLegCard: View {
    let pass: BoardingPass
    let waiting: WaitingAction?
    let airline: String?
    /// Build 32: the operating airline's trust tier in this hub.
    var trust: TrustProfile? = nil
    let hasPendingForm: Bool
    let advisory: Advisory?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(pass.code).font(.caption.bold().monospaced())
                Text(pass.title).font(.subheadline.bold()).lineLimit(1)
                Spacer(minLength: 6)
                if advisory != nil { Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(AvalonPalette.gold) }
                LegStatusChip(status: pass.status)
            }
            HStack(spacing: 6) {
                if let waiting {
                    Circle().fill(OrbitColors.ring(waiting.ring)).frame(width: 8, height: 8)
                    NameLine(name: waiting.who, text: "Waiting on \(waiting.who)", size: 18).font(.caption).foregroundStyle(OrbitColors.ring(waiting.ring))
                } else {
                    NameLine(name: pass.kind == .customs ? "You" : (airline ?? ""), text: pass.kind == .customs ? "Your decision" : (airline ?? ""), size: 18).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 4)
                if let trust { TrustBadge(profile: trust, compact: true) }
                if hasPendingForm { Text("Form to sign").font(.caption2.bold()).foregroundStyle(AvalonPalette.gold) }
            }
        }
        .padding(12)
        .foregroundStyle(.white)
        .background(Color(red: 0.08, green: 0.12, blue: 0.17), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(hasPendingForm ? AvalonPalette.gold.opacity(0.7) : Color.white.opacity(0.12)))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .environment(\.colorScheme, .dark)
    }
}

/// A small label with the leg's status.
struct LegStatusChip: View {
    let status: FlightStatus
    var body: some View {
        let (text, color): (String, Color) = {
            switch status {
            case .landed, .closed: return ("LANDED", AvalonPalette.teal)
            case .cancelled: return ("CANCELLED", .gray)
            case .delayed: return ("DELAYED", AvalonPalette.red)
            case .holding: return ("HOLDING", AvalonPalette.red)
            case .boarding: return ("BOARDING", AvalonPalette.gold)
            case .departed, .inFlight: return ("IN FLIGHT", AvalonPalette.teal)
            case .proposed, .scheduled: return ("SCHEDULED", .white.opacity(0.75))
            }
        }()
        Text(text).font(.system(size: 10, weight: .heavy)).kerning(0.5).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .overlay(Capsule().stroke(color.opacity(0.7), lineWidth: 1))
    }
}

/// One leg: what it is, who has the next move, and what it delivers (by waypoint).
struct LegCard: View {
    @Environment(AppModel.self) private var model
    let journey: Journey
    let pass: BoardingPass
    let number: Int
    let of: Int
    /// Build 27: the first rule-based advisory for this leg, if any.
    var advisory: Advisory? = nil

    private var forms: [PassportForm] {
        model.passport.forms.filter { $0.ref?.journeyId == journey.id && $0.ref?.boardingPassId == pass.id }
    }
    private var received: [Deliverable] { journey.deliverables.filter { $0.boardingPassId == pass.id } }
    private var waiting: WaitingAction? {
        let all = journey.waitingActions().filter { $0.boardingPassId == pass.id }
        return all.first { $0.authorityId == nil } ?? all.first
    }

    var body: some View {
        let forms = forms
        let pendingForm = forms.contains { $0.status == .pending }
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider().overlay(Color.white.opacity(0.15))
            Text("DELIVERS").font(.caption2.bold()).kerning(1.5).foregroundStyle(.white.opacity(0.55))
            if pass.waypoints.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(expectedRows.enumerated()), id: \.offset) { _, row in deliverableRow(row.name, status: row.status) }
                    ForEach(extraReceived) { d in deliverableRow(d.title, status: d.status) }
                    ForEach(forms) { form in formRow(form) }
                    if expectedRows.isEmpty && extraReceived.isEmpty && forms.isEmpty {
                        Label("No deliverable recorded for this leg. Journeys started before build 24 don't carry their deliverables; start it again from the hub to see them.",
                              systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(AvalonPalette.gold)
                    }
                }
            } else {
                // Build 25: grouped by the Flight's waypoints.
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(pass.waypoints.enumerated()), id: \.element.id) { n, wp in
                        waypointSection(wp, number: n + 1, forms: forms)
                    }
                    let loose = forms.filter { f in !pass.waypoints.contains { formBelongs(f, to: $0) } }
                    let extra = extraReceived
                    if !loose.isEmpty || !extra.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ALSO ON THIS LEG").font(.caption2.bold()).foregroundStyle(.white.opacity(0.5))
                            ForEach(extra) { d in deliverableRow(d.title, status: d.status) }
                            ForEach(loose) { form in formRow(form) }
                        }
                    }
                }
            }
            // Build 31: authority requests on this leg.
            if let requests = pass.authority, !requests.isEmpty {
                Divider().overlay(Color.white.opacity(0.15))
                Text("AUTHORITY").font(.caption2.bold()).kerning(1.5).foregroundStyle(.white.opacity(0.55))
                ForEach(requests) { r in AuthorityRow(journeyId: journey.id, pass: pass, request: r) }
            }
            if let advisory {
                Divider().overlay(Color.white.opacity(0.15))
                Label {
                    Text(advisory.text).font(.caption)
                } icon: {
                    Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(AvalonPalette.gold)
                }
                .foregroundStyle(AvalonPalette.gold)
            }
            NavigationLink(value: pass.id) {
                Label("Open this flight", systemImage: "arrow.up.right.square").font(.caption.bold())
            }
            .tint(.white.opacity(0.8))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(Color(red: 0.11, green: 0.20, blue: 0.29), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(pendingForm ? AvalonPalette.gold : Color.white.opacity(0.15),
                                                           lineWidth: pendingForm ? 2 : 1))
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(pass.code) · LEG \(number) OF \(of)").font(.caption2.bold()).kerning(1)
                .foregroundStyle(.white.opacity(0.6))
            Text(pass.title).font(.headline)
            if let airline = journey.airline(pass.airlineId) {
                HStack(spacing: 8) {
                    NameLine(name: airline.displayName, size: 20).font(.caption).foregroundStyle(.white.opacity(0.7))
                    if let trust = model.trust(airlineId: pass.airlineId, hubId: journey.hubId) { TrustBadge(profile: trust) }
                }
            }
            HStack(spacing: 8) {
                statusChip
                if let eta = pass.eta {
                    Text(pass.status.isTerminal ? "Landed \(eta.formatted(.dateTime.month(.abbreviated).day()))"
                                                : "Due \(eta.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                if let original = pass.originalEta, let eta = pass.eta, eta > original, !pass.status.isTerminal {
                    Text("was \(original.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption).foregroundStyle(.white.opacity(0.5))
                }
            }
            if let waiting {
                HStack(spacing: 6) {
                    Circle().fill(OrbitColors.ring(waiting.ring)).frame(width: 9, height: 9)
                    NameLine(name: waiting.who, text: "Waiting on \(waiting.who) · \(waiting.ring.title)", size: 20).font(.caption)
                        .foregroundStyle(OrbitColors.ring(waiting.ring))
                }
            }
        }
    }

    private var statusChip: some View {
        let (text, color): (String, Color) = {
            switch pass.status {
            case .landed, .closed: return ("LANDED", AvalonPalette.teal)
            case .cancelled: return ("CANCELLED", .gray)
            case .delayed: return ("DELAYED", AvalonPalette.red)
            case .holding: return ("HOLDING", AvalonPalette.red)
            case .boarding: return ("BOARDING", AvalonPalette.gold)
            case .departed, .inFlight: return ("IN FLIGHT", AvalonPalette.teal)
            case .proposed, .scheduled: return ("SCHEDULED", .white.opacity(0.75))
            }
        }()
        return Text(text).font(.system(size: 10, weight: .heavy)).kerning(0.5).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .overlay(Capsule().stroke(color.opacity(0.7), lineWidth: 1))
    }

    // MARK: Waypoints (build 25)

    private func waypointSection(_ wp: Waypoint, number: Int, forms: [PassportForm]) -> some View {
        let rows = (wp.deliverables ?? []).map { name in (name, receivedStatus(name, waypoint: wp.title)) }
        let allIn = rows.allSatisfy { $0.1 == .filed || $0.1 == .reviewed || settled("\(wp.title): \($0.0)") != nil }
        let done = (!rows.isEmpty && allIn) || wp.reachedAt != nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(number)").font(.caption2.bold()).foregroundStyle(AvalonPalette.navy)
                    .frame(width: 20, height: 20)
                    .background(done ? AvalonPalette.teal : AvalonPalette.gold, in: RoundedRectangle(cornerRadius: 4).rotation(.degrees(45)))
                Text("WAYPOINT · \(wp.title.uppercased())").font(.caption2.bold()).kerning(0.8)
                    .foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in deliverableRow(row.0, status: row.1, settled: settled("\(wp.title): \(row.0)")) }
                ForEach(forms.filter { formBelongs($0, to: wp) }) { form in formRow(form) }
            }
            .padding(.leading, 28)
        }
    }

    /// Forms a built flight asks are titled "<waypoint>: <tile>".
    private func formBelongs(_ form: PassportForm, to wp: Waypoint) -> Bool {
        form.title.lowercased().hasPrefix(wp.title.lowercased() + ":")
    }

    private func receivedStatus(_ name: String, waypoint: String) -> DeliverableStatus? {
        let names = [name.lowercased(), "\(waypoint): \(name)".lowercased()]
        return received.first { names.contains($0.title.lowercased()) }?.status
    }

    // MARK: Deliverables

    /// The expected deliverables, each matched to one that arrived (by title) when it has.
    private var expectedRows: [(name: String, status: DeliverableStatus?)] {
        (pass.expectedDeliverables ?? []).map { name in
            (name, received.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }?.status)
        }
    }

    private var extraReceived: [Deliverable] {
        var expected = Set((pass.expectedDeliverables ?? []).map { $0.lowercased() })
        for wp in pass.waypoints {
            for d in wp.deliverables ?? [] { expected.insert(d.lowercased()); expected.insert("\(wp.title): \(d)".lowercased()) }
        }
        return received.filter { !expected.contains($0.title.lowercased()) }
    }

    /// Build 44: a promised item the Captain marked done or waived.
    private func settled(_ name: String) -> SettledItem? {
        pass.settled?.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }
    }

    @ViewBuilder private func deliverableRow(_ name: String, status: DeliverableStatus?, settled item: SettledItem? = nil) -> some View {
        if status == nil, let item = item ?? settled(name) {
            HStack(spacing: 10) {
                Image(systemName: item.outcome == .done ? "checkmark.circle.fill" : "minus.circle").foregroundStyle(AvalonPalette.teal).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.subheadline)
                    if let reason = item.reason { Text(reason).font(.caption2).foregroundStyle(.white.opacity(0.6)) }
                }
                Spacer(minLength: 6)
                Text(item.outcome == .done ? "Done" : "Waived").font(.caption.bold()).foregroundStyle(AvalonPalette.teal)
            }
        } else {
            documentRow(name, status: status)
        }
    }

    private func documentRow(_ name: String, status: DeliverableStatus?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: status == nil ? "shippingbox" : (status == .filed ? "checkmark.circle.fill" : "tray.and.arrow.down"))
                .foregroundStyle(status == .filed ? AvalonPalette.teal : .white.opacity(0.8))
                .frame(width: 22)
            Text(name).font(.subheadline)
            Spacer(minLength: 6)
            Text(statusText(status)).font(.caption.bold())
                .foregroundStyle(status == nil ? .white.opacity(0.5) : (status == .filed ? AvalonPalette.teal : AvalonPalette.gold))
        }
    }

    private func statusText(_ s: DeliverableStatus?) -> String {
        switch s {
        case nil: return pass.status.isTerminal ? "Not recorded" : "Expected"
        case .sent: return "Sent"
        case .received: return "Received"
        case .reviewed: return "Reviewed"
        case .filed: return "Filed"
        }
    }

    private func formRow(_ form: PassportForm) -> some View {
        HStack(spacing: 10) {
            Image(systemName: form.arrival != nil ? "mappin.and.ellipse"
                  : form.media.map { _ in "play.rectangle" } ?? (form.questions?.isEmpty == false ? "checklist" : "signature"))
                .foregroundStyle(AvalonPalette.gold).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(form.title).font(.subheadline)
                if form.quizLocked == true {
                    Text("Quiz locked: waiting on the pilot").font(.caption2).foregroundStyle(AvalonPalette.red)
                }
                if form.arrival != nil { ArrivalDetails(form: form, legDue: pass.eta) }
            }
            Spacer(minLength: 6)
            switch form.status {
            case .pending:
                Button("Sign") { model.presentedFormId = form.id }
                    .buttonStyle(.borderedProminent).tint(AvalonPalette.gold).foregroundStyle(AvalonPalette.navy)
                    .font(.caption.bold())
            case .verified:
                Label("Stamped", systemImage: "checkmark.seal.fill").font(.caption.bold()).foregroundStyle(AvalonPalette.teal)
            case .declined:
                Text("Declined").font(.caption.bold()).foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(8)
        .background(form.status == .pending ? AvalonPalette.gold.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Build 26: an arrival Form's place, appointment time (sets the window) and state.
struct ArrivalDetails: View {
    @Environment(AppModel.self) private var model
    let form: PassportForm
    let legDue: Date?

    var body: some View {
        if let spec = form.arrival {
            VStack(alignment: .leading, spacing: 4) {
                Text(spec.address).font(.caption).foregroundStyle(.white.opacity(0.75))
                if form.status == .pending {
                    HStack(spacing: 6) {
                        if let time = form.appointmentAt {
                            DatePicker("Appointment", selection: Binding(get: { time }, set: { model.setAppointment(formId: form.id, at: $0) }))
                                .labelsHidden().datePickerStyle(.compact)
                            Button("Clear") { model.setAppointment(formId: form.id, at: nil) }.font(.caption2)
                        } else {
                            Button {
                                model.setAppointment(formId: form.id, at: suggestedTime)
                            } label: { Label("Set appointment time", systemImage: "clock").font(.caption.bold()) }
                        }
                    }
                    Text(stateLine(spec)).font(.caption2).foregroundStyle(stateColor)
                } else if let arrived = form.arrivedAt {
                    Text("Arrived \(arrived.formatted(date: .omitted, time: .shortened))").font(.caption2).foregroundStyle(AvalonPalette.teal)
                }
            }
        }
    }

    /// The leg's due day at 9:00, or the next hour.
    private var suggestedTime: Date {
        let cal = Calendar.current
        if let legDue, let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: legDue), nine > Date() { return nine }
        return cal.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date()
    }

    private var stateColor: Color {
        if form.arrivalMissed(legDue: legDue) { return AvalonPalette.red }
        return form.arrivedAt != nil ? AvalonPalette.teal : .white.opacity(0.55)
    }

    private func stateLine(_ spec: ArrivalSpec) -> String {
        if let arrived = form.arrivedAt { return "Your phone noticed you arrive at \(arrived.formatted(date: .omitted, time: .shortened)). Confirm with Sign." }
        if form.arrivalMissed(legDue: legDue) { return "Your phone didn't notice you arrive, and the window has closed. Sign records it as your own report." }
        let within = "within \(spec.radiusMeters) m"
        guard let w = form.arrivalWindow(legDue: legDue) else { return "Set the appointment time to arm the arrival check (\(within))." }
        let range = "\(w.start.formatted(date: .abbreviated, time: .shortened)) to \(w.end.formatted(date: .omitted, time: .shortened))"
        return form.appointmentAt == nil
            ? "Arrival check armed all day \(w.start.formatted(date: .abbreviated, time: .omitted)), \(within). Set the time to narrow it."
            : "Arrival check armed \(range) (\(ArrivalSpec.windowLabel(spec.windowMinutes)) either side), \(within)."
    }
}
