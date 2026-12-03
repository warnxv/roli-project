import SwiftUI

struct HomeView: View {
    @StateObject private var router = Router()
    @EnvironmentObject private var inventory: InventoryStore
    @EnvironmentObject private var catalog: ItemCatalog
    @EnvironmentObject private var trade: TradeStore
    @EnvironmentObject private var risk: RiskStore

    @State private var history: [HomeStats.Point] = []
    @State private var details = HomeDetails()

    private struct HomeGroup: Identifiable {
        let title: String
        let sections: [AppSection]
        var id: String { title }
    }

    private static let groups = [
        HomeGroup(title: "Portfolio", sections: [.inventory, .whatChanged, .adMatches]),
        HomeGroup(title: "Trading", sections: [.tradeCalculator, .tradeFinder, .risk, .tradeAds]),
        HomeGroup(title: "Market", sections: [.marketPulse, .itemSearch]),
    ]

    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (build \(build))"
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("vault")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.muted)
                        .padding(.top, 8)

                    HomeHero(state: inventory.state, history: history)

                    ForEach(Self.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.title)
                                .font(.footnote)
                                .foregroundColor(Theme.muted)
                                .padding(.leading, 4)
                            VStack(spacing: 0) {
                                ForEach(Array(group.sections.enumerated()), id: \.element) { index, section in
                                    if index > 0 {
                                        Rectangle().fill(Theme.divider).frame(height: 1).padding(.leading, 52)
                                    }
                                    NavigationLink(value: section) {
                                        HomeRow(section: section, detail: detail(for: section))
                                    }
                                    .buttonStyle(RowButtonStyle())
                                    .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
                                }
                            }
                            .background(Theme.card)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                            .hairlineBorder()
                        }
                    }

                    Text(buildLabel)
                        .font(.caption2)
                        .foregroundColor(Theme.faint)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .refreshable {
                Haptics.tap()
                await inventory.refresh(force: true)
                refreshDetails()
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppSection.self) { section in
                switch section {
                case .inventory: InventoryView()
                case .tradeCalculator: TradeCalculatorView()
                case .risk: RiskView()
                case .marketPulse: MarketPulseView()
                case .tradeAds: TradeAdsView()
                case .whatChanged: WhatChangedView()
                case .itemSearch: ItemSearchView()
                case .adMatches: AdMatchesView()
                case .tradeFinder: TradeFinderView()
                }
            }
            .navigationDestination(for: ItemRoute.self) { route in
                ItemDetailView(route: route)
            }
            .navigationDestination(for: FinderAdsRoute.self) { route in
                FinderAdsView(route: route)
            }
            .onAppear { refreshDetails() }
            .onChange(of: inventory.state?.fetchedAt) { _ in refreshDetails() }
            .onChange(of: catalog.items.count) { _ in refreshDetails() }
            .onChange(of: router.path.count) { count in if count == 0 { refreshDetails() } }
        }
        .tint(Theme.accent)
        .environmentObject(router)
    }

    private func detail(for section: AppSection) -> HomeDetail {
        switch section {
        case .tradeCalculator: return pair(trade.give.count, trade.get.count)
        case .risk: return pair(risk.give.count, risk.get.count)
        case .tradeFinder: return HomeDetail(text: "Build a fair trade")
        default: return details.bySection[section] ?? HomeDetail(text: "")
        }
    }

    private func pair(_ give: Int, _ get: Int) -> HomeDetail {
        give + get == 0 ? HomeDetail(text: "Empty") : HomeDetail(text: "\(give) for \(get)")
    }

    /// Reads only what's already on disk or in memory; never fetches.
    private func refreshDetails() {
        history = SnapshotStore.all().map { HomeStats.Point(date: $0.takenAt, value: $0.totalValue) }
        var d = HomeDetails()

        if let state = inventory.state {
            let copies = state.rows.reduce(0) { $0 + $1.count }
            d.bySection[.inventory] = HomeDetail(text: "\(copies) item\(copies == 1 ? "" : "s")")

            if let baseline = WhatChanged.loadBaseline() {
                let delta = HomeStats.total(state.holdings) - HomeStats.total(baseline.holdings)
                let ago = ShortFormat.agoPhrase(baseline.checkedAt)
                d.bySection[.whatChanged] = delta == 0
                    ? HomeDetail(text: "No change · \(ago)")
                    : HomeDetail(text: "value", arrow: delta > 0 ? .up : .down, suffix: ago)
            } else {
                d.bySection[.whatChanged] = HomeDetail(text: "Not checked yet")
            }

            let owned = Set(state.rows.map(\.assetId))
            let values = catalog.byId.mapValues(\.value)
            let matches = AdMatch.find(in: RolimonsMarket.cachedAds(for: Array(owned)), owned: owned, values: values)
            let seen = AdMatchSeen.load()
            let fresh = matches.filter { !seen.contains($0.id) }.count
            d.bySection[.adMatches] = fresh > 0
                ? HomeDetail(text: "\(fresh) new", highlight: true)
                : HomeDetail(text: matches.isEmpty ? "No ads yet" : "\(matches.count) ads")
        } else {
            d.bySection[.inventory] = HomeDetail(text: "Not loaded")
        }

        if let ads = Disk.load(RolimonsMarket.Cached<TradeAd>.self, from: "rolimons_ads.json") {
            d.bySection[.tradeAds] = HomeDetail(text: "\(ads.entries.count) · \(ShortFormat.agoPhrase(ads.fetchedAt))")
        } else {
            d.bySection[.tradeAds] = HomeDetail(text: "Recent ads")
        }

        let snaps = MarketSnapshots.all()
        if snaps.count >= 2 {
            let moves = MarketSnapshots.biggestMoves(from: snaps[snaps.count - 2], to: snaps[snaps.count - 1], limit: 999).count
            d.bySection[.marketPulse] = HomeDetail(text: "\(moves) value change\(moves == 1 ? "" : "s")")
        } else {
            d.bySection[.marketPulse] = HomeDetail(text: "Watching")
        }

        d.bySection[.itemSearch] = HomeDetail(text: catalog.items.isEmpty ? "All limiteds" : "\(catalog.items.count.formatted()) limiteds")
        details = d
    }
}

