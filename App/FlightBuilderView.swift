// Map
// Does: The Flight Builder: drag tiles onto a flight path to design a service, with almost no typing.
// Domain: FlightDraft, DraftWaypoint, DraftAction
// Interactions: I-01, I-02

import SwiftUI
import Model
import Visuals

// Build 16: Flight Builder. Tiles live in a tray at the bottom; drag them up onto the flight path.
// iPhone: a vertical line, destination at the top. iPad: a curved path, like the Route Map.
// Waypoints take Form actions. Tap a placed tile to fill in details; drag a placed tile to the tray to remove it.
// Build 24: a waypoint marks something delivered, not time passing. A new waypoint must get its first tile
// right away (the tray switches to deliverables and the waypoint pulses; leave without one and it goes),
// its last tile can't be removed without replacing it or deleting the waypoint, and a flight with an empty
// waypoint can't be sent.

extension DraftActionKind {
    var symbol: String {
        switch self {
        case .ask: return "questionmark"
        case .media: return "play.fill"
        case .document: return "doc.text"
        case .answers: return "pencil"
        case .quiz: return "checklist"
        case .authorize: return "key.fill"
        case .verify: return "checkmark.seal.fill"
        case .arrive: return "mappin.and.ellipse"
        }
    }
}

/// What a drag carries: a new tile from the tray, or a placed waypoint or action.
enum BuilderPayload {
    case newWaypoint
    case newAction(DraftActionKind)
    case waypoint(String)
    case action(waypointId: String, actionId: String)

    var text: String {
        switch self {
        case .newWaypoint: return "new:waypoint"
        case .newAction(let k): return "new:\(k.rawValue)"
        case .waypoint(let id): return "wp:\(id)"
        case .action(let w, let a): return "act:\(w):\(a)"
        }
    }

    init?(_ text: String) {
        let parts = text.split(separator: ":", maxSplits: 2).map(String.init)
        switch parts.first {
        case "new" where parts.count == 2:
            if parts[1] == "waypoint" { self = .newWaypoint }
            else if let k = DraftActionKind(rawValue: parts[1]) { self = .newAction(k) }
            else { return nil }
        case "wp" where parts.count == 2: self = .waypoint(parts[1])
        case "act" where parts.count == 3: self = .action(waypointId: parts[1], actionId: parts[2])
        default: return nil
        }
    }
}

/// Which tile is open for editing.
struct BuilderEdit: Identifiable {
    var waypointId: String
    var actionId: String?
    var id: String { waypointId + (actionId ?? "") }
}

// MARK: - List of drafts

/// The list of flights being built on this device.
struct FlightDraftsView: View {
    @Environment(AppModel.self) private var model
    @State private var openId: String?

    var body: some View {
        let store = model.drafts
        List {
            Section {
                Button {
                    let name = model.journey?.members.first { $0.role == .captain }?.displayName ?? "Pilot"
                    openId = store.create(author: name).id
                } label: {
                    Label("New flight", systemImage: "plus.circle.fill").font(.headline)
                }
            } footer: {
                Text("Flights you build stay on this device until you send one to a Captain. The Captain approves it into a hub (the HCS hub for now).")
            }
            if !store.drafts.isEmpty {
                Section("Your flights") {
                    ForEach(store.drafts) { d in
                        NavigationLink { FlightBuilderView(draftId: d.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.title).font(.headline)
                                Text("\(d.waypoints.count) waypoints · \(d.actionCount) deliverables · \(d.status.label)")
                                    .font(.caption).foregroundStyle(.secondary)
                                if d.status == .rejected, let r = d.reply {
                                    Text("Rejected: \(r.reason?.rawValue ?? "no reason")\(r.note.map { " · \($0)" } ?? "")")
                                        .font(.caption).foregroundStyle(.red).lineLimit(2)
                                }
                            }
                        }
                    }
                    .onDelete { idx in idx.map { store.drafts[$0].id }.forEach(store.delete) }
                }
            }
        }
        .navigationTitle("Flight Builder")
        .toolbar { if !model.drafts.drafts.isEmpty { EditButton() } }
        .navigationDestination(item: $openId) { id in FlightBuilderView(draftId: id) }
    }
}

// MARK: - Builder

