// Map
// Does: The Lounge tab: the list of Lounges, invitations, the conversation, the people, and inviting.
// Domain: LoungeRoom, LoungeMember, LoungeSuggestion
// Interactions: I-28, I-29, I-30, I-31, I-32, I-33, I-40, I-41

import SwiftUI
import Model
import YAML
import Engine
import JetStream
import Passport
import Visuals

// MARK: - Lounges: private chats between people who were invited and accepted, carried by Jet-Stream

/// Build 37: each Lounge has a name, a Captain and a member list. You get into one only by accepting an
/// invitation. Airlines and their agents never receive Lounge messages.
struct LoungeView: View {
    @Environment(JetStream.self) private var jet

    var body: some View {
        Group {
            if jet.isSignedIn {
                LoungeListView()
            } else {
                LoungeSetUpPrompt()
            }
        }
        .navigationTitle("Lounges")
        // Shown for every Lounge screen. An open sheet shows its own.
        .alert("Lounge", isPresented: Binding(get: { jet.errorMessage != nil && !jet.sheetOpen && jet.isSignedIn },
                                              set: { if !$0 { jet.errorMessage = nil } })) {
            Button("OK") { jet.errorMessage = nil }
        } message: { Text(jet.errorMessage ?? "") }
    }
}

/// Checks for messages every few seconds while a Lounge screen is showing.
private struct FastCheck: ViewModifier {
    @Environment(JetStream.self) private var jet
    func body(content: Content) -> some View {
        // Every few seconds while a Lounge screen is showing. SwiftUI cancels this when it is left.
        content.task {
            while !Task.isCancelled {
                await jet.check()
                try? await Task.sleep(for: .seconds(JetStreamConfig.loungeCheckSeconds))
            }
        }
    }
}

/// Shows Lounge errors on an open sheet instead of behind it.
private struct SheetAlert: ViewModifier {
    @Environment(JetStream.self) private var jet
    func body(content: Content) -> some View {
        content
            .onAppear { jet.sheetOpen = true }
            .onDisappear { jet.sheetOpen = false }
            .alert("Lounge", isPresented: Binding(get: { jet.errorMessage != nil }, set: { if !$0 { jet.errorMessage = nil } })) {
                Button("OK") { jet.errorMessage = nil }
            } message: { Text(jet.errorMessage ?? "") }
    }
}

// MARK: Who is who

/// The color a person keeps in a Lounge. Dark enough for white initials. Name and initials are always shown
/// too, so nobody has to rely on color.
enum LoungeColors {
    private static let all: [Color] = [
        Color(red: 0.13, green: 0.36, blue: 0.62), Color(red: 0.62, green: 0.27, blue: 0.10),
        Color(red: 0.10, green: 0.45, blue: 0.40), Color(red: 0.50, green: 0.20, blue: 0.52),
        Color(red: 0.65, green: 0.15, blue: 0.28), Color(red: 0.33, green: 0.42, blue: 0.10),
        Color(red: 0.30, green: 0.28, blue: 0.66), Color(red: 0.42, green: 0.32, blue: 0.22)
    ]
    /// The color at this position, or gray for someone no longer in the Lounge.
    static func color(_ index: Int?) -> Color { index.map { all[$0 % all.count] } ?? .gray }
}

/// A person's picture: your own photo, or their initials on their color. A question mark until their account is checked.
struct LoungeAvatar: View {
    @Environment(JetStream.self) private var jet
    let id: String
    let initials: String
    let color: Color
    var size: CGFloat = 34

