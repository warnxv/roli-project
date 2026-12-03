import SwiftUI

struct InventoryView: View {
    @EnvironmentObject private var store: InventoryStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if let state = store.state {
                InventoryContentView(state: state, errorMessage: store.errorMessage) {
                    Haptics.tap()
                    await store.refresh(force: true)
                }
            } else if store.isLoading {
                List { Section { PlaceholderRows(count: 6) } }.cardList()
            } else {
                VStack(spacing: 12) {
                    Text(store.errorMessage ?? "No data yet.")
                        .foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button("Try again") { Task { await store.refresh(force: true) } }
                        .foregroundColor(Theme.text)
                }
                .padding(24)
            }
        }
        .darkNavigationBar("My Inventory")
        .task { await store.loadIfStale() }
    }
}

/// Header, totals and item list for the inventory.
struct InventoryContentView: View {
    let state: InventoryState
    let errorMessage: String?
    let refresh: () async -> Void

    var body: some View {
        List {
            Section {
                header
                totals
                if let errorMessage {
                    darkRow { note("Couldn't refresh: \(errorMessage)") }
                }
            }

            Section {
                if state.rows.isEmpty {
                    darkRow {
                        note(state.inventoryHidden
                             ? "Couldn't read your inventory. It may be private. Set inventory visibility to Everyone in Roblox privacy settings."
                             : "No limiteds found. If you do own limiteds, your inventory may be private.")
                            .padding(.vertical, 8)
                    }
                } else {
                    ForEach(state.rows) { item in
                        darkRow {
                            ItemLink(id: item.assetId, name: item.name) { ItemRow(item: item) }
                        }
                    }
                }
            } header: {
                sectionTitle("Limiteds")
            }
        }
        .cardList()
        .refreshable { await refresh() }
    }

    private var header: some View {
        darkRow {
            HStack(spacing: 14) {
                RemoteImage(url: state.headshotURL)
                    .frame(width: 56, height: 56)
                    .background(Theme.cardRaised)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.displayName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("@\(state.username)")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                }
                Spacer()
            }
            .padding(.vertical, 6)
        }
    }

    private var totals: some View {
        darkRow {
            VStack(alignment: .leading, spacing: 6) {
                Text("Total Value")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
                HStack(spacing: 6) {
                    Text(state.totalValue.formatted())
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .valueFade(state.totalValue)
                    TrendArrow(trend: state.totalValueTrend)
                        .valueFade(state.totalValueTrend)
                }
                HStack(spacing: 4) {
                    Text("Total RAP \(state.totalRAP.formatted())")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                        .valueFade(state.totalRAP)
                    TrendArrow(trend: state.totalRAPTrend, size: 10)
                        .valueFade(state.totalRAPTrend)
                }
                HStack(spacing: 0) {
                    Text("Updated ")
                    Text(state.fetchedAt, style: .relative)
                    Text(" ago")
                }
                .font(.caption2)
                .foregroundColor(Theme.faint)
            }
            .padding(.vertical, 6)
        }
    }
}

private struct ItemRow: View {
    let item: InventoryRow

    var body: some View {
        HStack(spacing: 12) {
            ItemThumb(id: item.assetId, size: 44, fallbackURL: item.thumbnailURL)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                if item.count > 1 {
                    Text("×\(item.count)")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    TrendArrow(trend: item.valueTrend)
                        .valueFade(item.valueTrend)
                    Text(item.value.formatted())
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.text)
                        .valueFade(item.value)
                }
                Text("RAP \(item.rap.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
                    .valueFade(item.rap)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Small ▲/▼ shown only when the number changed. The only place green and red are used.
struct TrendArrow: View {
    let trend: Trend
    var size: CGFloat = 11

    var body: some View {
        switch trend {
        case .up:
            Text("▲").font(.system(size: size)).foregroundColor(Theme.up)
        case .down:
            Text("▼").font(.system(size: size)).foregroundColor(Theme.down)
        case .none:
            EmptyView()
        }
    }
}
