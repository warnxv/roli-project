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
    @EnvironmentObject private var inventory: InventoryStore
    @StateObject private var their = TheirInventoryModel()
    @State private var pickingSide: TradeSide?

    var body: some View {
        List {
            side(.give, items: trade.give)
            side(.get, items: trade.get)
            summary
            counterOffer
        }
        .cardList()
        .darkNavigationBar("Trade Calculator")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { trade.clear() }.foregroundColor(Theme.accent)
            }
        }
        .sheet(item: $pickingSide) { side in
            ItemPickerSheet(catalog: catalog) { trade.add($0, to: side) }
                .environmentObject(thumbnails)
        }
        .task { await inventory.loadIfStale() }
    }

    private var suggestions: [CounterSuggestion] {
        CounterOffer.suggestions(
            give: trade.give.map(\.item), get: trade.get.map(\.item),
            myItems: ownedCatalogItems(inventory.state?.rows ?? [], lookup: catalog.byId),
            theirItems: their.inventory.map { catalogItems(of: $0, lookup: catalog.byId) })
    }

    private var counterOffer: some View {
        let list = suggestions
        let unfair = TradeVerdict.evaluate(give: trade.give.totalValue, get: trade.get.totalValue)
            .map { $0 != .fair } ?? false
        return Section {
            darkRow { TheirUsernameRow(model: their) }
            if unfair {
                if list.isEmpty {
                    darkRow { note("No single change makes this fair.") }
                }
                ForEach(list) { suggestion in
                    darkRow {
                        Button { apply(suggestion) } label: { SuggestionLine(suggestion: suggestion) }
                            .buttonStyle(.plain)
                    }
                }
            }
        } header: {
            sectionTitle("Counter-offer")
        } footer: {
            if unfair {
                Text("Tap a suggestion to apply it. Uses your inventory\(their.inventory == nil ? "" : " and theirs").")
                    .font(.caption2).foregroundColor(Theme.faint)
            }
        }
    }

    private func apply(_ suggestion: CounterSuggestion) {
        switch suggestion.action {
        case let .removeGive(item):
            if let picked = trade.give.first(where: { $0.item.id == item.id }) { trade.remove(picked) }
        case let .addGive(item):
            trade.add(item, to: .give)
        case let .addGet(item):
            trade.add(item, to: .get)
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

/// One counter-offer suggestion: thumbnail, what to do, resulting difference.
struct SuggestionLine: View {
    let suggestion: CounterSuggestion

    var body: some View {
        HStack(spacing: 12) {
            ItemThumb(id: suggestion.item.id, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                Text("Value \(suggestion.item.value.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            Spacer(minLength: 8)
            Text(String(format: "%+.1f%%", suggestion.resultPercent))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.text)
        }
        .contentShape(Rectangle())
    }
}
