import BackgroundTasks
import Foundation
import UserNotifications

/// Background check for new ads requesting my items. iOS decides when it actually runs.
enum AdAlerts {
    static let taskId = "com.warnxv.rolitest.adcheck"
    /// Item pages checked per background run (highest value first), to stay inside iOS's time limit.
    static let maxItemPages = 10

    static func schedule() {
        guard AdAlertStore.load().enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskId)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("AdAlerts: schedule failed: \(error)")
        }
    }

    /// Asks for notification permission and turns checks on (true when allowed).
    static func enable() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        var state = AdAlertStore.load()
        state.enabled = granted
        AdAlertStore.save(state)
        if granted {
            schedule()
            await check()   // seeds the memory now, so the first background run only reports new ads
        }
        return granted
    }

    static func disable() {
        var state = AdAlertStore.load()
        state.enabled = false
        AdAlertStore.save(state)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskId)
    }

    /// One check. Never throws: anything that fails is logged and skipped.
    static func check() async {
        var state = AdAlertStore.load()
        guard state.enabled else { return }
        guard let inventory = Disk.load(InventoryState.self, from: "inventory_state.json") else {
            print("AdAlerts: no cached inventory, skipping")
            return
        }
        guard let catalog = try? await RolimonsAPI.items(maxAge: Config.cacheMaxAge) else {
            print("AdAlerts: no Rolimons values, skipping")
            return
        }
        let items = CatalogItem.all(from: catalog)
        let values = Dictionary(items.map { ($0.id, $0.value) }, uniquingKeysWith: { a, _ in a })
        let names = Dictionary(items.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let owned = Set(inventory.rows.map(\.assetId))
        let pages = inventory.rows.sorted { $0.value > $1.value }.prefix(maxItemPages).map(\.assetId)

        let result = await RolimonsMarket.adsForItems(pages, maxAge: Config.rolimonsMinRefetchInterval)
        if result.failures > 0 { print("AdAlerts: \(result.failures) sources skipped") }
        let matches = AdMatch.find(in: result.ads, owned: owned, values: values)
        let fresh = state.takeNew(matches)
        AdAlertStore.save(state)
        guard !fresh.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        for match in fresh.prefix(AdAlertState.maxNotificationsPerCheck) {
            let content = UNMutableNotificationContent()
            content.title = "New ad for your item"
            content.body = AdAlertText.body(match, names: names)
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "ad-\(match.id)", content: content, trigger: nil))
        }
        if fresh.count > AdAlertState.maxNotificationsPerCheck {
            let content = UNMutableNotificationContent()
            content.title = "More trade ads"
            content.body = "\(fresh.count - AdAlertState.maxNotificationsPerCheck) more new ads want your items. Open Trade Ad Matches."
            try? await center.add(UNNotificationRequest(identifier: "ad-more-\(Date().timeIntervalSince1970)", content: content, trigger: nil))
        }
    }
}
