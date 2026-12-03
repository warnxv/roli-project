import SwiftUI
import UserNotifications

@main
struct RoliTestApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var inventory = InventoryStore()
    @StateObject private var catalog = ItemCatalog()
    @StateObject private var trade = TradeStore()
    @StateObject private var risk = RiskStore()
    @StateObject private var thumbnails = ThumbnailStore()
    @Environment(\.scenePhase) private var scenePhase
    /// True only for a fresh launch; returning from the background never shows it again.
    @State private var showLaunch = true

    init() {
        // Segmented pickers: accent for the active segment, quiet grays otherwise.
        let seg = UISegmentedControl.appearance()
        seg.selectedSegmentTintColor = UIColor(red: 155 / 255, green: 140 / 255, blue: 1, alpha: 0.28)
        seg.backgroundColor = UIColor(white: 1, alpha: 0.04)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(white: 0.93, alpha: 1)], for: .selected)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(white: 0.6, alpha: 1)], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                HomeView()
                if showLaunch {
                    VaultLaunchView(load: {
                        async let inv: Void = inventory.loadIfStale()
                        async let cat: Void = catalog.reload(maxAge: Config.cacheMaxAge)
                        _ = await (inv, cat)
                    }, onFinished: { showLaunch = false })
                    .zIndex(1)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .tint(Theme.accent)
            .modifier(MonospacedDigits())
                .environmentObject(inventory)
                .environmentObject(catalog)
                .environmentObject(trade)
                .environmentObject(risk)
                .environmentObject(thumbnails)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { AdAlerts.schedule() }
        }
        .backgroundTask(.appRefresh(AdAlerts.taskId)) {
            await AdAlerts.check()
            AdAlerts.schedule()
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

/// Monospaced digits everywhere (iOS 16.4+); key numbers also set it on their fonts for older versions.
private struct MonospacedDigits: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.monospacedDigit()
        } else {
            content
        }
    }
}
