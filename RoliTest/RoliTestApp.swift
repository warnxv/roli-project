import SwiftUI
import UserNotifications

@main
struct RoliTestApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var inventory = InventoryStore()
    @StateObject private var playerSearch = PlayerSearchStore()
    @StateObject private var catalog = ItemCatalog()
    @StateObject private var trade = TradeStore()
    @StateObject private var risk = RiskStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(inventory)
                .environmentObject(playerSearch)
                .environmentObject(catalog)
                .environmentObject(trade)
                .environmentObject(risk)
        }
    }
}

/// Lets notifications show as a banner even while the app is open in the foreground.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
