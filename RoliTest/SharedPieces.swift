import SwiftUI

/// My owned items as catalog items, one entry per copy.
func ownedCatalogItems(_ rows: [InventoryRow], lookup: [Int64: CatalogItem]) -> [CatalogItem] {
    rows.flatMap { row in
        Array(repeating: CatalogItem.owned(assetId: row.assetId, name: row.name, value: row.value,
                                           rap: row.rap, lookup: lookup),
              count: max(row.count, 1))
    }
}

/// Another player's items (only ones Rolimons lists), one entry per copy.
func catalogItems(of player: PlayerInventory, lookup: [Int64: CatalogItem]) -> [CatalogItem] {
    player.counts.flatMap { entry -> [CatalogItem] in
        guard let known = lookup[entry.key] else { return [] }
        return Array(repeating: known, count: max(entry.value, 1))
    }
}

/// Loads another player's inventory for the optional "Their username" field.
@MainActor
final class TheirInventoryModel: ObservableObject {
    @Published var username = ""
    @Published private(set) var result: PlayerInventoryResult?
    @Published private(set) var loading = false

    var inventory: PlayerInventory? {
        if case let .some(.loaded(inv)) = result { return inv }
        return nil
    }

    func load() async {
        let name = username.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !loading else { return }
        loading = true
        defer { loading = false }
        result = await PlayerInventoryLoader.load(username: name)
    }

    func clear() {
        username = ""
        result = nil
    }
}

/// "Their username" text field with a Load button and a one-line status.
struct TheirUsernameRow: View {
    @ObservedObject var model: TheirInventoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("", text: $model.username,
                          prompt: Text("Their username (optional)").foregroundColor(Theme.faint))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundColor(Theme.text)
                    .submitLabel(.search)
                    .onSubmit { Task { await model.load() } }
                if model.loading {
                    ProgressView().tint(Theme.muted)
                } else if model.result != nil {
                    Button { model.clear() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.faint)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button("Load") { Task { await model.load() } }
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(Theme.text)
                        .buttonStyle(.plain)
                        .disabled(model.username.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if let inv = model.inventory {
                Text("\(inv.username) · \(inv.counts.values.reduce(0, +)) limiteds")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            } else if let message = model.result?.message {
                Text(message).font(.caption).foregroundColor(Theme.muted)
            }
        }
    }
}

/// Small gray pill, e.g. a recommendation reason.
struct TagPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundColor(Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.cardRaised)
            .clipShape(Capsule())
    }
}
