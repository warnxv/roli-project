import SwiftUI

struct ItemRoute: Hashable {
    let id: Int64
    let name: String
}

/// Owns the navigation path so any screen can open an item page.
@MainActor
final class Router: ObservableObject {
    @Published var path = NavigationPath()

    func open(_ id: Int64, name: String) {
        path.append(ItemRoute(id: id, name: name))
    }
}

/// Makes its label open the item's page. Works inside list rows next to other buttons.
struct ItemLink<Label: View>: View {
    @EnvironmentObject private var router: Router
    let id: Int64
    let name: String
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button {
            router.open(id, name: name)
        } label: {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
