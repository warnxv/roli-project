import Foundation

struct ItemHistories {
    var values: [ItemHistory.Point] = []
    var raps: [ItemHistory.Point] = []
}

/// Combines Rolimons' long-term history with my snapshots (for the most recent points) and the current numbers.
enum ItemHistoryBuilder {
    static func build(id: Int64, rolimons: RolimonsItemHistory?, hasValue: Bool,
                      currentValue: Int?, currentRAP: Int?, now: Date = Date()) -> ItemHistories {
        let inventory = SnapshotStore.all()
        let market = MarketSnapshots.all()

        let snapshotValues = ItemHistory.series(
            for: id,
            sources: inventory.map { .init(date: $0.takenAt, values: $0.values) }
                + market.map { .init(date: $0.takenAt, values: $0.values) },
            current: nil)
        let snapshotRAPs = ItemHistory.series(
            for: id, sources: inventory.map { .init(date: $0.takenAt, values: $0.raps) }, current: nil)

        let rolimonsRAPs = rolimons?.rapPoints ?? []
        // Items without a Rolimons value use RAP as their value, so their value history is the RAP history.
        let rolimonsValues = hasValue ? (rolimons?.valuePoints ?? []) : rolimonsRAPs

        func current(_ value: Int?) -> [ItemHistory.Point] {
            value.map { [ItemHistory.Point(date: now, value: $0)] } ?? []
        }
        return ItemHistories(
            values: ItemHistory.merge([rolimonsValues, snapshotValues, current(currentValue)]),
            raps: ItemHistory.merge([rolimonsRAPs, snapshotRAPs, current(currentRAP)])
        )
    }
}
