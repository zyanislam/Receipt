import BackgroundTasks
import UserNotifications

/// Pop-ups for news from friends. They're made on this iPhone when the app hears from the email service:
/// while it's open, or when iOS lets it look in the background. (Instant pushes need a paid Apple account.)
@MainActor
final class Notifier: NSObject {
    /// The same as in Info.plist, which also makes it from the bundle ID.
    static let refreshTask = "\(Bundle.main.bundleIdentifier ?? "receipt").refresh"

    private let router: Router
    private var center: UNUserNotificationCenter { .current() }

    init(router: Router) {
        self.router = router
        super.init()
        center.delegate = self
    }

    /// Asks once. After that, iOS Settings decides.
    func askPermission() async {
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func post(_ news: [(activity: Activity, hangout: Hangout)]) {
        for (activity, hangout) in news {
            let content = UNMutableNotificationContent()
            content.title = activity.text(in: hangout)
            content.body = activity.kind == .saysPaid
                ? String(localized: "\(hangout.title) · Tap to confirm it arrived")
                : hangout.title
            content.sound = .default
            content.threadIdentifier = hangout.id.uuidString
            content.userInfo = ["hangout": hangout.id.uuidString]
            // One per payment: newer news replaces older.
            center.add(UNNotificationRequest(identifier: activity.requestID.uuidString, content: content, trigger: nil))
        }
    }

    /// One per bill: "2 of 3 so far" replaces "1 of 3 so far".
    func post(_ news: [(news: PickNews, hangout: Hangout)]) {
        for (news, hangout) in news {
            let content = UNMutableNotificationContent()
            content.title = news.title
            content.body = news.body
            content.sound = .default
            content.threadIdentifier = hangout.id.uuidString
            content.userInfo = ["bill": news.billID.uuidString]
            center.add(UNNotificationRequest(identifier: news.billID.uuidString, content: content, trigger: nil))
        }
    }

    /// The number on the app icon.
    func showCount(_ count: Int) {
        center.setBadgeCount(count)
        if count == 0 { center.removeAllDeliveredNotifications() }
    }

    /// iOS chooses the real time: usually after 15 minutes or more, and less often for apps rarely opened.
    func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

/// iOS wants its completion handlers called on the main thread. The `async` versions of these
/// methods call them from another one, which crashes the app when a notification is tapped.
extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let hangoutID = (info["hangout"] as? String).flatMap(UUID.init), billID = (info["bill"] as? String).flatMap(UUID.init)
        MainActor.assumeIsolated {
            if let hangoutID { router.settle(hangoutID) }
            if let billID { router.check(billID) }
        }
        completionHandler()
    }
}
