import SwiftUI

struct HomeView: View {
    @StateObject private var router = Router()

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (build \(build))"
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("vault")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .padding(.top, 12)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(AppSection.allCases) { section in
                            NavigationLink(value: section) {
                                HomeTile(section: section)
                            }
                            .buttonStyle(TileButtonStyle())
                            .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
                        }
                    }

                    Text(buildLabel)
                        .font(.caption2)
                        .foregroundColor(Theme.faint)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .background(Theme.background.ignoresSafeArea())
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
        }
        .tint(Theme.text)
        .environmentObject(router)
    }
}

private struct HomeTile: View {
    let section: AppSection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: section.symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundColor(Theme.text)
            Text(section.title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.text)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .padding(16)
    }
}

/// Card background that lightens slightly while pressed.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.cardRaised : Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.standard, value: configuration.isPressed)
    }
}
