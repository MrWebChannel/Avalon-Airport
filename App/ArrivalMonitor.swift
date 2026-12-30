// Map
// Does: Notices when the person arrives at a place a Form names, within its time window, and opens that Form.
// Domain: ArrivalSpec, PassportForm
// Interactions: I-17

import Foundation
import CoreLocation
import UserNotifications
import Model

// Build 26: arrival checks. A Form with a place (an Arrive tile in a built flight) gets a circle around that
// place. When the person enters it during the time window (appointment time ± the window, or the leg's due
// day), Avalon notes when, sends a notification, and opens the Form. Location only asks: the person's yes
// is the Stamp. Nothing about where the person is leaves the phone, and no trail is kept.
//
// iOS limits an app to 20 watched places, so only the next 20 open arrival checks are watched.

/// Created on the main thread (by AppModel), so Core Location calls the delegate there too.
final class ArrivalMonitor: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    /// Called with a Form id when the person is inside its circle.
    var onEnter: ((String) -> Void)?
    private static let prefix = "avalon.arrival."

    override init() {
        super.init()
        manager.delegate = self
    }

    var isAvailable: Bool { CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) }

    /// Watches the circles for these Forms (at most 20) and stops watching any others.
    func watch(_ forms: [(form: PassportForm, window: DateInterval)]) {
        guard isAvailable else { return }
        let chosen = forms.sorted { $0.window.start < $1.window.start }.prefix(20)
        if !chosen.isEmpty {
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
            default: break
            }
        }
        let wanted = Set(chosen.map { Self.prefix + $0.form.id })
        for region in manager.monitoredRegions where region.identifier.hasPrefix(Self.prefix) && !wanted.contains(region.identifier) {
            manager.stopMonitoring(for: region)
        }
        let watching = Set(manager.monitoredRegions.map(\.identifier))
        for entry in chosen {
            guard let spec = entry.form.arrival, let lat = spec.latitude, let lon = spec.longitude else { continue }
            let id = Self.prefix + entry.form.id
            let radius = min(Double(spec.radiusMeters), manager.maximumRegionMonitoringDistance)
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lon), radius: radius, identifier: id)
            region.notifyOnEntry = true
            region.notifyOnExit = false
            if !watching.contains(id) { manager.startMonitoring(for: region) }
            // Already there when the window opens or the app starts: entering never fires, so ask.
            manager.requestState(for: region)
        }
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        entered(region.identifier)
    }

    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard state == .inside else { return }
        entered(region.identifier)
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {}

    /// The phone says the person is inside a watched circle: passes the Form's id on.
    private func entered(_ identifier: String) {
        guard identifier.hasPrefix(Self.prefix) else { return }
        onEnter?(String(identifier.dropFirst(Self.prefix.count)))
    }

    /// "You're at Seabright Primary Care. Confirm you arrived?"
    static func notify(form: PassportForm) {
        let content = UNMutableNotificationContent()
        content.title = "You've arrived"
        content.body = "You're at \(form.arrival?.address ?? form.title). Open Avalon to confirm you arrived."
        content.sound = .default
        content.userInfo = ["formId": form.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: prefix + form.id, content: content, trigger: nil))
    }
}

extension AppModel {
    /// The leg's due date for a Form (the arrival window falls back to that day).
    func legDue(for form: PassportForm) -> Date? {
        guard let ref = form.ref, let bpId = ref.boardingPassId else { return nil }
        return journeys.first { $0.id == ref.journeyId }?.boardingPasses.first { $0.id == bpId }?.eta
    }

    /// Re-arms the arrival checks: open arrival Forms whose window hasn't closed and opens within a day.
    func refreshArrivals(now: Date = Date()) {
        arrivals.onEnter = { [weak self] id in self?.arrived(formId: id) }
        let entries: [(form: PassportForm, window: DateInterval)] = passport.forms.compactMap { form in
            guard form.status == .pending, form.arrivedAt == nil, form.arrival?.hasLocation == true,
                  let w = form.arrivalWindow(legDue: legDue(for: form)),
                  w.end > now, w.start < now.addingTimeInterval(86_400) else { return nil }
            return (form, w)
        }
        arrivals.watch(entries)
    }

    /// The phone says the person is inside a Form's circle. Inside its window: note it, notify, open the Form.
    /// Interaction I-17: Arrive at a place.
    func arrived(formId: String, now: Date = Date()) {
        guard let form = passport.form(formId), form.status == .pending, form.arrivedAt == nil,
              let w = form.arrivalWindow(legDue: legDue(for: form)), w.contains(now) else { return }
        passport.markArrived(formId: formId, at: now)
        savePassport()
        if let updated = passport.form(formId) { ArrivalMonitor.notify(form: updated) }
        if presentedFormId == nil { presentedFormId = formId }
        refreshArrivals(now: now)
    }

    /// The person sets (or clears) the appointment time the arrival check is armed around.
    func setAppointment(formId: String, at time: Date?) {
        passport.setAppointment(formId: formId, at: time)
        savePassport()
        refreshArrivals()
    }

    /// Opening the app (for example from the arrival notification) brings up a Form the phone noticed arriving.
    func presentArrivedForm(now: Date = Date()) {
        guard presentedFormId == nil,
              let form = passport.forms.first(where: { $0.status == .pending && ($0.arrivedAt.map { now.timeIntervalSince($0) < 3 * 3600 } ?? false) })
        else { return }
        presentedFormId = form.id
    }
}
