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
    @State private var pickingSide: TradeSide?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            List {
                side(.give, items: trade.give)
                side(.get, items: trade.get)
                summary
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .darkNavigationBar("Trade Calculator")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { trade.clear() }.foregroundColor(Theme.text)
            }
        }
        .sheet(item: $pickingSide) { side in
            ItemPickerSheet(catalog: catalog) { trade.add($0, to: side) }
        }
    }

    @ViewBuilder
    private func side(_ side: TradeSide, items: [PickedItem]) -> some View {
        darkRow {
            HStack {
                TotalsLine(label: side.rawValue, items: items)
                Spacer()
                Button("+ Add") { pickingSide = side }
                    .buttonStyle(.borderless)
                    .foregroundColor(Theme.text)
            }
            .padding(.top, 8)
        }
        if items.isEmpty {
            darkRow { Text("No items").font(.footnote).foregroundColor(Theme.muted) }
        }
        ForEach(items) { picked in
            darkRow { PickedItemRow(picked: picked) { trade.remove(picked) } }
        }
    }

    private var summary: some View {
        let give = trade.give.totalValue
        let get = trade.get.totalValue
        let diff = get - give
        let verdict = TradeVerdict.evaluate(give: give, get: get)

        return darkRow {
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
                        .foregroundColor(color(for: verdict))
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 10)
        }
    }

    private func color(for verdict: TradeVerdict) -> Color {
        switch verdict {
        case .win: return Color(red: 0.45, green: 0.8, blue: 0.5)
        case .fair: return Theme.text
        case .lose: return Color(red: 0.9, green: 0.45, blue: 0.45)
        }
    }
}
