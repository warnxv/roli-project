import SwiftUI

/// The Rolimons item list, read from the on-disk cache (fetched once only if no cache exists yet).
@MainActor
final class ItemCatalog: ObservableObject {
    @Published private(set) var items: [CatalogItem] = []
    @Published private(set) var byId: [Int64: CatalogItem] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    /// Re-reads the cached list, fetching from Rolimons only if it's older than `maxAge`.
    func reload(maxAge: TimeInterval = .greatestFiniteMagnitude) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            items = CatalogItem.all(from: try await RolimonsAPI.items(maxAge: maxAge))
            byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func search(_ query: String) -> [CatalogItem] {
        CatalogItem.search(items, query: query)
    }
}

/// Searchable sheet listing Rolimons items. Calls `onPick` and closes when an item is tapped.
struct ItemPickerSheet: View {
    @ObservedObject var catalog: ItemCatalog
    let onPick: (CatalogItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                List {
                    if catalog.items.isEmpty && catalog.isLoading {
                        darkRow { ProgressView().tint(Theme.muted) }
                    }
                    if let error = catalog.errorMessage, catalog.items.isEmpty {
                        darkRow { Text(error).font(.footnote).foregroundColor(Theme.muted) }
                    }
                    ForEach(catalog.search(query)) { item in
                        darkRow {
                            Button {
                                onPick(item)
                                dismiss()
                            } label: {
                                CatalogItemLine(item: item)
                            }
                        }
                    }
                }
                .cardList()
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Item name or acronym")
            .darkNavigationBar("Add Item")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundColor(Theme.text)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await catalog.reload() }
    }
}

/// Name on the left, value (main) and RAP (secondary) on the right.
struct CatalogItemLine: View {
    let item: CatalogItem

    var body: some View {
        HStack(spacing: 12) {
            ItemThumb(id: item.id, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                if !item.acronym.isEmpty {
                    Text(item.acronym)
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(item.value.formatted())
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.text)
                Text("RAP \(item.rap.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
        .contentShape(Rectangle())
    }
}

/// A picked item with a remove button.
struct PickedItemRow: View {
    let picked: PickedItem
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ItemLink(id: picked.item.id, name: picked.item.name) {
                CatalogItemLine(item: picked.item)
            }
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// "Value X · RAP Y" summary line.
struct TotalsLine: View {
    let label: String
    let items: [PickedItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(items.totalValue.formatted())
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("RAP \(items.totalRAP.formatted())")
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
            }
        }
    }
}
