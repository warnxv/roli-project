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
        List {
            Section {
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
                    .padding(.vertical, 4)
                }
            }
            content
        }
        .cardList()
        .refreshable {
            Haptics.tap()
            await inventory.refresh(force: true)
        }
        .darkNavigationBar("What Changed")
        .onAppear {
            // Load once per visit: returning from an item page must not reset the comparison.
            guard !loaded else { return }
            baseline = WhatChanged.loadBaseline()
            loaded = true
        }
        .task { await inventory.loadIfStale() }
        .onDisappear(perform: saveBaseline)
    }

    @ViewBuilder
    private var content: some View {
        if let state = inventory.state, let baseline {
            if state.rows.isEmpty {
                Section { darkRow { note("Your inventory came back empty (it may be private), so nothing can be compared.") } }
            } else {
                report(WhatChanged.compare(old: baseline.holdings, new: state.holdings))
            }
        } else if inventory.state == nil {
            if inventory.isLoading {
                Section { PlaceholderRows() }
            } else if let error = inventory.errorMessage {
                Section { darkRow { note(error) } }
            }
        }
    }

    @ViewBuilder
    private func report(_ report: WhatChangedReport) -> some View {
        if report.isEmpty {
            Section {
                darkRow {
                    Text("Nothing changed")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .padding(.vertical, 6)
                }
            }
        }
        if !report.valueChanges.isEmpty {
            Section {
                ForEach(report.valueChanges) { change in
                    darkRow { ItemLink(id: Int64(change.id) ?? 0, name: change.name) { changeLine(change, label: nil) } }
                }
            } header: { sectionTitle("Value") }
        }
        if !report.rapChanges.isEmpty {
            Section {
                ForEach(report.rapChanges) { change in
                    darkRow { ItemLink(id: Int64(change.id) ?? 0, name: change.name) { changeLine(change, label: "RAP ") } }
                }
            } header: { sectionTitle("RAP (moved 10% or more)") }
        }
        if !report.gained.isEmpty {
            Section {
                ForEach(report.gained) { item in
                    darkRow { ItemLink(id: Int64(item.id) ?? 0, name: item.name) { countLine(item, sign: "+") } }
                }
            } header: { sectionTitle("Gained") }
        }
        if !report.lost.isEmpty {
            Section {
                ForEach(report.lost) { item in
                    darkRow { ItemLink(id: Int64(item.id) ?? 0, name: item.name) { countLine(item, sign: "−") } }
                }
            } header: { sectionTitle("Lost") }
        }
    }

    private func changeLine(_ change: WhatChangedReport.ValueChange, label: String?) -> some View {
        HStack(spacing: 12) {
            ItemThumb(id: Int64(change.id) ?? 0, size: 38)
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
        HStack(spacing: 12) {
            ItemThumb(id: Int64(item.id) ?? 0, size: 38)
            Text(item.name)
                .font(.system(size: 15))
                .foregroundColor(Theme.text)
            Spacer()
            Text("\(sign)\(item.copies)")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.muted)
        }
    }

    /// Leaving the tab marks everything as seen. An empty (possibly private) inventory is not saved.
    private func saveBaseline() {
        guard let state = inventory.state, !state.rows.isEmpty else { return }
        WhatChanged.saveBaseline(WhatChangedBaseline(checkedAt: Date(), holdings: state.holdings))
    }
}
