import SwiftUI

extension View {
    /// List row drawn on a card.
    func darkRowStyle() -> some View {
        listRowBackground(Theme.card)
            .listRowSeparatorTint(Theme.divider)
    }

    /// Inset-grouped list of rounded cards on the near-black background.
    func cardList() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .fadeInOnAppear()
    }

    /// Standalone rounded card (outside lists).
    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }

    /// Inline dark navigation bar used by every page.
    func darkNavigationBar(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

/// Wraps content as a card row.
func darkRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    content().darkRowStyle()
}

/// Section header in the secondary gray.
func sectionTitle(_ title: String) -> some View {
    Text(title)
        .font(.caption)
        .foregroundColor(Theme.muted)
        .textCase(nil)
}

/// Small secondary note text.
func note(_ text: String) -> some View {
    Text(text).font(.footnote).foregroundColor(Theme.muted)
}
