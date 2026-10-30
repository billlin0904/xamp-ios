import AVFoundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AlbumArtworkCache {
    static let shared = AlbumArtworkCache()
    private let cache = NSCache<NSURL, UIImage>()
    private var missing = Set<URL>()
    private var pending: [URL: Task<UIImage?, Never>] = [:]
    private init() { cache.totalCostLimit = 32 * 1024 * 1024 }

    func cachedImage(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    func image(for url: URL) async -> UIImage? {
        if let image = cachedImage(for: url) { return image }
        if missing.contains(url) { return nil }
        if let task = pending[url] { return await task.value }
        let task = Task {
            let data = await Task.detached(priority: .utility) { await Self.read(url) }.value
            return data.flatMap { UIImage(data: $0) }
        }
        pending[url] = task
        let image = await task.value
        pending[url] = nil
        if let image {
            cache.setObject(image, forKey: url as NSURL, cost: Int(image.size.width * image.size.height * 4))
        } else { missing.insert(url) }
        return image
    }

    nonisolated private static func read(_ url: URL) async -> Data? {
        guard let data = CoreAudioMetadata.artwork(url), data.count <= 16 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 900,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, thumbnail, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

struct TrackArtwork: View {
    @Environment(LibraryModel.self) private var model
    var track: Track
    var cornerRadius: CGFloat = 24
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { ArtworkView(style: track.artwork, cornerRadius: cornerRadius) }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
        .task(id: track.id) {
            image = nil
            guard let url = model.audioURL(for: track) else { return }
            let loaded = await AlbumArtworkCache.shared.image(for: url)
            guard !Task.isCancelled else { return }
            image = loaded
            if model.currentID == track.id { model.syncNowPlaying() }
        }
    }
}
