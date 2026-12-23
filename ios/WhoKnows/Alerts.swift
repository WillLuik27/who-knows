import Observation
import SwiftUI
import UserNotifications

/// Push notifications: asking once, handing this phone's address to the server, and opening the right tab on a tap.
@MainActor
@Observable
final class Alerts {
    static let shared = Alerts()
    /// The tab a tapped notification points to.
    var opened: String?
    var denied = false
    @ObservationIgnored private(set) var token: String?

    /// Asks once you've sent a question or an answer, when there's something to hear about. iOS shows its own question only once.
    func start() async {
        #if DEBUG
        if Mock.on { return }
        #endif
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
        let status = await center.notificationSettings().authorizationStatus
        denied = status == .denied
        if status == .authorized { UIApplication.shared.registerForRemoteNotifications() }
    }

    func save(_ hex: String) async {
        token = hex
        guard API.shared.session != nil else { return }
        #if DEBUG
        let sandbox = true
        #else
        let sandbox = false
        #endif
        try? await API.shared.run("save_device", ["token": hex, "sandbox": sandbox, "tz": TimeZone.current.identifier])
    }

    /// The app is open: clear what's on the lock screen.
    func seen() async {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        try? await API.shared.run("opened")
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in await Alerts.shared.save(hex) }
    }

    /// Nothing pops up while the app is open, because the new question is already on screen.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let tab = response.notification.request.content.userInfo["tab"] as? String
        Task { @MainActor in Alerts.shared.opened = tab }
        done()
    }
}
