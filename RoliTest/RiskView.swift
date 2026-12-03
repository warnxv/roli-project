import SwiftUI

@MainActor
final class RiskStore: ObservableObject {
    @Published var items: [PickedItem] = []

    func add(_ item: CatalogItem) { items.append(PickedItem(item: item)) }
    func remove(_ picked: PickedItem) { items.removeAll { $0.id == picked.id } }
    func clear() { items = [] }
}

struct RiskView: View {
    @EnvironmentObject private var risk: RiskStore
    @EnvironmentObject private var catalog: ItemCatalog
    @State private var picking = false
    @State private var history: [RiskAnalyzer.ValueHistoryPoint] = []

    private var items: [CatalogItem] { risk.items.map(\.item) }
    private var warnings: [RiskWarning] { RiskAnalyzer.warnings(for: items, history: history) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            List {
                darkRow {
                    HStack {
                        TotalsLine(label: "Items", items: risk.items)
                        Spacer()
                        Button("+ Add") { picking = true }
                            .buttonStyle(.borderless)
                            .foregroundColor(Theme.text)
                    }
                    .padding(.top, 8)
                }
                if risk.items.isEmpty {
                    darkRow { Text("Add items to check their risk.").font(.footnote).foregroundColor(Theme.muted) }
                }
                ForEach(risk.items) { picked in
                    darkRow { PickedItemRow(picked: picked) { risk.remove(picked) } }
                }
                assessment
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .darkNavigationBar("Risk")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { risk.clear() }.foregroundColor(Theme.text)
            }
        }
        .sheet(isPresented: $picking) {
            ItemPickerSheet(catalog: catalog) { risk.add($0) }
        }
        .onAppear {
            history = SnapshotStore.all().map { .init(date: $0.takenAt, values: $0.values) }
        }
    }

    @ViewBuilder
    private var assessment: some View {
        let warnings = self.warnings
        if let level = RiskAnalyzer.level(items: items, warnings: warnings) {
            darkRow {
                Text(level.rawValue)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(color(for: level))
                    .padding(.vertical, 8)
            }
            if warnings.isEmpty {
                darkRow { Text("No warnings.").font(.subheadline).foregroundColor(Theme.muted) }
            }
            ForEach(warnings) { warning in
                darkRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warning.itemName)
                            .font(.caption)
                            .foregroundColor(Theme.muted)
                        Text(warning.message)
                            .font(.subheadline)
                            .foregroundColor(warning.isSevere ? color(for: .avoid) : Theme.text)
                    }
                }
            }
            darkRow {
                Text("Value drops use your own snapshots, so they only show for items you've owned.")
                    .font(.caption2)
                    .foregroundColor(Theme.muted.opacity(0.7))
            }
        }
    }

    private func color(for level: RiskLevel) -> Color {
        switch level {
        case .safe: return Color(red: 0.45, green: 0.8, blue: 0.5)
        case .caution: return Color(red: 0.95, green: 0.75, blue: 0.35)
        case .avoid: return Color(red: 0.9, green: 0.45, blue: 0.45)
        }
    }
}
