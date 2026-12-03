import SwiftUI

enum TradeSide: String, Identifiable {
    case give = "You give"
    case get = "You get"
    var id: String { rawValue }
}

@MainActor
final class TradeStore: ObservableObject {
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
}

struct TradeCalculatorView: View {
    @EnvironmentObject private var trade: TradeStore
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var thumbnails: ThumbnailStore
    @State private var pickingSide: TradeSide?

    var body: some View {
        List {
            side(.give, items: trade.give)
            side(.get, items: trade.get)
            summary
        }
        .cardList()
        .darkNavigationBar("Trade Calculator")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { trade.clear() }.foregroundColor(Theme.text)
            }
        }
        .sheet(item: $pickingSide) { side in
            ItemPickerSheet(catalog: catalog) { trade.add($0, to: side) }
                .environmentObject(thumbnails)
        }
    }

    private func side(_ side: TradeSide, items: [PickedItem]) -> some View {
        Section {
            darkRow {
                HStack {
                    TotalsLine(label: side.rawValue, items: items)
                    Spacer()
                    AddButton { pickingSide = side }
                }
            }
            if items.isEmpty {
                darkRow { note("No items") }
            }
            ForEach(items) { picked in
                darkRow { PickedItemRow(picked: picked) { trade.remove(picked) } }
            }
        }
    }

    private var summary: some View {
        let give = trade.give.totalValue
        let get = trade.get.totalValue
        let diff = get - give
        let verdict = TradeVerdict.evaluate(give: give, get: get)

        return Section {
            darkRow {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Difference").font(.caption).foregroundColor(Theme.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text((diff > 0 ? "+" : "") + diff.formatted())
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Theme.text)
                        if let pct = TradeVerdict.percent(give: give, get: get) {
                            Text(String(format: "%+.1f%%", pct))
                                .font(.subheadline)
                                .foregroundColor(Theme.muted)
                        }
                    }
                    Text("RAP difference \((trade.get.totalRAP - trade.give.totalRAP).formatted())")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                    if let verdict {
                        Text(verdict.rawValue)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(Theme.text)
                            .padding(.top, 4)
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }
}

/// "+ Add" pill used by the calculators.
struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Add", systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.cardRaised)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
