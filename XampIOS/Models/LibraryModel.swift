import Foundation
import Observation

enum MusicTab: Hashable, Sendable {
    case library, playlists, search
}

enum ArtworkStyle: Int, Codable, CaseIterable, Sendable {
    case forest, dusk, ocean, lilac, ember, sand
}

struct Track: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double?
    var format: String
    var artwork: ArtworkStyle
    var isDemo: Bool = true

    var timeLabel: String {
        guard let duration else { return "—" }
        return Self.timeString(duration)
    }

    static func timeString(_ value: Double) -> String {
        let seconds = max(0, Int(value))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct Album: Identifiable, Sendable {
    var id: String { title + artist }
    let title: String
    let artist: String
    let artwork: ArtworkStyle
    let tracks: [Track]
}

struct MusicPlaylist: Identifiable, Sendable {
    let id: UUID
    var title: String
    var subtitle: String
    var trackIDs: [String]
}

@MainActor @Observable
final class LibraryModel {
    var selectedTab: MusicTab = .library
    var tracks: [Track] = DemoLibrary.tracks
    var playlists: [MusicPlaylist] = DemoLibrary.playlists
    var queue: [String] = DemoLibrary.tracks.map(\.id)
    var currentID: String? = DemoLibrary.tracks.first?.id
    var isPlaying = false
    var progress: Double = 42
    var shuffle = false
    var repeatEnabled = false
    var favorites: Set<String> = []
    var showPlayer = false
    var showSettings = false
    var showFilePicker = false
    var importNotice: String?

    var currentTrack: Track? { tracks.first { $0.id == currentID } }
    var queuedTracks: [Track] { queue.compactMap(track) }
    var albums: [Album] {
        var seen = Set<String>()
        return tracks.compactMap { item in
            let key = item.album + item.artist
            guard seen.insert(key).inserted else { return nil }
            return Album(title: item.album, artist: item.artist, artwork: item.artwork,
                         tracks: tracks.filter { $0.album == item.album && $0.artist == item.artist })
        }
    }

    func track(_ id: String) -> Track? { tracks.first { $0.id == id } }

    func results(for query: String) -> [Track] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return tracks.filter {
            "\($0.title) \($0.artist) \($0.album)".localizedStandardContains(term)
        }
    }

    func select(_ item: Track, from collection: [Track]? = nil) {
        currentID = item.id
        queue = (collection ?? tracks).map(\.id)
        progress = 0
        isPlaying = true
    }

    func skip(_ offset: Int) {
        guard !queue.isEmpty else { return }
        let index = currentID.flatMap { queue.firstIndex(of: $0) } ?? 0
        currentID = queue[(index + offset + queue.count) % queue.count]
        progress = 0
    }

    func toggleFavorite(_ item: Track) {
        if favorites.contains(item.id) { favorites.remove(item.id) }
        else { favorites.insert(item.id) }
    }

    func addPlaylist(_ title: String) {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        playlists.append(MusicPlaylist(id: UUID(), title: value, subtitle: "你的播放清單", trackIDs: []))
    }

    func add(_ item: Track, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }),
              !playlists[index].trackIDs.contains(item.id) else { return }
        playlists[index].trackIDs.append(item.id)
    }

    func playNext(_ item: Track) {
        guard let currentID, let position = queue.firstIndex(of: currentID) else {
            select(item)
            return
        }
        queue.insert(item.id, at: position + 1)
    }

    /// UI prototype: inspect only the user-selected filenames; no audio files are copied or played.
    func previewFiles(_ urls: [URL]) {
        let items = urls.map { url in
            Track(id: UUID().uuidString, title: url.deletingPathExtension().lastPathComponent,
                  artist: "本次選取", album: "選取的音樂", duration: nil,
                  format: url.pathExtension.uppercased(), artwork: .sand, isDemo: false)
        }
        tracks.append(contentsOf: items)
        queue.append(contentsOf: items.map(\.id))
        importNotice = "已選取 \(items.count) 個檔案。本版僅展示檔名與操作介面，不會複製檔案或播放聲音。"
    }

    func resetDemo() {
        tracks = DemoLibrary.tracks
        playlists = DemoLibrary.playlists
        queue = tracks.map(\.id)
        currentID = tracks.first?.id
        progress = 42
        isPlaying = false
        favorites.removeAll()
    }
}

enum DemoLibrary {
    static let tracks: [Track] = [
        Track(id: "morning-1", title: "光落下的地方", artist: "XAMP Sessions", album: "晨光之間", duration: 248, format: "FLAC · 24-bit / 96 kHz", artwork: .forest),
        Track(id: "morning-2", title: "沿著風走", artist: "XAMP Sessions", album: "晨光之間", duration: 213, format: "FLAC · 24-bit / 96 kHz", artwork: .forest),
        Track(id: "dusk-1", title: "After the Rain", artist: "Studio North", album: "Daylight, Slowly", duration: 286, format: "ALAC · 24-bit / 48 kHz", artwork: .dusk),
        Track(id: "ocean-1", title: "潮汐", artist: "Blue Hour", album: "水的形狀", duration: 195, format: "WAV · 16-bit / 44.1 kHz", artwork: .ocean),
        Track(id: "lilac-1", title: "Nocturne 04", artist: "Quiet Atlas", album: "Midnight Notes", duration: 307, format: "FLAC · 24-bit / 96 kHz", artwork: .lilac),
        Track(id: "ember-1", title: "Slow Motion", artist: "Sunday Club", album: "Everything in Time", duration: 234, format: "AAC · 256 kbps", artwork: .ember),
        Track(id: "sand-1", title: "留白", artist: "XAMP Sessions", album: "Between the Lines", duration: 261, format: "FLAC · 24-bit / 48 kHz", artwork: .sand)
    ]

    static let playlists = [
        MusicPlaylist(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                      title: "晚間慢聽", subtitle: "給一天留一點空白", trackIDs: ["lilac-1", "morning-1", "sand-1"]),
        MusicPlaylist(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                      title: "路上的歌", subtitle: "戴上耳機，出發", trackIDs: ["dusk-1", "ocean-1", "ember-1"])
    ]
}
