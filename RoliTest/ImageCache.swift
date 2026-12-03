import CryptoKit
import SwiftUI
import UIKit

/// Downloaded images kept in memory and on disk, so each thumbnail downloads once.
@MainActor
final class ImageCache {
    static let shared = ImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]
    private let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func cached(_ url: String) -> UIImage? { memory.object(forKey: url as NSString) }

    func image(for url: String) async -> UIImage? {
        if let hit = memory.object(forKey: url as NSString) { return hit }
        if let running = inFlight[url] { return await running.value }

        let file = directory.appendingPathComponent(Self.fileName(for: url))
        let task = Task<UIImage?, Never> {
            if let data = try? Data(contentsOf: file), let image = UIImage(data: data) { return image }
            guard let remote = URL(string: url),
                  let (data, _) = try? await URLSession.shared.data(from: remote),
                  let image = UIImage(data: data) else { return nil }
            try? data.write(to: file, options: .atomic)
            return image
        }
        inFlight[url] = task
        let image = await task.value
        inFlight[url] = nil
        if let image { memory.setObject(image, forKey: url as NSString) }
        return image
    }

    private static func fileName(for url: String) -> String {
        SHA256.hash(data: Data(url.utf8)).map { String(format: "%02x", $0) }.joined() + ".png"
    }
}

/// Thumbnail URLs per asset, loaded from disk and fetched from Roblox in batches when missing.
@MainActor
final class ThumbnailStore: ObservableObject {
    @Published private(set) var urls: [Int64: String] = [:]
    private var requested = Set<Int64>()
    private var pending = Set<Int64>()
    private var flushTask: Task<Void, Never>?

    init() {
        urls = ThumbnailCache.all()
    }

    /// Ask for an item's thumbnail; requests made close together are fetched in one call.
    func want(_ id: Int64) {
        guard urls[id] == nil, !requested.contains(id) else { return }
        requested.insert(id)
        pending.insert(id)
        guard flushTask == nil else { return }
        flushTask = Task {
            try? await Task.sleep(nanoseconds: 80_000_000)
            await flush()
        }
    }

    private func flush() async {
        let ids = Array(pending)
        pending.removeAll()
        flushTask = nil
        guard !ids.isEmpty else { return }
        let fetched = await RobloxAPI.assetThumbnails(ids)
        ThumbnailCache.remember(fetched)
        urls.merge(fetched) { _, new in new }
    }
}

/// An image from a URL, through the shared image cache.
struct RemoteImage: View {
    let url: String?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            image = ImageCache.shared.cached(url)
            if image == nil { image = await ImageCache.shared.image(for: url) }
        }
    }
}

/// An item's thumbnail on a rounded tile. Fetches the URL if it isn't known yet.
struct ItemThumb: View {
    @EnvironmentObject private var thumbnails: ThumbnailStore
    let id: Int64
    var size: CGFloat = 40
    var outlined = false
    /// A URL already known from elsewhere (e.g. the inventory response).
    var fallbackURL: String? = nil

    var body: some View {
        RemoteImage(url: thumbnails.urls[id] ?? fallbackURL)
            .padding(size * 0.06)
            .frame(width: size, height: size)
            .background(Theme.cardRaised)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .stroke(outlined ? Theme.muted : Color.clear, lineWidth: 1.2)
            )
            .onAppear { if fallbackURL == nil { thumbnails.want(id) } }
    }
}
