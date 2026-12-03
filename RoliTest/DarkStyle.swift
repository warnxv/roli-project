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
            .background(Theme.backgroundGradient.ignoresSafeArea())
    }

    /// Standalone rounded card (outside lists).
    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .hairlineBorder()
    }

    /// 1 px border used on cards instead of shadows.
    func hairlineBorder(radius: CGFloat = Theme.cornerRadius) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
    }

    /// Inline dark navigation bar used by every page.
    func darkNavigationBar(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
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

/// Small icon plus one short line, for empty lists.
struct EmptyState: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .regular))
                .foregroundColor(Theme.faint)
            Text(text)
                .font(.subheadline)
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }
}

/// Empty state as a list row.
func emptyRow(_ icon: String, _ text: String) -> some View {
    darkRow { EmptyState(icon: icon, text: text) }
}