struct HomeDetail: Equatable {
    var text: String
    var arrow: Trend = .none
    var suffix: String? = nil
    var highlight = false
}

struct HomeDetails {
    var bySection: [AppSection: HomeDetail] = [:]
}

/// Total value, change since yesterday, 7-day sparkline, RAP.
private struct HomeHero: View {
    let state: InventoryState?
    let history: [HomeStats.Point]

    var body: some View {
        let total = state?.totalValue ?? 0
        let change = state.flatMap { HomeStats.change(history: history, current: $0.totalValue) }
        let series = HomeStats.series(history: history, current: state?.totalValue)

        VStack(alignment: .leading, spacing: 10) {
            Text("Total value")
                .font(.subheadline)
                .foregroundColor(Theme.muted)

            ZStack(alignment: .leading) {
                // The only glow in the app.
                Ellipse()
                    .fill(Theme.accent.opacity(0.22))
                    .frame(width: 230, height: 64)
                    .blur(radius: 38)
                    .offset(x: -10)
                if state != nil {
                    CountingNumber(value: Double(total))
                        .font(.system(size: 46, weight: .bold).monospacedDigit())
                        .foregroundColor(Theme.text)
                        .animation(.easeOut(duration: 0.7), value: total)
                } else {
                    Text("–")
                        .font(.system(size: 46, weight: .bold))
                        .foregroundColor(Theme.faint)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            if let change {
                HStack(spacing: 6) {
                    if change.delta != 0 {
                        TrendArrow(trend: change.delta > 0 ? .up : .down, size: 10)
                    }
                    Text(changeText(change.delta, total: total))
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(Theme.text)
                    Text(sinceText(change.since))
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                }
            } else {
                Text(state == nil ? "Loading your inventory" : "Change shows after your next refresh")
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
            }

            Sparkline(values: series, color: Theme.accent, lineWidth: 1.75)
                .frame(height: 46)
                .padding(.vertical, 6)

            if let state {
                Text("RAP \(state.totalRAP.formatted())")
                    .font(.footnote.monospacedDigit())
                    .foregroundColor(Theme.muted)
            }
        }
    }

    private func changeText(_ delta: Int, total: Int) -> String {
        let base = total - delta
        let pct = base > 0 ? Double(delta) / Double(base) * 100 : 0
        return (delta > 0 ? "+" : "") + delta.formatted() + String(format: " (%+.1f%%)", pct)
    }

    private func sinceText(_ date: Date) -> String {
        let age = Date().timeIntervalSince(date)
        return (20.0...30.0).contains(age / 3600) ? "since yesterday" : "since \(ShortFormat.agoPhrase(date))"
    }
}

private struct HomeRow: View {
    let section: AppSection
    let detail: HomeDetail

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: section.symbol)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(Theme.accent)
                .frame(width: 22)
            Text(section.title)
                .font(.system(size: 16))
                .foregroundColor(Theme.text)
            Spacer(minLength: 8)
            detailView
                .font(.subheadline.monospacedDigit())
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.faint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var detailView: some View {
        if detail.highlight {
            Text(detail.text)
                .font(.caption.weight(.semibold))
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.accent.opacity(0.14))
                .clipShape(Capsule())
        } else {
            HStack(spacing: 4) {
                Text(detail.text).foregroundColor(Theme.muted)
                if detail.arrow != .none { TrendArrow(trend: detail.arrow, size: 9) }
                if let suffix = detail.suffix { Text(suffix).foregroundColor(Theme.muted) }
            }
        }
    }
}

/// Row highlight while pressed; no bounce.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.cardRaised : Color.clear)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
