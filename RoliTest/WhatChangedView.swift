import SwiftUI

extension InventoryState {
    var holdings: [String: Holding] {
        Dictionary(uniqueKeysWithValues: rows.map {
            (String($0.assetId), Holding(name: $0.name, count: $0.count, value: $0.value, rap: $0.rap))
        })
    }
}

struct WhatChangedView: View {
    @EnvironmentObject private var inventory: InventoryStore
    /// The state saved when I last left this tab; changes are shown relative to it.
    @State private var baseline: WhatChangedBaseline?
    @State private var loaded = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            List { content }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .refreshable { await inventory.refresh(force: true) }
        }
        .darkNavigationBar("What Changed")
        .onAppear {
            baseline = WhatChanged.loadBaseline()
            loaded = true
        }
        .task { await inventory.loadIfStale() }
        .onDisappear(perform: saveBaseline)
    }

    @ViewBuilder
    private var content: some View {
        darkRow {
            VStack(alignment: .leading, spacing: 2) {
                if let baseline {
                    HStack(spacing: 0) {
                        Text("Last checked ")
                        Text(baseline.checkedAt, style: .relative)
                        Text(" ago")
                    }
                    .font(.subheadline)
                    .foregroundColor(Theme.text)
                    Text(baseline.checkedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                } else if loaded {
                    Text("First check. Changes will show from your next visit.")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                }
            }
            .padding(.vertical, 6)
        }

        if let state = inventory.state, let baseline {
            if state.rows.isEmpty {
                darkRow { note("Your inventory came back empty (it may be private), so nothing can be compared.") }
            } else {
                report(WhatChanged.compare(old: baseline.holdings, new: state.holdings))
            }
        } else if inventory.state == nil {
            if inventory.isLoading {
                darkRow { ProgressView().tint(Theme.muted) }
            } else if let error = inventory.errorMessage {
                darkRow { note(error) }
            }
        }
    }

    @ViewBuilder
    private func report(_ report: WhatChangedReport) -> some View {
        if report.isEmpty {
            darkRow {
                Text("Nothing changed")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .padding(.vertical, 8)
            }
        }
        if !report.valueChanges.isEmpty {
            heading("Value")
            ForEach(report.valueChanges) { change in
                darkRow { changeLine(change, label: nil) }
            }
        }
        if !report.rapChanges.isEmpty {
            heading("RAP (moved 10% or more)")
            ForEach(report.rapChanges) { change in
                darkRow { changeLine(change, label: "RAP ") }
            }
        }
        if !report.gained.isEmpty {
            heading("Gained")
            ForEach(report.gained) { item in
                darkRow { countLine(item, sign: "+") }
            }
        }
        if !report.lost.isEmpty {
            heading("Lost")
            ForEach(report.lost) { item in
                darkRow { countLine(item, sign: "−") }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        darkRow {
            Text(title)
                .font(.caption)
                .foregroundColor(Theme.muted)
                .padding(.top, 10)
        }
    }

    private func changeLine(_ change: WhatChangedReport.ValueChange, label: String?) -> some View {
        HStack {
            Text(change.name)
                .font(.system(size: 15))
                .foregroundColor(Theme.text)
                .lineLimit(2)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    TrendArrow(trend: Trend.between(old: change.old, new: change.new))
                    Text((label ?? "") + change.new.formatted())
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Theme.text)
                }
                Text("was \(change.old.formatted())")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
    }

    private func countLine(_ item: WhatChangedReport.CountChange, sign: String) -> some View {
        HStack {
            Text(item.name)
                .font(.system(size: 15))
                .foregroundColor(Theme.text)
            Spacer()
            Text("\(sign)\(item.copies)")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.muted)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(Theme.muted)
    }

    /// Leaving the tab marks everything as seen. An empty (possibly private) inventory is not saved.
    private func saveBaseline() {
        guard let state = inventory.state, !state.rows.isEmpty else { return }
        WhatChanged.saveBaseline(WhatChangedBaseline(checkedAt: Date(), holdings: state.holdings))
    }
}
