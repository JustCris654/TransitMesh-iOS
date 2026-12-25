import Foundation
import Guidance
import Observation
import UserNotifications

/// What the traveller hears with the phone in the pocket: notifications of the app itself.
///
/// There is one alert at a time, and it stays on the lock screen only as long as it is true. A second notification waits for
/// the case that the guidance stops, which the app cannot tell any more then.
@Observable
final class GuidanceAlerts: NSObject {
    /// What the settings of iOS leave of an alert.
    enum Permission {
        case notAsked, refused
        /// Together with others at an hour of the day.
        case late
        case silent
        /// Silent while a Focus is on.
        case normal
        /// Also through a Focus, which needs `TimeSensitive.entitlements`.
        case urgent
    }

    /// `nil`: not read yet.
    private(set) var permission: Permission?
    /// With the app in front. The page says the same as an alert, larger.
    @ObservationIgnored var isPageInSight = false {
        didSet { if isPageInSight { center.removeDeliveredNotifications(withIdentifiers: [Self.stopped]) } }
    }
    @ObservationIgnored var onTap: () -> Void = {}

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var shown: Message?
    @ObservationIgnored private var postponedAt: ContinuousClock.Instant?

    private static let (alert, stopped) = ("guidance", "guidance-stopped")

    override init() {
        super.init()
        // A tap can start the app: iOS wants it before the launch is over.
        center.delegate = self
    }

    // MARK: The permission

    func readPermission() async {
        let settings = await center.notificationSettings()
        permission =
            switch settings.authorizationStatus {
            case .notDetermined: .notAsked
            case .denied: .refused
            case _ where settings.soundSetting != .enabled: .silent
            case _ where settings.timeSensitiveSetting == .enabled: .urgent
            case _ where settings.scheduledDeliverySetting == .enabled: .late
            default: .normal
            }
    }

    /// Only after a tap that explains why.
    func request() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await readPermission()
    }

    // MARK: The alert

    /// With what an earlier process left on the lock screen.
    func begin(with alert: Message?) { shown = alert }

    /// After each event. `isNew`: it is heard. Else it only stays, changes in silence, or goes.
    func update(_ guide: Guide, isNew: Bool) {
        guard isNew || guide.alert != shown else { return }
        shown = guide.alert
        guard let words = guide.alert.flatMap(GuidanceTexts(guide: guide, now: guide.now).words) else {
            return center.removeDeliveredNotifications(withIdentifiers: [Self.alert])
        }
        // One with the same identifier takes the place of the one before.
        give(Self.alert, words, isHeard: isNew)
    }

    func end() {
        shown = nil
        cancelStopped()
        center.removeDeliveredNotifications(withIdentifiers: [Self.alert, Self.stopped])
    }

    private func give(_ identifier: String, _ words: MessageWords, isHeard: Bool = true, after seconds: TimeInterval? = nil) {
        let content = UNMutableNotificationContent()
        content.title = words.title
        content.body = words.body ?? ""
        content.sound = isHeard ? .default : nil
        // Without the entitlement iOS takes it for a normal one.
        content.interruptionLevel = isHeard ? .timeSensitive : .passive
        let trigger = seconds.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    // MARK: The safety net

    /// Every second while the guidance runs: when nobody does it for three minutes, the traveller hears that it has stopped.
    func postponeStopped() {
        if let postponedAt, postponedAt.duration(to: .now) < .seconds(30) { return }
        postponedAt = .now
        // What was told while the app did not run. And an alert that lasted for a moment can still be there: iOS shows it only
        // some milliseconds after it was given, and forgets that it was taken back in the meantime.
        center.removeDeliveredNotifications(withIdentifiers: shown == nil ? [Self.alert, Self.stopped] : [Self.stopped])
        give(
            Self.stopped,
            .init(title: String(localized: "La guida si è fermata"), body: String(localized: "Apri TransitMesh per continuare.")),
            after: 180)
    }

    /// Who has arrived counts on nothing any more, also when they close the app.
    func cancelStopped() {
        postponedAt = nil
        center.removePendingNotificationRequests(withIdentifiers: [Self.stopped])
    }

    /// The guidance cannot go on. Not again when that was told already.
    func tellStopped() async {
        center.removeDeliveredNotifications(withIdentifiers: [Self.alert])
        guard await center.pendingNotificationRequests().contains(where: { $0.identifier == Self.stopped }) else { return }
        // One that is given at once does not take the place of one that waits.
        center.removePendingNotificationRequests(withIdentifiers: [Self.stopped])
        give(
            Self.stopped,
            .init(title: String(localized: "La guida si è fermata"), body: String(localized: "Avviala di nuovo dal viaggio.")))
    }
}

extension GuidanceAlerts: UNUserNotificationCenterDelegate {
    /// With the app in front.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler present: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // The app runs again, and its page says how it stands.
        if notification.request.identifier == Self.stopped { return present([]) }
        present(isPageInSight ? .sound : [.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler finish: @escaping () -> Void
    ) {
        onTap()
        finish()
    }
}
