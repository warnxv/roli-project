import SwiftUI

struct PlaceholderView: View {
    let section: AppSection

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 8) {
                Text(section.title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("Coming soon")
                    .font(.system(size: 15))
                    .foregroundColor(Theme.muted)
            }
        }
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
