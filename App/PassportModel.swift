// Map
// Does: The person's Passport in the app: receives requests from Engines, records answers, and imports engine files.
// Domain: Passport, PassportForm, PassportStamp, ManifestLink, EngineDescriptor, AuthorityRequest
// Interactions: I-12, I-13, I-14, I-15, I-16, I-21

import Foundation
import Model
import YAML
import Engine
import JetStream
import Passport

// Passport on this device. Engines (in each FlightTower) decide when to ask for a Form and
// which Badges and Credential levels are earned; the Passport only records. Nothing here goes through
// Jet-Stream. Files linked from the Manifest are copied into the app's own "Passport" folder on this iPhone.

extension AppModel {

    /// Every engine the app knows: each journey's installed engines (latest versions first) plus the engines
    /// in the installed hub files, so badges from finished or deleted journeys still count.
    var knownEngines: [EngineDescriptor] {
        var seen = Set<String>()
        var out: [EngineDescriptor] = []
        for engine in towers.flatMap(\.installedEngines) + hubs.allEngines where !seen.contains(engine.id) {
            seen.insert(engine.id)
            out.append(engine)
        }
        return out
    }

    /// Moves what the engines ask for into the Passport, records awards, and pops up the first new Form.
    /// Interaction I-13: Ask for a Form.
    func syncPassport() {
        guard !towers.isEmpty else { return }
        let now = Date()
        var newForm: PassportForm?
        var changed = false
        var raisedOn: [FlightTower] = []
        for tower in towers {
            for request in tower.passportRequests() {
                // Build 31: a built flight's Request authorization tile is an authority request on the leg,
                // not a Passport Form.
                if request.authorizer != nil {
                    if tower.raiseAuthority(from: request) != nil { raisedOn.append(tower) }
                    continue
                }
                let added = passport.receive(request, at: now)
                // Arrival Forms (build 26) wait for the person to arrive; they don't pop up on their own.
                if let form = added.form { if form.arrival == nil { newForm = newForm ?? form }; changed = true }
            }
        }
        if !raisedOn.isEmpty {
            for tower in raisedOn { saveTower(tower) }
            infoMessage = "\(raisedOn.count) authority request\(raisedOn.count == 1 ? "" : "s") waiting for you in the Inbox"
        }
        if awardPassport() { changed = true }
        if changed { savePassport(); refreshArrivals() }
        // Shown a moment later, so a sheet that is closing (such as Update status) is gone first.
        if presentedFormId == nil, let newForm {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(800))
                if self.presentedFormId == nil, self.passport.form(newForm.id)?.status == .pending {
                    self.presentedFormId = newForm.id
                }
            }
        }
    }

    /// Asks the engines which badges and credential levels the stamps now earn. Returns true if any were added.
    @discardableResult
    func awardPassport() -> Bool {
        let awards = EngineRunner.passportAwards(for: passport, engines: knownEngines, now: Date())
        guard !awards.isEmpty else { return false }
        passport.record(awards)
        if let badge = awards.badges.last {
            infoMessage = "Badge earned: \(badge.title)"
        } else if let credential = awards.credentials.last {
            infoMessage = "\(credential.title): \(credential.levelTitle)"
        }
        return true
    }

    // MARK: Forms

    /// The person says yes to a Form: it is verified and its Stamp placed.
    /// Interaction I-14: Answer a Form.
    func verifyForm(_ id: String, note: String, answers: [String: String] = [:]) {
        do {
            let stamp = try passport.verify(formId: id, note: note, answers: answers, at: Date())
            infoMessage = "Stamped: \(stamp.title)"
            awardPassport()
            savePassport()
            // What a built flight's tile promised is done now, unless it is only a self-report.
            if stamp.basis != .selfReported, let form = passport.form(id), let leg = form.ref?.boardingPassId,
               let tower = towers.first(where: { $0.journey.id == form.ref?.journeyId }), let captain = tower.captain?.id {
                perform(on: tower) { $0.settleTile(form.ruleId, on: leg, by: captain) }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        presentNextForm(after: id)
    }

    /// The Captain or Co-Captain approves a request. If an Engine's rule asked for it, that approval is the Stamp (build 44).
    /// Interaction I-21: Answer a permission request.
    func grantAuthority(_ request: AuthorityRequest, on tower: FlightTower, leg: BoardingPass) {
        let member = actingMemberId
        perform("Granted", on: tower) { t in
            try t.grantAuthority(request.id, by: member)
            guard let ruleId = request.ruleId, let engine = t.installedEngines.first(where: { $0.passport?.form(ruleId) != nil }),
                  let rule = engine.passport?.form(ruleId) else { return }
            passport.recordApproval(stampId: rule.stamp, title: rule.stampTitle ?? rule.title, engineId: engine.id,
                                    ref: EngineRunner.ref(for: leg, in: t.journey), by: t.journey.member(member)?.displayName ?? "the Captain", at: Date())
            t.settleTile(ruleId, on: leg.id, by: member)
            awardPassport()
            savePassport()
        }
    }

    /// The person says it didn't happen. No Stamp.
    func declineForm(_ id: String, note: String) {
        do {
            try passport.decline(formId: id, note: note.isEmpty ? nil : note, at: Date())
            savePassport()
        } catch {
            errorMessage = error.localizedDescription
        }
        presentNextForm(after: id)
    }

    /// "Verify an action": the person says they completed something. A known action counts toward badges;
    /// `action` nil is Other. An optional link (photo or video in their own cloud) is attached to the stamp.
    /// Interaction I-15: Record something you did.
    @discardableResult
    func verifyAction(_ action: KnownAction?, otherTitle: String, journeyId: String?, boardingPassId: String?,
                      happenedAt: Date, note: String, linkTitle: String, linkURL: String,
                      linkVisibility: ManifestVisibility) -> Bool {
        let t = towers.first { $0.journey.id == journeyId }
        let ref = t.map { tower in
            EngineRunner.ref(for: boardingPassId.flatMap { tower.journey.boardingPass($0) }, in: tower.journey)
        }
        let link = linkURL.trimmingCharacters(in: .whitespaces)
        if !link.isEmpty && link != "https://" && !link.lowercased().hasPrefix("https://") && !link.lowercased().hasPrefix("http://") {
            errorMessage = "A link must be a web address (https://)"
            return false
        }
        do {
            let stamp = try passport.verifyAction(stampId: action?.stampId, title: action?.title ?? otherTitle,
                                                  engineId: action?.engineId, ref: ref, happenedAt: happenedAt,
                                                  note: note, now: Date())
            let url = linkURL.trimmingCharacters(in: .whitespaces)
            if !url.isEmpty && url != "https://" {
                try passport.addLink(title: linkTitle.isEmpty ? stamp.title : linkTitle, location: url,
                                     visibility: linkVisibility, attachedTo: stamp.id, at: Date())
            }
            infoMessage = "Stamped: \(stamp.title)"
            awardPassport()
            savePassport()
            return true
        } catch {
            errorMessage = error.localizedDescription
            savePassport()
            return false
        }
    }

    /// "Later": the Form stays in the Passport, pending.
    func postponeForm() { presentedFormId = nil }

    /// Opens the next waiting Form after one is answered.
    private func presentNextForm(after id: String) {
        presentedFormId = passport.pendingForms.first { $0.id != id && ($0.arrival == nil || $0.arrivedAt != nil) }?.id
    }

    // MARK: Manifest

    /// Adds a web link as evidence.
    func addManifestLink(title: String, url: String, visibility: ManifestVisibility, attachedTo: String?) -> Bool {
        do {
            try passport.addLink(title: title, location: url, visibility: visibility, attachedTo: attachedTo, at: Date())
            savePassport()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Copies a file the person picked into the app's Passport folder and links it as personal or privately shared.
    func addManifestFile(from url: URL, title: String, visibility: ManifestVisibility, attachedTo: String?) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.createDirectory(at: passportMediaFolder, withIntermediateDirectories: true)
            let name = "\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)"
            try FileManager.default.copyItem(at: url, to: passportMediaFolder.appending(path: name))
            let label = title.trimmingCharacters(in: .whitespaces).isEmpty ? url.deletingPathExtension().lastPathComponent : title
            try passport.addLink(title: label, location: ManifestLink.localPrefix + name, visibility: visibility,
                                 attachedTo: attachedTo, at: Date())
            savePassport()
            return true
        } catch {
            errorMessage = "Could not add that file: \(error.localizedDescription)"
            return false
        }
    }

    /// Removes a link, and the copied file if there is one.
    func removeManifestLink(_ link: ManifestLink) {
        if let name = link.localFileName {
            try? FileManager.default.removeItem(at: passportMediaFolder.appending(path: name))
        }
        passport.removeLink(link.id)
        savePassport()
    }

    /// Where a link opens: the web address, or the copied file on this device.
    func openURL(for link: ManifestLink) -> URL? {
        if let name = link.localFileName { return passportMediaFolder.appending(path: name) }
        return URL(string: link.location)
    }

    var passportMediaFolder: URL { URL.documentsDirectory.appending(path: "Passport", directoryHint: .isDirectory) }

    // MARK: Persistence

    /// Writes the Passport to this device.
    func savePassport() {
        do { try SavedFile.write(try passport.save(), to: passportURL) } catch {
            errorMessage = "Passport save failed: \(error.localizedDescription)"
        }
    }

    /// Reads the Passport at launch.
    func loadPassport() {
        if let saved = SavedFile.load(passportURL, Passport.load) { passport = saved }
    }
}

// MARK: - Engine files (YAML + JavaScript)

extension AppModel {
    /// Installs or updates a package engine from an engine file an enterprise customer provides.
    /// Build 35: a person confirms it first, so no agent can install one.
    /// Interaction I-12: Install an engine.
    @MainActor
    func importEngine(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let engine = try EngineDescriptor.fromYAML(String(contentsOf: url, encoding: .utf8))
            guard let tower else { errorMessage = "Start a journey first"; return }
            if let refusal = tower.runner.trust.refusal(for: engine) { errorMessage = refusal; return }
            let member = actingMemberId
            confirm(.installEngine(engine, journey: tower.journey, by: member)) { proof in
                self.perform("Engine installed: \(engine.name) \(engine.version)", on: tower) { t in
                    try t.installEngine(engine, by: member, proof: proof)
                }
            }
        } catch {
            errorMessage = "Could not read that engine file: \(error.localizedDescription)"
        }
    }
}
