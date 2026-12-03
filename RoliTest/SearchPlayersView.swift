import SwiftUI

@MainActor
final class PlayerSearchStore: ObservableObject {
    @Published private(set) var state: InventoryState?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var notFound: String?

    private var currentUsername: String?
    /// Recent results keyed by lowercased username, reused for `Config.cacheMaxAge`.
    private var cache: [String: InventoryState] = [:]

    func search(_ rawUsername: String, force: Bool = false) async {
        let username = rawUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty, !isLoading else { return }
        let key = username.lowercased()
        currentUsername = username
        notFound = nil

        if !force, let cached = cache[key], Date().timeIntervalSince(cached.fetchedAt) < Config.cacheMaxAge {
            state = cached
            errorMessage = nil
            return
        }

        isLoading = true
        defer { isLoading = false }
        do {
            guard let userId = try await RobloxAPI.userId(forUsername: username) else {
                state = nil
                errorMessage = nil
                notFound = username
                return
            }
            let result = try await InventoryService.load(
                userId: userId,
                rolimonsMaxAge: force ? Config.rolimonsMinRefetchInterval : Config.cacheMaxAge,
                trackSnapshots: false
            )
            cache[key] = result
            state = result
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh() async {
        guard let currentUsername else { return }
        await search(currentUsername, force: true)
    }
}

struct SearchPlayersView: View {
    @EnvironmentObject private var store: PlayerSearchStore
    @State private var query = ""

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    TextField("", text: $query, prompt: Text("Roblox username").foregroundColor(Theme.muted))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit(runSearch)
                        .foregroundColor(Theme.text)
                        .padding(10)
                        .background(Color(white: 1, opacity: 0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button("Search", action: runSearch)
                        .foregroundColor(Theme.text)
                        .disabled(store.isLoading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                results
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .darkNavigationBar("Search Players")
    }

    @ViewBuilder
    private var results: some View {
        if store.isLoading && store.state == nil {
            ProgressView().tint(Theme.muted)
        } else if let name = store.notFound {
            message("No player named \"\(name)\".")
        } else if let state = store.state {
            InventoryContentView(state: state, errorMessage: store.errorMessage) {
                await store.refresh()
            }
            .overlay(alignment: .top) {
                if store.isLoading { ProgressView().tint(Theme.muted).padding(.top, 8) }
            }
        } else if let error = store.errorMessage {
            message(error)
        } else {
            message("Search for a player by username.")
        }
    }

    private func message(_ text: String) -> some View {
        VStack {
            Text(text)
                .font(.subheadline)
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(24)
            Spacer()
        }
    }

    private func runSearch() {
        let username = query
        Task { await store.search(username) }
    }
}