    var body: some View {
        Group {
            if !id.isEmpty, id == jet.myId, let data = jet.profilePhoto, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(color)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    init(_ member: LoungeMember, size: CGFloat = 34) {
        id = member.id; initials = member.checked == true ? member.initials : "?"; color = LoungeColors.color(member.color); self.size = size
    }

    init(name: String, size: CGFloat = 34) {
        id = ""; initials = LoungeMember.initials(of: name); color = .gray; self.size = size
    }
}

/// Name, @username and role, with a warning when the @username couldn't be matched to the account.
struct LoungePersonLabel: View {
    let member: LoungeMember
    var isMe = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(member.shownName).bold()
                if isMe { Text("You").font(.caption).foregroundStyle(.secondary) }
            }
            Text([member.checked == true ? member.username.map { "@\($0)" } : nil, member.roleTitle, member.joined ? nil : member.isPresent ? "joined, not confirmed by their device yet" : "invited"].compactMap { $0 }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
            if member.checked != true {
                Label(member.checked == false ? "This name couldn't be matched to an account" : "Checking their account",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: The list of Lounges

/// Invitations, your Lounges, past ones, and who you are signed in as.
struct LoungeListView: View {
    @Environment(JetStream.self) private var jet
    @State private var opening = false
    @State private var openingBay = false

    private var current: [LoungeRoom] { jet.book.rooms.filter { $0.state == .joined && !$0.isCrewBay } }
    private var bays: [LoungeRoom] { jet.book.rooms.filter { $0.state == .joined && $0.isCrewBay } }
    /// Lounges I'm Captain of that have no Crew Bay yet.
    private var withoutBay: [LoungeRoom] { current.filter { $0.hostId == jet.myId && jet.book.crewBay(for: $0.id) == nil } }
    private var over: [LoungeRoom] { jet.book.rooms.filter { [.left, .removed, .closed].contains($0.state) } }

    var body: some View {
        List {
            if !jet.book.invitations.isEmpty {
                Section("Invitations") {
                    ForEach(jet.book.invitations) { LoungeInvitationCard(room: $0) }
                }
            }
            Section {
                if current.isEmpty {
                    Text("No Lounges yet. Open one and invite people, or wait for an invitation.").foregroundStyle(.secondary)
                }
                ForEach(current) { room in
                    NavigationLink { LoungeRoomView(roomId: room.id) } label: { LoungeRow(room: room) }
                }
                Button { opening = true } label: { Label("Open a Lounge", systemImage: "plus.circle") }
            } header: {
                Text("Your Lounges")
            } footer: {
                Text("Only people who were invited and accepted see a Lounge. Airlines and their agents never do.")
            }
            if !bays.isEmpty || !withoutBay.isEmpty {
                Section {
                    ForEach(bays) { room in
                        NavigationLink { LoungeRoomView(roomId: room.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                LoungeRow(room: room)
                                CrewCallsWaiting(bayId: room.id)
                            }
                        }
                    }
                    if !withoutBay.isEmpty {
                        Button { openingBay = true } label: { Label("Open a Crew Bay", systemImage: "plus.circle") }
                    }
                } header: {
                    Text("Crew Bay")
                } footer: {
                    Text("Where the crew talks without the passengers, and where their calls arrive. Passengers never see it.")
                }
            }
            if !over.isEmpty || !jet.earlierMessages.isEmpty {
                Section("Read only") {
                    ForEach(over) { room in
                        NavigationLink { LoungeRoomView(roomId: room.id) } label: { LoungeRow(room: room) }
                            .swipeActions { Button("Delete", role: .destructive) { jet.forget(room.id) } }
                    }
                    if !jet.earlierMessages.isEmpty {
                        NavigationLink("Earlier messages") { EarlierMessagesView() }
                    }
                }
            }
            Section("Signed in as") {
                HStack(spacing: 12) {
                    ProfileAvatar(data: jet.profilePhoto, size: 44)
                    VStack(alignment: .leading) {
                        Text(jet.myName).bold()
                        Text(jet.myUsername.map { "@\($0)" } ?? "No @username").font(.caption).foregroundStyle(.secondary)
                        Text(jet.session?.email ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !jet.myKeys.isEmpty {
                    LabeledContent("Your security code", value: JetStreamSeal.securityCode(for: jet.myKeys))
                    NavigationLink("Your devices") { MyDevicesView() }
                }
                if let last = jet.lastCheck {
                    LabeledContent("Last checked") { Text(last, format: .dateTime.hour().minute().second()) }
                }
                Button("Sign out of Jet-Stream", role: .destructive) { jet.signOut() }
            }
            if !jet.book.blocked.isEmpty {
                Section("Blocked") {
                    ForEach(jet.book.blocked) { person in
                        HStack {
                            LoungeAvatar(person, size: 28)
                            Text(person.label)
                            Spacer()
                            Button("Unblock") { jet.unblock(person.id) }.buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $opening) { OpenLoungeView() }
        .sheet(isPresented: $openingBay) { OpenCrewBayView(lounges: withoutBay) }
        .modifier(FastCheck())
    }
}

/// One Lounge in the list, with who is in it and what is unread.
struct LoungeRow: View {
    let room: LoungeRoom

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(room.name).font(.headline)
                if let journey = room.journeyTitle, journey != room.name { Text(journey).font(.caption).foregroundStyle(.secondary) }
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: -8) { ForEach(room.presentMembers.prefix(4)) { LoungeAvatar($0, size: 26) } }
            if room.unread > 0 {
                Text("\(room.unread)").font(.caption.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(.red, in: Capsule())
                    .accessibilityLabel("\(room.unread) unread")
            }
        }
    }

    private var status: String {
        switch room.state {
        case .joined, .invited:
            let waiting = room.members.count - room.presentMembers.count
            return "\(room.presentMembers.count) in the \(room.noun)" + (waiting > 0 ? ", \(waiting) invited" : "")
        case .left: return "You left"
        case .removed: return "You were removed"
        case .closed: return "Closed by the Captain"
        }
    }
}

/// All a newcomer sees until they accept: who is asking, for which Lounge, and as what.
struct LoungeInvitationCard: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    let room: LoungeRoom

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if room.isCrewBay { Label("Crew Bay", systemImage: "person.badge.shield.checkmark").font(.caption.bold()).foregroundStyle(.secondary) }
            Text(room.name).font(.headline)
            if let journey = room.journeyTitle, journey != room.name { Text("Journey: \(journey)").font(.subheadline) }
            if let inviter = room.inviter {
                Text("Invited by").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    LoungeAvatar(inviter)
                    LoungePersonLabel(member: inviter)
                }
            }
            if let me = jet.myId.flatMap(room.member) {
                Text("You would join as \(me.roleTitle). \(room.count ?? room.joinedMembers.count) in the \(room.noun) now. You'll see who once you join.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack {
                Button("Join") {
                    model.confirm(jet.joinRequest(room)) { proof in
                        Task { await jet.accept(room, proof: proof, gate: model.human) }
                    }
                }
                .buttonStyle(.borderedProminent)
                Button("Decline") { Task { await jet.decline(room) } }.buttonStyle(.bordered)
                Spacer()
                Button("Block", role: .destructive) { Task { await jet.decline(room, block: true) } }.buttonStyle(.borderless)
            }
            Text("If you don't know this person, decline or block. Check with them another way if you're not sure.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}

/// Opens a new Lounge, usually for a journey.
struct OpenLoungeView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var journeyId = ""

    private func title(of id: String) -> String? { model.journeys.first { $0.id == id }?.title }

    var body: some View {
        NavigationStack {
            Form {
                // The journey comes first: the Lounge takes its name unless the person types another.
                Section {
                    Picker("For the journey", selection: $journeyId) {
                        Text("No journey").tag("")
                        ForEach(model.journeys) { Text($0.title).tag($0.id) }
                    }
                    .onChange(of: journeyId) { old, _ in
                        if name.isEmpty || name == title(of: old) { name = title(of: journeyId) ?? "" }
                    }
                }
                Section {
                    TextField("Name, such as Sunday hike", text: $name)
                } header: {
                    Text("Lounge name")
                } footer: {
                    Text("You are the Captain of this Lounge. Nobody else is in it until you invite them and they accept.")
                }
            }
            .navigationTitle("Open a Lounge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Open") {
                        if jet.openLounge(name: name, journeyTitle: title(of: journeyId)) != nil { dismiss() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let journey = model.journey, name.isEmpty { name = journey.title; journeyId = journey.id }
            }
            .modifier(SheetAlert())
        }
    }
}

// MARK: One Lounge

/// One conversation.
struct LoungeRoomView: View {
    @Environment(JetStream.self) private var jet
    let roomId: String
    @State private var draft = ""
    @State private var showingPeople = false
    @State private var sending = false

    var body: some View {
        if let room = jet.book.room(roomId) {
            let messages = jet.messages(in: roomId)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { i, message in
                            LoungeEntry(message: message, room: room,
                                        startsGroup: i == 0 || !message.follows(messages[i - 1]))
                                .id(message.id)
                        }
                    }
                    .padding()
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: messages.count) {
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            .safeAreaInset(edge: .top) { header(room) }
            .safeAreaInset(edge: .bottom) { composer(room) }
            .navigationTitle(room.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingPeople = true } label: { Label("People", systemImage: "person.2") }
                }
            }
            .sheet(isPresented: $showingPeople) { LoungePeopleView(roomId: roomId) }
            .modifier(FastCheck())
            .onAppear { jet.openRoomId = roomId; jet.markRead(roomId) }
            .onDisappear { if jet.openRoomId == roomId { jet.openRoomId = nil } }
        } else {
            ContentUnavailableView("This Lounge is no longer on this device", systemImage: "cup.and.saucer")
        }
    }

    private func header(_ room: LoungeRoom) -> some View {
        VStack(spacing: 6) {
            Button { showingPeople = true } label: {
                HStack(spacing: 10) {
                    HStack(spacing: -8) { ForEach(room.presentMembers.prefix(5)) { LoungeAvatar($0, size: 28) } }
                    VStack(alignment: .leading, spacing: 1) {
                        if let journey = room.journeyTitle, journey != room.name {
                            Text("Journey: \(journey)").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(room.presentMembers.map { $0.id == jet.myId ? "You" : $0.shownName }.joined(separator: ", "))
                            .font(.footnote).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the people in this \(room.noun)")
            if let notice = jet.noticeMessage {
                HStack(alignment: .top) {
                    Label(notice, systemImage: "key.horizontal").font(.caption)
                    Spacer()
                    Button("OK") { jet.noticeMessage = nil }.font(.caption.bold())
                }
            }
            if room.isCrewBay { CrewBayCallList(bayId: room.id) } else { CallCrewBar(room: room) }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder private func composer(_ room: LoungeRoom) -> some View {
        Group {
            if room.state != .joined {
                Text("This \(room.noun) is read only for you now.").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            } else if room.presentMembers.count < 2 {
                VStack(spacing: 8) {
                    Text(room.members.count > 1 ? "Waiting for someone to accept." : "Nobody else is here yet.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if room.canManage(jet.myId ?? "") { Button("Invite someone") { showingPeople = true }.buttonStyle(.bordered) }
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack {
                    TextField("Message \(room.name)", text: $draft, axis: .vertical).textFieldStyle(.roundedBorder)
                    Button {
                        let text = draft
                        sending = true
                        // The text stays until it is sent, so a lost connection doesn't lose the message.
                        Task {
                            if await jet.sendLounge(text, to: roomId), draft == text { draft = "" }
                            sending = false
                        }
                    } label: {
                        Label("Send", systemImage: "paperplane.fill").labelStyle(.iconOnly)
                    }
                    .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding()
        .background(.bar)
    }
}

extension LoungeChatMessage {
    /// Same person, within ten minutes: the name isn't repeated.
    func follows(_ previous: LoungeChatMessage) -> Bool {
        system != true && previous.system != true && fromId == previous.fromId && at.timeIntervalSince(previous.at) < 600
    }
}

/// One message, always marked with who sent it, or a line about the Lounge itself.
struct LoungeEntry: View {
    let message: LoungeChatMessage
    var room: LoungeRoom?
    let startsGroup: Bool

    private var sender: LoungeMember? { room?.member(message.fromId) }
    private var color: Color { LoungeColors.color(sender?.color) }

    var body: some View {
        if message.system == true {
            Text("\(message.text) · \(message.at.formatted(date: .omitted, time: .shortened))")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
        } else {
            HStack(alignment: .top, spacing: 8) {
                if message.mine { Spacer(minLength: 32) } else { avatar }
                VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
                    if startsGroup {
                        HStack(spacing: 5) {
                            Text(who).font(.subheadline.bold())
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                        if let warning { Label(warning, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                    }
                    Text(message.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.45), lineWidth: 1))
                    HStack(spacing: 4) {
                        Text(message.at, format: .dateTime.month().day().hour().minute())
                        if message.mine { Text(deliveryText) }
                    }
                    .font(.caption2).foregroundStyle(.secondary)
                }
                if message.mine { avatar } else { Spacer(minLength: 32) }
            }
            .padding(.top, startsGroup ? 8 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }

    @ViewBuilder private var avatar: some View {
        if !startsGroup { Color.clear.frame(width: 34, height: 1) }
        else if let sender { LoungeAvatar(sender) }
        else { LoungeAvatar(name: message.fromName) }
    }

    private var who: String { message.mine ? "You" : sender?.shownName ?? message.fromName }

    /// Said beside the message, not only in the people list.
    private var warning: String? {
        guard !message.mine, let sender, sender.checked != true else { return nil }
        return sender.checked == false ? "This name couldn't be matched to an account" : "Checking their account"
    }

    /// Everything the message shows, for VoiceOver: who, their @username and role, any warning, the text, when, and delivery.
    private var spoken: String {
        ["\(who)\(detail.isEmpty ? "" : ", \(detail)")", warning, message.text,
         message.at.formatted(date: .abbreviated, time: .shortened),
         message.mine ? deliveryText.replacingOccurrences(of: "· ", with: "").replacingOccurrences(of: "/", with: " of ") : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var detail: String {
        guard let sender else { return room == nil ? "" : "no longer here" }
        return [sender.checked == true ? sender.username.map { "@\($0)" } : nil, sender.roleTitle].compactMap { $0 }.joined(separator: " · ")
    }

    private var deliveryText: String {
        let missed = message.missed.map { " · not sent to \($0.joined(separator: ", "))" } ?? ""
        return state + missed
    }

    private var state: String {
        let total = message.rowIds.count
        guard total > 0 else { return room == nil ? "" : "· waiting for their device" }
        if message.deliveredCount == 0 { return "· sent" }
        if message.deliveredCount == total { return "· delivered" }
        return "· delivered \(message.deliveredCount)/\(total)"
    }
}

/// Messages from build 36 and earlier, when there was one Lounge for everyone.
struct EarlierMessagesView: View {
    @Environment(JetStream.self) private var jet

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                Text("From before Lounges had names and members. To keep talking, open a Lounge and invite them.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(jet.earlierMessages) { LoungeEntry(message: $0, room: nil, startsGroup: true) }
            }
            .padding()
        }
        .navigationTitle("Earlier messages")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Build 43: the devices signed in to this account. A lost one can be removed.
struct MyDevicesView: View {
    @Environment(JetStream.self) private var jet
    @State private var removing: MyDevice?

    var body: some View {
        List {
            Section {
                ForEach(jet.myDevices) { device in
                    HStack {
                        Image(systemName: device.isThis ? "iphone" : "laptopcomputer.and.iphone").accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text(device.isThis ? "This device" : "Another device").bold()
                            Text("Code \(JetStreamSeal.securityCode(for: [device.id]))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            if let since = device.since {
                                Text("Since \(since.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if !device.isThis { Button("Remove", role: .destructive) { removing = device }.buttonStyle(.borderless) }
                    }
                }
            } footer: {
                Text("Every device here can read messages sent to you from now on. Remove one you lost or sold, and change your password too, because it may still be signed in.")
            }
        }
        .navigationTitle("Your devices")
        .navigationBarTitleDisplayMode(.inline)
        .task { await jet.loadMyDevices() }
        .confirmationDialog("Remove this device? It gets no new messages.", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { device in
            Button("Remove", role: .destructive) { Task { await jet.removeDevice(device) } }
        }
    }
}

// MARK: People in a Lounge

/// Who is in this Lounge, their security codes, and leaving or closing it.
struct LoungePeopleView: View {
    @Environment(JetStream.self) private var jet
    @Environment(\.dismiss) private var dismiss
    let roomId: String
    @State private var confirmLeave = false
    /// Whose new device is about to be allowed.
    @State private var allowing: LoungeMember?

    var body: some View {
        NavigationStack {
            if let room = jet.book.room(roomId) { content(room) }
        }
    }

    private func content(_ room: LoungeRoom) -> some View {
        let me = jet.myId ?? ""
        return List {
            Section {
                ForEach(room.members) { person in
                    HStack(spacing: 12) {
                        LoungeAvatar(person, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            LoungePersonLabel(member: person, isMe: person.id == me)
                            if room.isCrewBay { CrewRecordLabel(personId: person.id) }
                            let keys = person.id == me ? jet.myKeys : jet.keys(of: person.id)
                            if !keys.isEmpty {
                                Text("Security code \(JetStreamSeal.securityCode(for: keys))")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            if person.id != me, jet.trust.waiting[person.id] != nil {
                                Label("New device, not allowed yet", systemImage: "key.horizontal").font(.caption).foregroundStyle(.orange)
                                Button("Allow the new device") { allowing = person }.font(.caption).buttonStyle(.bordered)
                            }
                        }
                        Spacer()
                        if room.state == .joined, room.canRemove(person.id, by: me) {
                            Menu {
                                Button(person.joined ? "Remove from the \(room.noun)" : "Take back the invitation", role: .destructive) {
                                    Task { await jet.remove(person, from: roomId) }
                                }
                            } label: { Label("Manage \(person.name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
                        }
                    }
                }
            } header: {
                Text("In \(room.name)")
            } footer: {
                Text("Messages are sealed on your device and only theirs can open them. To be sure of someone, compare the security code you see for them with the one on their own screen, in person or on a call.")
            }
            if room.state == .joined {
                if !room.suggestions.isEmpty, room.canManage(me) {
                    Section("Suggested") {
                        ForEach(room.suggestions) { s in
                            NavigationLink { InviteView(roomId: roomId, username: s.username, close: { dismiss() }) } label: {
                                HStack(spacing: 10) {
                                    LoungeAvatar(name: s.username, size: 32)
                                    VStack(alignment: .leading) {
                                        Text("@\(s.username)")
                                        Text("by \(s.by)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    NavigationLink { InviteView(roomId: roomId, close: { dismiss() }) } label: {
                        Label(room.canManage(me) ? "Invite someone" : "Suggest someone", systemImage: "person.badge.plus")
                    }
                } footer: {
                    if !room.canManage(me) { Text("Only the Captain and Co-Captains can invite. They'll see your suggestion.") }
                }
                Section {
                    Button(room.hostId == me ? "Close this \(room.noun)" : "Leave this \(room.noun)", role: .destructive) { confirmLeave = true }
                }
            }
        }
        .navigationTitle("People")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .alert("Allow the new device?", isPresented: Binding(get: { allowing != nil }, set: { if !$0 { allowing = nil } }), presenting: allowing) { person in
            Button("Allow") { Task { await jet.allowDevices(of: person) } }
            Button("Not now", role: .cancel) {}
        } message: { person in
            Text("Call \(person.shownName) or ask in person. Their screen should show the same security code: \(JetStreamSeal.securityCode(for: jet.keys(of: person.id))). If it doesn't, someone may be pretending to be them.")
        }
        .confirmationDialog(room.hostId == me ? "Close it for everyone? The conversation becomes read only." : "Leave? You keep what was said, read only.",
                            isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(room.hostId == me ? "Close the \(room.noun)" : "Leave", role: .destructive) { Task { await jet.leave(roomId); dismiss() } }
        }
        .modifier(SheetAlert())
    }
}

/// Find one person by exact @username, see whose account it is, then invite (Captain, Co-Captain) or suggest.
struct InviteView: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    let roomId: String
    @State var username = ""
    let close: () -> Void
    @State private var found: LoungeMember?
    @State private var role: TowerRole = .passenger
    /// Build 47: their place in Crew Bay.
    @State private var duty: CrewDuty = .crew
    @State private var working = false

    private var room: LoungeRoom? { jet.book.room(roomId) }
    private var roles: [TowerRole] { room?.rolesToGive(jet.myId ?? "") ?? [] }
    private var duties: [CrewDuty] { room?.dutiesToGive(jet.myId ?? "") ?? [] }
    private var cannotInvite: Bool { roles.isEmpty && duties.isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("@username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: username) { found = nil }
                Button(working ? "Looking up..." : "Find") {
                    working = true
                    let asked = username
                    Task {
                        let person = await jet.findPerson(username: asked)
                        // They may have typed another name since; then this answer is for the wrong one.
                        if asked == username { found = person }
                        working = false
                    }
                }
                .disabled(working || !JetStream.isValidUsername(username))
            } footer: {
                Text("Ask them for their exact @username. There's no list to browse.")
            }
            if let found, let room {
                Section("Is this the right person?") {
                    HStack(spacing: 12) {
                        LoungeAvatar(name: found.name, size: 40)
                        VStack(alignment: .leading) {
                            Text(found.name).bold()
                            Text("@\(found.username ?? "")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if !roles.isEmpty {
                        Picker("As", selection: $role) { ForEach(roles, id: \.self) { Text($0.title).tag($0) } }
                    }
                    if !duties.isEmpty {
                        Picker("As", selection: $duty) { ForEach(duties, id: \.self) { Text($0.title).tag($0) } }
                    }
                }
                Section {
                    if cannotInvite {
                        Button("Suggest \(found.name)") {
                            Task { await jet.suggest(username: found.username ?? "", in: roomId); if jet.errorMessage == nil { close() } }
                        }
                    } else {
                        Button("Invite \(found.name)") {
                            let (person, chosen, place) = (found, role, duties.isEmpty ? nil : duty)
                            // The check opens in its own window, above this sheet as it closes.
                            model.confirm(jet.inviteRequest(person, as: chosen, duty: place, to: room)) { proof in
                                Task { await jet.invite(person, as: chosen, duty: place, to: roomId, proof: proof, gate: model.human) }
                            }
                            close()
                        }
                        .bold()
                    }
                } footer: {
                    if !cannotInvite { Text("You confirm it's you, and they have to accept before they see anything.") }
                }
            }
        }
        .navigationTitle(cannotInvite ? "Suggest someone" : "Invite")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shown in the Lounge until this device has an account. Opens the same setup as first launch.
struct LoungeSetUpPrompt: View {
    @State private var showingSetup = false

    var body: some View {
        ContentUnavailableView {
            Label("Set up your account", systemImage: "person.crop.circle.badge.plus")
        } description: {
            Text("The Lounge carries private messages between Avalon apps. Set up once on this device.")
        } actions: {
            Button("Set up") { showingSetup = true }
                .buttonStyle(.borderedProminent)
        }
        .sheet(isPresented: $showingSetup) { OnboardingView() }
    }
}
