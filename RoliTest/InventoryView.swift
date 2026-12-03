import SwiftUI

struct InventoryView: View {
    @EnvironmentObject private var store: InventoryStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if let state = store.state {
                InventoryContentView(state: state, errorMessage: store.errorMessage) {
                    await store.refresh(force: true)
                }
            } else if store.isLoading {
                ProgressView().tint(Theme.muted)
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

/// Header, totals and item list for any player's inventory. Used by My Inventory and Search Players.
struct InventoryContentView: View {
    let state: InventoryState
    let errorMessage: String?
    let refresh: () async -> Void

    var body: some View {
        List {
            header
            totals

            if let errorMessage {
                darkRow { Text("Couldn't refresh: \(errorMessage)").font(.footnote).foregroundColor(.red.opacity(0.8)) }
            }

            if state.rows.isEmpty {
                darkRow {
                    Text(state.inventoryHidden
                         ? "Couldn't read this inventory. It may be private (inventory visibility not set to Everyone)."
                         : "No limiteds found. If this player owns limiteds, their inventory may be private.")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                        .padding(.vertical, 12)
                }
            } else {
                ForEach(state.rows) { item in
                    darkRow { ItemRow(item: item) }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await refresh() }
    }

    private var header: some View {
        darkRow {
            HStack(spacing: 14) {
                RemoteImage(url: state.headshotURL)
                    .frame(width: 56, height: 56)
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
            .padding(.vertical, 8)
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
                    TrendArrow(trend: state.totalValueTrend)
                }
                HStack(spacing: 4) {
                    Text("Total RAP \(state.totalRAP.formatted())")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                    TrendArrow(trend: state.totalRAPTrend, size: 10)
                }
                HStack(spacing: 0) {
                    Text("Updated ")
                    Text(state.fetchedAt, style: .relative)
                    Text(" ago")
                }
                .font(.caption2)
                .foregroundColor(Theme.muted.opacity(0.7))
            }
            .padding(.vertical, 8)
        }
    }
}

private struct ItemRow: View {
    let item: InventoryRow

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.thumbnailURL)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))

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
                    Text(item.value.formatted())
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.text)
                }
                Text("RAP \(item.rap.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Small ▲/▼ shown only when the number changed since the last snapshot.
struct TrendArrow: View {
    let trend: Trend
    var size: CGFloat = 11

    var body: some View {
        switch trend {
        case .up:
            Text("▲").font(.system(size: size)).foregroundColor(Color(red: 0.45, green: 0.8, blue: 0.5))
        case .down:
            Text("▼").font(.system(size: size)).foregroundColor(Color(red: 0.9, green: 0.45, blue: 0.45))
        case .none:
            EmptyView()
        }
    }
}

/// AsyncImage with a dark placeholder.
struct RemoteImage: View {
    let url: String?

    var body: some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Color(white: 1, opacity: 0.06)
            }
        }
    }
}
