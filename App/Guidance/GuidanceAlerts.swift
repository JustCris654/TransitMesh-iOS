import Foundation
import Guidance
import Observation
import UIKit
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
    /// iOS shows nothing then, not even over the app: only the page of the guidance can tell an alert.
    var needPage: Bool { permission == .refused || permission == .notAsked }
    /// With the app in front. The page says the same as an alert, larger: who has seen it has read the alert.
    @ObservationIgnored var isPageInSight = false {
        didSet { if isPageInSight { center.removeDeliveredNotifications(withIdentifiers: [Self.alert, Self.stopped]) } }
    }
    @ObservationIgnored var openPage: () -> Void = {}

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var shown: MessageWords?
    /// The last silent one.
    @ObservationIgnored private var change: Task<Void, Never>?
    /// An alert of the process before this one that its state does not know, and when it was found.
    @ObservationIgnored private var unsaved: (words: MessageWords, at: ContinuousClock.Instant)?
    /// The alert that stands came while the traveller did not have the page before them.
    @ObservationIgnored private var isUnseen = false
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

    /// With what an earlier process has saved.
    func begin(with guide: Guide) { shown = Self.words(guide) }

    /// What it has left on the lock screen can be another thing. An older one, when it was stopped while a silent change waited:
    /// that is made now. Or a newer one, when it was stopped right after an alert: that is not heard again. Before the first
    /// second of the guidance, which gives what was due since then.
    func compare() async {
        guard let left = await onLockScreen, left != shown else { return }
        unsaved = (left, .now)
        if let shown { change = Task { await change(to: shown) } }
    }

    private var onLockScreen: MessageWords? {
        get async {
            let there = await center.deliveredNotifications().first { $0.request.identifier == Self.alert }?.request.content
            return there.map { MessageWords(title: $0.title, body: $0.body.isEmpty ? nil : $0.body) }
        }
    }

    /// After each event. `isNew`: it is heard. Else it only stays, changes in silence, or goes. Returns whether the traveller
    /// has the page before them, which can be because of this alert.
    func update(_ guide: Guide, isNew: Bool) -> Bool {
        show(guide, isNew: isNew)
        isUnseen = !isPageInSight && guide.alert != nil && (isNew || isUnseen)
        // The notifications can have been switched off before the alert came: the app reads that only when it comes to the front.
        guard isUnseen, needPage, UIApplication.shared.applicationState == .active else { return isPageInSight }
        isUnseen = false
        openPage()
        return true
    }

    private func show(_ guide: Guide, isNew: Bool) {
        // The words and not only the alert: in "Scendi alla prossima" the time of the next ride can move.
        let words = Self.words(guide)
        guard isNew || words != shown else { return }
        let isThere = shown != nil
        shown = words
        change?.cancel()
        guard let words else {
            return center.removeDeliveredNotifications(withIdentifiers: [Self.alert])
        }
        if isNew {
            // Until the traveller is found after a pause it can take some seconds.
            let wasHeard = unsaved.map { $0.words == words && $0.at.duration(to: .now) < .seconds(30) } ?? false
            unsaved = nil
            return give(Self.alert, words, isHeard: !wasHeard)
        }
        guard isThere else { return give(Self.alert, words, isHeard: false) }
        change = Task { await change(to: words) }
    }

    /// In silence, and only while the alert is still there: who has cleared it, or opened the guidance, has read it.
    private func change(to words: MessageWords) async {
        // At the edge of a minute the words go back and forth, and for iOS each change is a new notification. One that was given
        // just now is not there yet either.
        try? await Task.sleep(for: .seconds(5))
        guard let old = await onLockScreen, !Task.isCancelled, old != words else { return }
        give(Self.alert, words, isHeard: false)
    }

    private static func words(_ guide: Guide) -> MessageWords? {
        guide.alert.flatMap(GuidanceTexts(guide: guide, now: guide.now).words)
    }

    func end() {
        shown = nil
        change?.cancel()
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
        // One with the same identifier takes the place of the one before.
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
        if isPageInSight { return present(.sound) }
        present(notification.request.content.sound == nil ? .list : [.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler finish: @escaping () -> Void
    ) {
        openPage()
        finish()
    }
}
