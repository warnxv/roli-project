import Charts
import SwiftUI

/// Full-screen value chart with Day / Week / Month / All Time ranges.
struct ValueHistoryView: View {
    let name: String
    let points: [ItemHistory.Point]

    @State private var range: ItemHistory.Range = .current
    @State private var selected: ItemHistory.Point?

    private var visible: [ItemHistory.Point] { ItemHistory.window(points, range: range) }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("Range", selection: $range) {
                    ForEach(ItemHistory.Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 10) {
                    readout
                    if visible.count >= 2 {
                        chart.frame(height: 240)
                    } else {
                        note(points.count >= 2
                             ? "No recorded changes in this range."
                             : "Not enough history yet. Values are recorded from your snapshots over time.")
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                .card()

                if !visible.isEmpty { table }
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .darkNavigationBar(name)
        .onChange(of: range) { _ in selected = nil }
    }

    /// Selected point, or the latest one, with the change across the range.
    private var readout: some View {
        let point = selected ?? visible.last
        let first = visible.first
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(point.map { $0.value.formatted() } ?? "–")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text(point.map { $0.date.formatted(date: .abbreviated, time: .shortened) } ?? "")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            Spacer()
            if let first, let last = visible.last, first.value > 0, visible.count >= 2 {
                let pct = Double(last.value - first.value) / Double(first.value) * 100
                HStack(spacing: 4) {
                    TrendArrow(trend: Trend.between(old: first.value, new: last.value))
                    Text(String(format: "%+.1f%%", pct)).font(.subheadline).foregroundColor(Theme.muted)
                }
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(visible) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Theme.text)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.date))
                    .foregroundStyle(Theme.faint)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Date", selected.date), y: .value("Value", selected.value))
                    .foregroundStyle(Theme.text)
                    .symbolSize(80)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Theme.divider)
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Theme.divider)
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { drag in
                                let x = drag.location.x - geo[proxy.plotAreaFrame].origin.x
                                guard let date: Date = proxy.value(atX: x) else { return }
                                selected = visible.min {
                                    abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                }
                            }
                            .onEnded { _ in selected = nil }
                    )
            }
        }
    }

    /// The values in this range as a table, newest first.
    private var table: some View {
        VStack(spacing: 8) {
            ForEach(Array(visible.reversed().prefix(12))) { point in
                HStack {
                    Text(point.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundColor(Theme.muted)
                    Spacer()
                    Text(point.value.formatted()).font(.caption).foregroundColor(Theme.text)
                }
            }
        }
        .card()
    }
}
