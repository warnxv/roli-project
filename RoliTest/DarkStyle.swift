import SwiftUI

extension View {
    /// List row on the plain near-black background.
    func darkRowStyle() -> some View {
        listRowBackground(Theme.background)
            .listRowSeparatorTint(Theme.divider)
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

/// Wraps content as a dark list row.
func darkRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    content().darkRowStyle()
}
