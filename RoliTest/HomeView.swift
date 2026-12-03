import SwiftUI

struct HomeView: View {
    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(version) (build \(build))"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    Text("Roli")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 24)
                        .padding(.top, 24)
                        .padding(.bottom, 16)

                    ForEach(AppSection.allCases) { section in
                        NavigationLink(value: section) {
                            HStack {
                                Text(section.title)
                                    .font(.system(size: 18))
                                    .foregroundColor(Theme.text)
                                Spacer()
                                Text("›")
                                    .foregroundColor(Theme.muted)
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        Theme.divider.frame(height: 1).padding(.leading, 24)
                    }

                    Spacer()

                    Text(buildLabel)
                        .font(.caption2)
                        .foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                }
            }
            .navigationDestination(for: AppSection.self) { section in
                switch section {
                case .inventory: InventoryView()
                case .tradeCalculator: TradeCalculatorView()
                case .risk: RiskView()
                case .marketPulse: MarketPulseView()
                case .tradeAds: TradeAdsView()
                case .whatChanged: WhatChangedView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Theme.text)
    }
}