/// The builder for one flight: the path, the tray of tiles, and Send.
struct FlightBuilderView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let draftId: String
    @State private var draft: FlightDraft?
    @State private var editing: BuilderEdit?
    @State private var share: ShareItem?
    @State private var trayTargeted = false
    /// The waypoint a tapped tray tile is added to (the last waypoint tapped, or the last one).
    @State private var selectedWaypointId: String?
    @State private var confirmDelete = false
    /// Build 24: the new waypoint still waiting for its first deliverable.
    @State private var pendingWaypointId: String?
    /// Build 24: someone tried to remove a waypoint's only deliverable.
    @State private var lastDeliverable: BuilderEdit?
    @State private var notice: String?
    @Environment(\.dismiss) private var dismiss

    private var curved: Bool { sizeClass == .regular }

    var body: some View {
        Group {
            if let draft {
                VStack(spacing: 0) {
                    header(draft)
                    GeometryReader { geo in canvas(draft, size: geo.size) }
                    tray
                }
                .background(AvalonPalette.navy)
            } else {
                ContentUnavailableView("Flight not found", systemImage: "airplane")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete flight", systemImage: "trash") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    do { share = ShareItem(url: try model.drafts.exportForCaptain(draftId)); reload() }
                    catch { model.errorMessage = error.localizedDescription }
                } label: { Label("Send to Captain", systemImage: "paperplane.fill") }
                .disabled(draft.map { !$0.emptyWaypoints.isEmpty || $0.waypoints.isEmpty } ?? true)
            }
        }
        .confirmationDialog("This is the waypoint's only deliverable", isPresented: lastDeliverableShown,
                            titleVisibility: .visible, presenting: lastDeliverable) { edit in
            lastDeliverableButtons(edit)
        } message: { _ in
            Text("Every waypoint has to deliver something.")
        }
        .confirmationDialog("Delete this flight from this device? A copy a Captain already approved stays in their hub.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete flight", role: .destructive) {
                model.drafts.delete(draftId)
                draft = nil
                dismiss()
            }
        }
        .onAppear(perform: reload)
        .onDisappear { abandonPending() }
        // Build 30: the builder's canvas is an instrument; it stays dark in light mode.
        .environment(\.colorScheme, .dark)
        .onChange(of: draft) { _, new in if let new { model.drafts.update(new) } }
        .sheet(item: $editing) { edit in
            NavigationStack { editor(edit) }
                .confirmationDialog("This is the waypoint's only deliverable", isPresented: lastDeliverableShown,
                                    titleVisibility: .visible, presenting: lastDeliverable) { edit in
                    lastDeliverableButtons(edit)
                } message: { _ in
                    Text("Every waypoint has to deliver something.")
                }
        }
        .sheet(item: $share) { item in
            ShareSheetView(url: item.url, note: "A flight for your Captain. When they approve it, it joins a hub (the HCS hub for now).")
        }
    }

    private func reload() { draft = model.drafts.draft(draftId) }

    // MARK: Build 24: every waypoint delivers something

    private var lastDeliverableShown: Binding<Bool> {
        Binding(get: { lastDeliverable != nil }, set: { if !$0 { lastDeliverable = nil } })
    }

    @ViewBuilder private func lastDeliverableButtons(_ edit: BuilderEdit) -> some View {
        Button("Swap it for another tile") {
            guard var d = draft, let w = d.waypoints.firstIndex(where: { $0.id == edit.waypointId }) else { return }
            d.waypoints[w].actions.removeAll { $0.id == edit.actionId }
            editing = nil
            withAnimation { draft = d }
            startPending(edit.waypointId)
        }
        Button("Delete the waypoint", role: .destructive) { deleteWaypoint(edit.waypointId) }
        Button("Keep it", role: .cancel) {}
    }

    /// A new waypoint: the tray now offers only deliverables until it gets one.
    private func startPending(_ id: String) {
        pendingWaypointId = id
        selectedWaypointId = id
        notice = nil
    }

    /// Leaving a new waypoint without a deliverable removes it.
    private func abandonPending() {
        guard let id = pendingWaypointId else { return }
        pendingWaypointId = nil
        guard var d = draft, let w = d.waypoints.firstIndex(where: { $0.id == id }), d.waypoints[w].actions.isEmpty else { return }
        d.waypoints.remove(at: w)
        if selectedWaypointId == id { selectedWaypointId = nil }
        withAnimation { draft = d }
    }

    /// Stores the change and ends the pending state once that waypoint has a deliverable.
    private func commit(_ d: FlightDraft) {
        withAnimation { draft = d }
        if let id = pendingWaypointId, d.waypoints.first(where: { $0.id == id })?.actions.isEmpty == false {
            pendingWaypointId = nil
        }
    }

    private func isOnlyAction(_ waypointId: String, _ actionId: String) -> Bool {
        guard let wp = draft?.waypoints.first(where: { $0.id == waypointId }) else { return false }
        return wp.actions.count == 1 && wp.actions.first?.id == actionId
    }

    // MARK: Header

    private func header(_ d: FlightDraft) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FLIGHT BUILDER · \(d.status == .draft ? "DRAFT, ON THIS DEVICE" : d.status.label.uppercased())")
                .font(.caption2.bold()).foregroundStyle(.white.opacity(0.6))
            if let reply = d.reply { ReplyBanner(reply: reply) }
            TextField("Flight name", text: Binding(get: { draft?.title ?? "" }, set: { draft?.title = $0 }))
                .font(.title2.bold())
                .foregroundStyle(.white)
            let empty = d.emptyWaypoints.filter { $0.id != pendingWaypointId }.count
            if empty > 0 {
                Label("\(empty) waypoint\(empty == 1 ? " has" : "s have") no deliverable: add a tile to the red one\(empty == 1 ? "" : "s"), or delete it",
                      systemImage: "xmark.octagon")
                    .font(.caption).foregroundStyle(AvalonPalette.red)
            }
            if let notice {
                Label(notice, systemImage: "info.circle").font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            if d.openDetails > 0 {
                Label("\(d.openDetails) tile\(d.openDetails == 1 ? "" : "s") need details: tap the ones with an orange dot",
                      systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(AvalonPalette.gold)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal).padding(.top, 8).padding(.bottom, 4)
    }

    // MARK: Path geometry

    /// t = 0 is boarding, t = 1 is landing.
    private func point(_ t: CGFloat, in size: CGSize) -> CGPoint {
        if curved {
            let x = size.width * (0.06 + 0.86 * t)
            let y = size.height * (0.80 - 0.62 * t) + size.height * 0.16 * CGFloat(sin(Double(t) * 2 * .pi * 1.1))
            return CGPoint(x: x, y: y)
        } else {
            return CGPoint(x: size.width * 0.2, y: size.height * (0.93 - 0.86 * t))
        }
    }

    private func t(forWaypoint i: Int, count: Int) -> CGFloat { CGFloat(i + 1) / CGFloat(count + 1) }
    private func t(forGap i: Int, count: Int) -> CGFloat { (CGFloat(i) + 0.5) / CGFloat(count + 1) }

    // MARK: Canvas

    private func canvas(_ d: FlightDraft, size: CGSize) -> some View {
        let n = d.waypoints.count
        return ZStack {
            Color.clear
                .contentShape(Rectangle())
                .dropDestination(for: String.self) { items, _ in
                    handle(items, insertAt: n)
                }
            pathLine(size)
            endpoints(size)
            ForEach(0...n, id: \.self) { gap in
                GapTarget { items in handle(items, insertAt: gap) }
                    .position(point(t(forGap: gap, count: n), in: size))
            }
            ForEach(Array(d.waypoints.enumerated()), id: \.element.id) { i, wp in
                waypointView(wp, number: i + 1)
                    .position(point(t(forWaypoint: i, count: n), in: size))
            }
        }
    }

    private func pathLine(_ size: CGSize) -> some View {
        Path { p in
            for s in 0...100 {
                let pt = point(CGFloat(s) / 100, in: size)
                if s == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        .stroke(AvalonPalette.teal, style: StrokeStyle(lineWidth: 5, lineCap: .round))
    }

    @ViewBuilder private func endpoints(_ size: CGSize) -> some View {
        let start = point(0, in: size)
        let end = point(1, in: size)
        Circle().fill(AvalonPalette.teal).frame(width: 18, height: 18).position(start)
        Text("BOARD").font(.caption2.bold()).foregroundStyle(.white.opacity(0.6))
            .position(x: start.x + (curved ? 0 : 40), y: start.y + (curved ? 22 : 0))
        RoundedRectangle(cornerRadius: 6).stroke(AvalonPalette.gold, lineWidth: 3).frame(width: 28, height: 28).position(end)
        Text("LAND").font(.caption.bold()).foregroundStyle(AvalonPalette.gold)
            .position(x: end.x + (curved ? 0 : 40), y: end.y - (curved ? 24 : 0))
    }

    private func waypointView(_ wp: DraftWaypoint, number: Int) -> some View {
        let tiles = HStack(spacing: 6) {
            ForEach(wp.actions) { a in
                ActionTile(kind: a.kind, size: 38, needsDetails: a.needsDetails)
                    .onTapGesture { editing = BuilderEdit(waypointId: wp.id, actionId: a.id) }
                    .draggable(BuilderPayload.action(waypointId: wp.id, actionId: a.id).text) {
                        ActionTile(kind: a.kind, size: 44, needsDetails: false)
                    }
            }
        }
        let isSelected = wp.id == (selectedWaypointId ?? draft?.waypoints.last?.id)
        let isPending = wp.id == pendingWaypointId
        let diamond = WaypointDiamond(number: number, empty: wp.actions.isEmpty && !isPending)
            .overlay(Circle().stroke(isSelected ? Color.white : Color.clear, lineWidth: 2).frame(width: 56, height: 56))
            .background {
                if isPending {
                    Circle().stroke(AvalonPalette.gold, lineWidth: 3).frame(width: 64, height: 64)
                        .phaseAnimator([false, true]) { ring, grown in
                            ring.scaleEffect(grown ? 1.35 : 0.9).opacity(grown ? 0.15 : 1)
                        } animation: { _ in .easeInOut(duration: 0.8) }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if pendingWaypointId != nil && pendingWaypointId != wp.id { abandonPending() }
                if selectedWaypointId == wp.id { editing = BuilderEdit(waypointId: wp.id, actionId: nil) }
                else { selectedWaypointId = wp.id }
            }
            .draggable(BuilderPayload.waypoint(wp.id).text) { WaypointDiamond(number: number) }
            .dropDestination(for: String.self) { items, _ in handle(items, onto: wp.id) }
        let title = Text(wp.title.isEmpty ? "Waypoint \(number)" : wp.title)
            .font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
        return Group {
            if curved {
                VStack(spacing: 6) { diamond; title; tiles }
            } else {
                HStack(spacing: 10) { diamond; VStack(alignment: .leading, spacing: 4) { title; tiles } }
                    .offset(x: 70)
            }
        }
    }

    // MARK: Tray

    private var tray: some View {
        VStack(spacing: 10) {
            Capsule().fill(.white.opacity(0.3)).frame(width: 44, height: 5)
            Text("TRAY").font(.caption2.bold()).kerning(2).foregroundStyle(.white.opacity(0.5))
            if let pending = pendingWaypointId, let d = draft, let i = d.waypoints.firstIndex(where: { $0.id == pending }) {
                HStack(spacing: 12) {
                    Label("What does waypoint \(i + 1) deliver? Tap a tile, or drag it onto the waypoint.", systemImage: "arrow.up")
                        .font(.caption.bold()).foregroundStyle(AvalonPalette.gold)
                    Spacer(minLength: 0)
                    Button("Cancel waypoint", role: .destructive) { abandonPending() }
                        .font(.caption.bold())
                }
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: curved ? 8 : 4)
            LazyVGrid(columns: columns, spacing: 10) {
                if pendingWaypointId == nil {
                    TrayItem(name: "Waypoint") { WaypointDiamond(number: nil) }
                        .contentShape(Rectangle())
                        .onTapGesture { addFromTray(.newWaypoint) }
                        .draggable(BuilderPayload.newWaypoint.text) { DragPreview(name: "Waypoint") { WaypointDiamond(number: nil) } }
                        .accessibilityLabel("Waypoint")
                        .accessibilityHint("Tap to add a waypoint, or drag it onto the path. It needs a deliverable right away.")
                }
                ForEach(DraftActionKind.allCases, id: \.self) { kind in
                    TrayItem(name: kind.name) { ActionTile(kind: kind, size: curved ? 52 : 42, needsDetails: false) }
                        .contentShape(Rectangle())
                        .onTapGesture { addFromTray(.newAction(kind)) }
                        .draggable(BuilderPayload.newAction(kind).text) {
                            DragPreview(name: kind.name) { ActionTile(kind: kind, size: 52, needsDetails: false) }
                        }
                        .accessibilityLabel(kind.name)
                        .accessibilityHint("Tap to add to the selected waypoint, or drag it onto a waypoint")
                }
            }
            if trayTargeted {
                Label("Let go to remove it from the flight", systemImage: "trash")
                    .font(.caption.bold()).foregroundStyle(AvalonPalette.red)
            } else {
                VStack(spacing: 2) {
                    Label("Drag a tile up onto the path to add it (or just tap it)", systemImage: "arrow.up")
                    Label("To remove: hold a tile or waypoint on the path and drag it back down here", systemImage: "arrow.down")
                }
                .font(.caption2).foregroundStyle(.white.opacity(0.65))
            }
        }
        .padding(.horizontal).padding(.top, 8).padding(.bottom, 14)
        .background(trayTargeted ? AvalonPalette.red.opacity(0.25) : Color(red: 0.07, green: 0.15, blue: 0.23),
                    in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26))
        .dropDestination(for: String.self) { items, _ in remove(items) } isTargeted: { trayTargeted = $0 }
    }

    // MARK: Tap to add (works everywhere, including when dragging is awkward)

    private func addFromTray(_ payload: BuilderPayload) {
        guard var d = draft else { return }
        switch payload {
        case .newWaypoint:
            let wp = DraftWaypoint(title: "Waypoint \(d.waypoints.count + 1)")
            d.waypoints.append(wp)
            withAnimation { draft = d }
            startPending(wp.id)
            return
        case .newAction(let kind):
            if d.waypoints.isEmpty { d.waypoints.append(DraftWaypoint(title: "Waypoint 1")) }
            let target = d.waypoints.firstIndex { $0.id == (pendingWaypointId ?? selectedWaypointId) } ?? (d.waypoints.count - 1)
            d.waypoints[target].actions.append(.new(kind))
        default:
            return
        }
        commit(d)
    }

    // MARK: Drops

    /// A drop in a gap between waypoints (or on empty canvas): new or moved waypoint at that index.
    private func handle(_ items: [String], insertAt index: Int) -> Bool {
        guard var d = draft, let payload = items.first.flatMap(BuilderPayload.init) else { return false }
        switch payload {
        case .newWaypoint:
            let wp = DraftWaypoint(title: "Waypoint \(d.waypoints.count + 1)")
            d.waypoints.insert(wp, at: min(index, d.waypoints.count))
            withAnimation { draft = d }
            startPending(wp.id)
            return true
        case .waypoint(let id):
            guard let from = d.waypoints.firstIndex(where: { $0.id == id }) else { return false }
            let wp = d.waypoints.remove(at: from)
            d.waypoints.insert(wp, at: min(from < index ? index - 1 : index, d.waypoints.count))
        case .newAction(let kind):
            // An action dropped between waypoints gets a waypoint of its own.
            d.waypoints.insert(DraftWaypoint(title: "Waypoint \(d.waypoints.count + 1)", actions: [.new(kind)]),
                               at: min(index, d.waypoints.count))
        case .action:
            return false
        }
        commit(d)
        return true
    }

    /// A drop onto a waypoint: add or move an action there.
    private func handle(_ items: [String], onto waypointId: String) -> Bool {
        guard var d = draft, let payload = items.first.flatMap(BuilderPayload.init),
              let target = d.waypoints.firstIndex(where: { $0.id == waypointId }) else { return false }
        switch payload {
        case .newAction(let kind):
            d.waypoints[target].actions.append(.new(kind))
        case .action(let fromWp, let actionId):
            guard fromWp != waypointId else { return false }
            if isOnlyAction(fromWp, actionId) {
                notice = "That tile is its waypoint's only deliverable. Add another tile there first, then move this one."
                return false
            }
            guard let w = d.waypoints.firstIndex(where: { $0.id == fromWp }),
                  let a = d.waypoints[w].actions.firstIndex(where: { $0.id == actionId }) else { return false }
            let action = d.waypoints[w].actions.remove(at: a)
            d.waypoints[target].actions.append(action)
        case .newWaypoint:
            let wp = DraftWaypoint(title: "Waypoint \(d.waypoints.count + 1)")
            d.waypoints.insert(wp, at: target + 1)
            withAnimation { draft = d }
            startPending(wp.id)
            return true
        case .waypoint:
            return false
        }
        commit(d)
        return true
    }

    /// A placed tile dropped on the tray is removed.
    private func remove(_ items: [String]) -> Bool {
        guard var d = draft, let payload = items.first.flatMap(BuilderPayload.init) else { return false }
        switch payload {
        case .waypoint(let id):
            d.waypoints.removeAll { $0.id == id }
            if pendingWaypointId == id { pendingWaypointId = nil }
        case .action(let w, let a):
            if isOnlyAction(w, a) {
                lastDeliverable = BuilderEdit(waypointId: w, actionId: a)
                return false
            }
            guard let i = d.waypoints.firstIndex(where: { $0.id == w }) else { return false }
            d.waypoints[i].actions.removeAll { $0.id == a }
        default: return false
        }
        withAnimation { draft = d }
        return true
    }

    // MARK: Editors

    @ViewBuilder private func editor(_ edit: BuilderEdit) -> some View {
        if let actionId = edit.actionId, let binding = actionBinding(edit.waypointId, actionId) {
            ActionEditor(action: binding) { removeAction(edit.waypointId, actionId) }
        } else if let binding = waypointBinding(edit.waypointId) {
            Form {
                TextField("Waypoint name", text: binding.title)
                Section {
                    ForEach(binding.wrappedValue.actions) { a in
                        Button {
                            editing = BuilderEdit(waypointId: edit.waypointId, actionId: a.id)
                        } label: {
                            Label(a.kind.name, systemImage: a.kind.symbol)
                        }
                    }
                    .onDelete { offsets in binding.wrappedValue.actions.remove(atOffsets: offsets) }
                    .deleteDisabled(binding.wrappedValue.actions.count <= 1)
                    if binding.wrappedValue.actions.isEmpty {
                        Text("No deliverable yet. Tap a tile in the tray to add it here, or drag it onto this waypoint.").foregroundStyle(.red)
                    }
                } header: {
                    Text("What this waypoint delivers")
                } footer: {
                    Text("Swipe a tile left to remove it, or tap it to edit. A waypoint always keeps at least one deliverable.")
                }
                Section {
                    Button(role: .destructive) {
                        deleteWaypoint(edit.waypointId)
                    } label: {
                        Label("Delete waypoint and its actions", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Waypoint")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { editing = nil } } }
        }
    }

    private func removeAction(_ waypointId: String, _ actionId: String) {
        if isOnlyAction(waypointId, actionId) {
            lastDeliverable = BuilderEdit(waypointId: waypointId, actionId: actionId)
            return
        }
        guard var d = draft, let w = d.waypoints.firstIndex(where: { $0.id == waypointId }) else { return }
        d.waypoints[w].actions.removeAll { $0.id == actionId }
        withAnimation { draft = d }
    }

    private func deleteWaypoint(_ id: String) {
        guard var d = draft else { return }
        d.waypoints.removeAll { $0.id == id }
        if selectedWaypointId == id { selectedWaypointId = nil }
        if pendingWaypointId == id { pendingWaypointId = nil }
        editing = nil
        withAnimation { draft = d }
    }

    private func waypointBinding(_ id: String) -> Binding<DraftWaypoint>? {
        guard draft?.waypoints.contains(where: { $0.id == id }) == true else { return nil }
        return Binding(
            get: { draft?.waypoints.first { $0.id == id } ?? DraftWaypoint() },
            set: { new in
                if let i = draft?.waypoints.firstIndex(where: { $0.id == id }) { draft?.waypoints[i] = new }
            })
    }

    private func actionBinding(_ wpId: String, _ actionId: String) -> Binding<DraftAction>? {
        guard let w = draft?.waypoints.firstIndex(where: { $0.id == wpId }),
              draft?.waypoints[w].actions.contains(where: { $0.id == actionId }) == true else { return nil }
        return Binding(
            get: {
                draft?.waypoints.first { $0.id == wpId }?.actions.first { $0.id == actionId } ?? DraftAction(kind: .ask)
            },
            set: { new in
                guard let w = draft?.waypoints.firstIndex(where: { $0.id == wpId }),
                      let a = draft?.waypoints[w].actions.firstIndex(where: { $0.id == actionId }) else { return }
                draft?.waypoints[w].actions[a] = new
            })
    }
}

// MARK: - Pieces

/// One tile's icon.
struct ActionTile: View {
    let kind: DraftActionKind
    var size: CGFloat = 46
    var needsDetails: Bool

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(kind == .verify ? AvalonPalette.teal : AvalonPalette.slate, in: RoundedRectangle(cornerRadius: size * 0.28))
            .overlay(alignment: .topTrailing) {
                if needsDetails {
                    Circle().fill(Color.orange).frame(width: 10, height: 10).offset(x: 3, y: -3)
                }
            }
    }
}

/// A tray tile with its name underneath (build 21).
struct TrayItem<Tile: View>: View {
    let name: String
    @ViewBuilder let tile: () -> Tile
    var body: some View {
        VStack(spacing: 4) {
            tile()
            Text(name)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(height: 26, alignment: .top)
        }
    }
}

/// What follows the finger while dragging: the tile plus its name.
struct DragPreview<Tile: View>: View {
    let name: String
    @ViewBuilder let tile: () -> Tile
    var body: some View {
        VStack(spacing: 4) {
            tile()
            Text(name).font(.caption.bold()).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(AvalonPalette.navy, in: Capsule())
        }
    }
}

/// The diamond that marks a waypoint on the path.
struct WaypointDiamond: View {
    var number: Int?
    /// Build 24: red when the waypoint has no deliverable.
    var empty: Bool = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(empty ? AvalonPalette.red : AvalonPalette.gold)
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(45))
            if let number {
                Text("\(number)").font(.headline.bold()).foregroundStyle(AvalonPalette.navy)
            } else {
                Image(systemName: "plus").font(.headline.bold()).foregroundStyle(AvalonPalette.navy)
            }
        }
        .frame(width: 50, height: 50)
    }
}

/// A drop spot between waypoints that lights up while a tile hovers over it.
struct GapTarget: View {
    let onDrop: ([String]) -> Bool
    @State private var targeted = false

    var body: some View {
        Circle()
            .stroke(AvalonPalette.gold.opacity(targeted ? 1 : 0.35), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            .background(Circle().fill(AvalonPalette.gold.opacity(targeted ? 0.25 : 0)))
            .frame(width: targeted ? 52 : 32, height: targeted ? 52 : 32)
            .padding(14)
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { items, _ in onDrop(items) } isTargeted: { targeted = $0 }
            .animation(.easeOut(duration: 0.15), value: targeted)
    }
}

// MARK: - Build 30: the Captain's reply

extension FlightDraftStatus {
    var label: String {
        switch self {
        case .draft: return "draft"
        case .sent: return "sent, waiting for the Captain"
        case .approved: return "approved"
        case .rejected: return "rejected"
        }
    }
}

/// What the Captain said, with the reason in plain words and their note. Fix the flight and send it again.
struct ReplyBanner: View {
    let reply: FlightReply
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if reply.decision == .approved {
                Label("\(reply.answeredBy) approved this flight \(reply.answeredAt.formatted(date: .abbreviated, time: .omitted)).",
                      systemImage: "checkmark.seal.fill")
                    .font(.caption.bold()).foregroundStyle(AvalonPalette.teal)
            } else {
                Label("\(reply.answeredBy) rejected it: \(reply.reason?.rawValue ?? "no reason given")", systemImage: "xmark.seal.fill")
                    .font(.caption.bold()).foregroundStyle(AvalonPalette.red)
                if let reason = reply.reason {
                    Text(reason.meaning).font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                if let note = reply.note {
                    Text("\u{201C}\(note)\u{201D}").font(.caption.italic()).foregroundStyle(.white.opacity(0.9))
                }
                Text("Change what's needed, then Send to Captain again.").font(.caption2).foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
