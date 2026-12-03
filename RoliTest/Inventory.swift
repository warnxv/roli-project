import Foundation

enum Trend: String, Codable {
    case up, down, none

    static func between(old: Int?, new: Int) -> Trend {
        guard let old else { return .none }
        if new > old { return .up }
        if new < old { return .down }
        return .none
    }
}

/// One limited in the list. Multiple copies of the same item are grouped.
struct InventoryRow: Codable, Identifiable {
    let assetId: Int64
    let name: String
    let count: Int
    /// Value per copy: the Rolimons value, or RAP when the item has no Rolimons value.
    let value: Int
    let rap: Int
    let valueTrend: Trend
    let thumbnailURL: String?

    var id: Int64 { assetId }
}

/// Everything the My Inventory screen shows. Cached on disk so the screen opens instantly.
struct InventoryState: Codable {
    let fetchedAt: Date
    let username: String
    let displayName: String
    let headshotURL: String?
    let rows: [InventoryRow]
    let totalValue: Int
    let totalRAP: Int
    let totalValueTrend: Trend
    let totalRAPTrend: Trend
    let inventoryHidden: Bool
}

/// Values at one moment in time, used to draw change arrows.
struct InventorySnapshot: Codable {
    let takenAt: Date
    let totalValue: Int
    let totalRAP: Int
    /// Per-copy value and RAP keyed by asset ID.
    let values: [String: Int]
    let raps: [String: Int]
}

enum SnapshotStore {
    private static let file = "inventory_snapshots.json"
    private static let maxKept = 500

    static func all() -> [InventorySnapshot] {
        Disk.load([InventorySnapshot].self, from: file) ?? []
    }

    static func latest() -> InventorySnapshot? { all().last }

    static func append(_ snapshot: InventorySnapshot) {
        var list = all()
        list.append(snapshot)
        if list.count > maxKept { list.removeFirst(list.count - maxKept) }
        Disk.save(list, to: file)
    }
}

enum InventoryService {
    static func load(userId: Int64, rolimonsMaxAge: TimeInterval, trackSnapshots: Bool) async throws -> InventoryState {
        async let userTask = RobloxAPI.user(userId)
        async let headshotTask = RobloxAPI.headshotURL(userId)
        async let collectiblesTask = RobloxAPI.collectibles(userId)
        async let rolimonsTask = RolimonsAPI.items(maxAge: rolimonsMaxAge)

        let user = try await userTask
        let collectiblesResult = try await collectiblesTask
        let rolimons = try await rolimonsTask
        let headshot = await headshotTask

        let owned: [RobloxAPI.Collectible]
        let hidden: Bool
        switch collectiblesResult {
        case let .items(items): owned = items; hidden = false
        case .privateInventory: owned = []; hidden = true
        }

        // Drop items Roblox no longer treats as limited (e.g. classic faces migrated to Dynamic Heads).
        let stale = await LimitedStatus.nonLimitedAssets(among: Array(Set(owned.map(\.assetId))))
        let grouped = Dictionary(grouping: owned.filter { !stale.contains($0.assetId) }, by: \.assetId)
        let thumbnails = await RobloxAPI.assetThumbnails(Array(grouped.keys))
        let previous = trackSnapshots ? SnapshotStore.latest() : nil

        var rows: [InventoryRow] = []
        for (assetId, copies) in grouped {
            let key = String(assetId)
            let rolimonsItem = rolimons.items[key]
            // Ownership comes only from Roblox; value and RAP come from Rolimons
            // (Roblox's RAP is a fallback for items Rolimons doesn't list).
            let rap = rolimonsItem?.rap ?? copies.first?.recentAveragePrice ?? 0
            let value = rolimonsItem?.value ?? rap
            rows.append(InventoryRow(
                assetId: assetId,
                name: copies.first?.name ?? rolimonsItem?.name ?? "Item \(assetId)",
                count: copies.count,
                value: value,
                rap: rap,
                valueTrend: Trend.between(old: previous?.values[key], new: value),
                thumbnailURL: thumbnails[assetId]
            ))
        }
        rows.sort { ($0.value * $0.count, $0.name) > ($1.value * $1.count, $1.name) }

        let totalValue = rows.reduce(0) { $0 + $1.value * $1.count }
        let totalRAP = rows.reduce(0) { $0 + $1.rap * $1.count }

        // Only snapshot real data: an empty (or hidden) inventory would wipe out the comparison baseline.
        if trackSnapshots && !rows.isEmpty {
            SnapshotStore.append(InventorySnapshot(
                takenAt: Date(),
                totalValue: totalValue,
                totalRAP: totalRAP,
                values: Dictionary(uniqueKeysWithValues: rows.map { (String($0.assetId), $0.value) }),
                raps: Dictionary(uniqueKeysWithValues: rows.map { (String($0.assetId), $0.rap) })
            ))
        }

        return InventoryState(
            fetchedAt: Date(),
            username: user.name,
            displayName: user.displayName,
            headshotURL: headshot,
            rows: rows,
            totalValue: totalValue,
            totalRAP: totalRAP,
            totalValueTrend: rows.isEmpty ? .none : Trend.between(old: previous?.totalValue, new: totalValue),
            totalRAPTrend: rows.isEmpty ? .none : Trend.between(old: previous?.totalRAP, new: totalRAP),
            inventoryHidden: hidden
        )
    }
}

@MainActor
final class InventoryStore: ObservableObject {
    @Published private(set) var state: InventoryState?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private static let cacheFile = "inventory_state.json"

    init() {
        state = Disk.load(InventoryState.self, from: Self.cacheFile)
    }

    /// Called when the screen opens: only hits the network if the cached data is stale.
    func loadIfStale() async {
        if let state, Date().timeIntervalSince(state.fetchedAt) < Config.cacheMaxAge { return }
        await refresh(force: false)
    }

    /// Pull-to-refresh forces a reload (Rolimons is still reused if fetched within the last minute).
    func refresh(force: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let fresh = try await InventoryService.load(
                userId: Config.robloxUserId,
                rolimonsMaxAge: force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge,
                trackSnapshots: true
            )
            state = fresh
            errorMessage = nil
            Disk.save(fresh, to: Self.cacheFile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
