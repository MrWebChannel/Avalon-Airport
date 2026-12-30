// Map
// Does: The small picture next to every name: a photo when there is one, otherwise initials or an icon.
// Domain: Airline, CrewMember, BusinessContact
// Interactions: none

import SwiftUI
import UIKit
import Contacts
import Model
import Engine
import JetStream

// Build 42. Where a picture comes from, in this order:
//   1. you: the profile photo you chose. It stays on this device.
//   2. a firm: its photo in the person's own Contacts (only if they allowed it), else the https link on its
//      business card in the hub file.
//   3. otherwise the default: initials for a person, initials in a square for a firm, a chip for an AI agent.
// Nothing is sent anywhere to find a picture.

/// Who or what a name stands for, which decides its default picture.
enum NameKind: Hashable { case person, firm, agent }

/// The picture for one name. Reads the journeys and hubs to see whose name it is.
struct NamePicture: View {
    @Environment(AppModel.self) private var model
    @Environment(JetStream.self) private var jet
    @Environment(AddressBook.self) private var book
    let name: String
    var size: CGFloat = 28
    /// Set when the caller already knows; otherwise it is looked up.
    var kind: NameKind?
    @State private var contactPhoto: Data?

    var body: some View {
        let found = lookUp()
        Group {
            if let data = found.photo ?? contactPhoto, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let link = found.card?.photoURL, let url = URL(string: link) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { DefaultPicture(name: found.name, kind: found.kind, size: size) }
            } else {
                DefaultPicture(name: found.name, kind: found.kind, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: found.kind == .firm ? size * 0.24 : size / 2))
        // The name is always written next to it, so it isn't read twice.
        .accessibilityHidden(true)
        .task(id: name) { contactPhoto = found.card.flatMap { book.match($0)?.thumbnailImageData } }
    }

    /// Whose name this is.
    private func lookUp() -> (name: String, kind: NameKind, photo: Data?, card: BusinessContact?) {
        // "You", "You (customs)" and the signed-in person's own name.
        let isMe = name == "You" || name.hasPrefix("You ") || (jet.isSignedIn && name == jet.myName)
        if isMe { return (jet.isSignedIn ? jet.myName : "You", .person, jet.profilePhoto, nil) }
        if kind != .person, let airline = model.journeys.lazy.flatMap(\.airlines).first(where: { $0.displayName == name })
            ?? model.hubs.files.lazy.flatMap(\.packages).flatMap(\.airlines).first(where: { $0.displayName == name }) {
            return (name, .firm, nil, airline.contact?.sanitized())
        }
        if let kind { return (name, kind, nil, nil) }
        let crew = model.journeys.lazy.flatMap(\.crew).first { $0.displayName == name }
        return (name, crew?.kind == .agent ? .agent : .person, nil, nil)
    }
}

/// The picture when there is no photo: always the same color for the same name.
struct DefaultPicture: View {
    let name: String
    var kind: NameKind = .person
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            color
            if kind == .agent {
                Image(systemName: "cpu").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            } else {
                Text(LoungeMember.initials(of: name)).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(.white)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
        }
        .frame(width: size, height: size)
    }

    /// The same on every launch, which Swift's own hash isn't.
    private var color: Color { LoungeColors.color(name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }) }
}

/// A picture and the text beside it.
struct NameLine: View {
    let name: String
    /// What to write, when it is more than the name, such as "Waiting on Ana".
    var text: String?
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: 6) {
            NamePicture(name: name, size: size)
            Text(text ?? name)
        }
    }
}
