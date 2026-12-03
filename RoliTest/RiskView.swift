import SwiftUI

@MainActor
final class RiskStore: ObservableObject {
    @Published var give: [PickedItem] = []
    @Published var get: [PickedItem] = []

    func add(_ item: CatalogItem, to side: TradeSide) {
        switch side {
        case .give: give.append(PickedItem(item: item))
        case .get: get.append(PickedItem(item: item))
        }
    }

    func remove(_ picked: PickedItem) {
        give.removeAll { $0.id == picked.id }
        get.removeAll { $0.id == picked.id }
    }

    func clear() {
        give = []
        get = []
    }

    /// How many copies of an item are already on the "You give" side.
    func givingCount(of assetId: Int64) -> Int {
        give.filter { $0.item.id == assetId }.count
    }
}

struct RiskView: View {
    @EnvironmentObject private var risk: RiskStore
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var inventory: InventoryStore
    @EnvironmentObject private var thumbnails: ThumbnailStore
    @State private var pickingSide: TradeSide?
    @State private var history: [RiskAnalyzer.ValueHistoryPoint] = []

    private var items: [CatalogItem] { (risk.give + risk.get).map(\.item) }

    var body: some View {
        List {
            side(.give, items: risk.give, empty: "Add items from your inventory.")
            side(.get, items: risk.get, empty: "Add any limited.")
            assessment
        }
        .cardList()
        .darkNavigationBar("Risk")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { risk.clear() }.foregroundColor(Theme.text)
            }
        }
        .sheet(item: $pickingSide) { side in
            Group {
                switch side {
                case .give:
                    OwnedItemPickerSheet(inventory: inventory, catalog: catalog, used: risk.givingCount(of:)) { risk.add($0, to: .give) }
                case .get:
                    ItemPickerSheet(catalog: catalog) { risk.add($0, to: .get) }
                }
            }
            .environmentObject(thumbnails)
        }
        .onAppear {
            history = SnapshotStore.all().map { .init(date: $0.takenAt, values: $0.values) }
        }
    }

    private func side(_ side: TradeSide, items: [PickedItem], empty: String) -> some View {
        Section {
            darkRow {
                HStack {
                    TotalsLine(label: side.rawValue, items: items)
                    Spacer()
                    AddButton { pickingSide = side }
                }
            }
            if items.isEmpty {
                darkRow { note(empty) }
            }
            ForEach(items) { picked in
                darkRow { PickedItemRow(picked: picked) { risk.remove(picked) } }
            }
        }
    }

    @ViewBuilder
    private var assessment: some View {
        let items = self.items
        let warnings = RiskAnalyzer.warnings(for: items, history: history)
        if let level = RiskAnalyzer.level(items: items, warnings: warnings) {
            Section {
                darkRow {
                    HStack(spacing: 10) {
                        Image(systemName: symbol(for: level))
                            .font(.system(size: 22))
                            .foregroundColor(Theme.text)
                        Text(level.rawValue)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(Theme.text)
                    }
                    .padding(.vertical, 6)
                }
                if warnings.isEmpty {
                    darkRow { note("No warnings.") }
                }
                ForEach(warnings) { warning in
                    darkRow {
                        ItemLink(id: warning.itemId, name: warning.itemName) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(warning.itemName)
                                    .font(.caption)
                                    .foregroundColor(Theme.muted)
                                Text(warning.message)
                                    .font(.subheadline.weight(warning.isSevere ? .semibold : .regular))
                                    .foregroundColor(Theme.text)
                            }
                        }
                    }
                }
            } footer: {
                Text("Value drops use your own snapshots, so they only show for items you've owned.")
                    .font(.caption2)
                    .foregroundColor(Theme.faint)
            }
        }
    }

    private func symbol(for level: RiskLevel) -> String {
        switch level {
        case .safe: return "checkmark.shield"
        case .caution: return "exclamationmark.triangle"
        case .avoid: return "xmark.octagon"
        }
    }
}

/// Picker listing only the limiteds I own, with how many copies are still available to add.
struct OwnedItemPickerSheet: View {
    @ObservedObject var inventory: InventoryStore
    @ObservedObject var catalog: ItemCatalog
    /// Copies of an item already picked.
    let used: (Int64) -> Int
    let onPick: (CatalogItem) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lookup = Dictionary(catalog.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                List {
                    if let rows = inventory.state?.rows {
                        if rows.isEmpty {
                            darkRow {
                                Text("No limiteds found in your inventory.").font(.footnote).foregroundColor(Theme.muted)
                            }
                        }
                        ForEach(rows) { row in
                            let item = CatalogItem.owned(assetId: row.assetId, name: row.name,
                                                         value: row.value, rap: row.rap, lookup: lookup)
                            let available = row.count - used(row.assetId)
                            darkRow {
                                Button {
                                    onPick(item)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 10) {
                                        CatalogItemLine(item: item)
                                        Text("×\(available)")
                                            .font(.caption)
                                            .foregroundColor(Theme.muted)
                                    }
                                }
                                .disabled(available <= 0)
                                .opacity(available <= 0 ? 0.4 : 1)
                            }
                        }
                    } else if inventory.isLoading {
                        darkRow { ProgressView().tint(Theme.muted) }
                    } else {
                        darkRow {
                            Text(inventory.errorMessage ?? "Your inventory hasn't loaded yet.")
                                .font(.footnote)
                                .foregroundColor(Theme.muted)
                        }
                    }
                }
                .cardList()
            }
            .darkNavigationBar("Your Items")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundColor(Theme.text)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await catalog.reload()
            await inventory.loadIfStale()
        }
    }
}
