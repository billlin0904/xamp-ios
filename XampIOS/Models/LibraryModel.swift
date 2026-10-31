import Foundation
import Observation

enum MusicTab: Hashable, Sendable {
    case home, library, hotlist, search, settings
}

enum ArtworkStyle: Int, Codable, CaseIterable, Sendable {
    case forest, dusk, ocean, lilac, ember, sand
}

struct Track: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double?
    var format: String
    var artwork: ArtworkStyle
    var isDemo: Bool = true
    var localFilename: String? = nil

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
    var id: String { title + "\u{0}" + artist }
    let title: String
    let artist: String
    let artwork: ArtworkStyle
    let tracks: [Track]
}

struct MusicPlaylist: Identifiable, Codable, Sendable {
    let id: UUID
    var title: String
    var subtitle: String
    var trackIDs: [String]
}

@MainActor @Observable
final class LibraryModel {
    var selectedTab: MusicTab = .home
    var searchQuery = ""
    private(set) var tracks: [Track] = []
    var playlists: [MusicPlaylist] = []
    var queue: [String] = []
    var currentID: String?
    var shuffle = false
    var repeatEnabled = false
    var favorites: Set<String> = []
    var showPlayer = false
    var showFilePicker = false
    var importNotice: String?
    private(set) var isImporting = false
    let intro: FirstLaunchIntroPlayer
    let audio: LocalAudioPlayer
    let nowPlaying: NowPlayingController
    @ObservationIgnored private let store: MusicLibraryStore
    @ObservationIgnored private let useDemo: Bool
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private var loadedID: String?

    init(outputMode: AudioOutputMode? = nil, useDemo: Bool = false, storageRoot: URL? = nil, enableSystemControls: Bool = false, intro: FirstLaunchIntroPlayer = FirstLaunchIntroPlayer()) {
        self.intro = intro
        self.audio = LocalAudioPlayer(outputMode: outputMode)
        self.useDemo = useDemo
        nowPlaying = NowPlayingController(isEnabled: enableSystemControls)
        store = MusicLibraryStore(root: storageRoot)
        if useDemo {
            tracks = DemoLibrary.tracks
            playlists = DemoLibrary.playlists
        } else {
            do {
                if let saved = try store.load() {
                    tracks = saved.tracks.filter { !$0.isDemo }
                    playlists = saved.playlists
                    favorites = saved.favorites
                }
            } catch {
                canSave = false
                importNotice = "無法讀取已儲存的音樂庫。原始資料已保留，請勿移除 App；請先檢查可用儲存空間。"
            }
        }
        queue = tracks.map(\.id)
        currentID = tracks.first?.id
        nowPlaying.onCommand = { [weak self] command in self?.handleRemoteCommand(command) ?? false }
        audio.onStateChange = { [weak self] in self?.syncNowPlaying() }
        audio.onFinish = { [weak self] in self?.finishedPlaying() }
        audio.onError = { [weak self] message in
            self?.loadedID = nil
            self?.audio.stop()
            self?.importNotice = message
        }
    }

    var currentTrack: Track? { tracks.first { $0.id == currentID } }
    var currentAudioURL: URL? { currentTrack.flatMap { store.mediaURL(for: $0) } }
    func audioURL(for track: Track) -> URL? { store.mediaURL(for: track) }
    var queuedTracks: [Track] { queue.compactMap(track) }
    var isPlaying: Bool { audio.isPlaying }
    var progress: Double { audio.position }
    var playbackDuration: Double { audio.duration > 0 ? audio.duration : (currentTrack?.duration ?? 0) }
    var albums: [Album] {
        var seen = Set<String>()
        return tracks.compactMap { item in
            let key = item.album + "\u{0}" + item.artist
            guard seen.insert(key).inserted else { return nil }
            return Album(title: item.album, artist: item.artist, artwork: item.artwork,
                         tracks: tracks.filter { $0.album == item.album && $0.artist == item.artist })
        }
    }

    func track(_ id: String) -> Track? { tracks.first { $0.id == id } }
    func results(for query: String) -> [Track] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return tracks.filter { "\($0.title) \($0.artist) \($0.album)".localizedStandardContains(term) }
    }

    func select(_ item: Track, from collection: [Track]? = nil) {
        audio.stop()
        loadedID = nil
        currentID = item.id
        queue = (collection ?? tracks).map(\.id)
        playCurrent()
    }

    func outputSettingsChanged() {
        // Changing a transport never starts audio automatically. Reload the
        // selected track with the new mode on the next explicit Play.
        audio.stop()
        loadedID = nil
        syncNowPlaying()
    }

    func togglePlayback() {
        if isPlaying { audio.pause() }
        else { playCurrent() }
    }

    private func playCurrent() {
        intro.stop()
        guard let item = currentTrack else { return }
        guard !item.isDemo, store.mediaURL(for: item) != nil else {
            importNotice = "這是介面範例。請先從「＋」匯入音樂檔案。"
            return
        }
        do {
            if loadedID != item.id {
                let url = try store.prepareForPlayback(item)
                try audio.load(url)
                loadedID = item.id
            }
            try audio.play()
        } catch {
            audio.stop()
            loadedID = nil
            importNotice = "無法播放「\(item.title)」：\(error.localizedDescription)"
        }
    }

    /// Only a successfully loaded real file may claim the system Now Playing surface.
    func syncNowPlaying() {
        guard let item = currentTrack, !item.isDemo, loadedID == item.id, audio.duration > 0 else {
            nowPlaying.update(nil)
            return
        }
        nowPlaying.update(NowPlayingState(trackID: item.id, title: item.title, artist: item.artist,
            album: item.album, duration: audio.duration, position: audio.position,
            isPlaying: audio.isPlaying, queueIndex: queue.firstIndex(of: item.id) ?? 0,
            queueCount: queue.count), artworkStyle: item.artwork,
            artworkImage: store.mediaURL(for: item).flatMap { AlbumArtworkCache.shared.cachedImage(for: $0) })
    }

    @discardableResult func handleRemoteCommand(_ command: RemotePlaybackCommand) -> Bool {
        guard let item = currentTrack, !item.isDemo else { return false }
        switch command {
        case .play:
            if !isPlaying { playCurrent() }
            return isPlaying
        case .pause:
            guard loadedID == item.id else { return false }
            audio.pause()
        case .toggle:
            togglePlayback()
            return isPlaying || loadedID == item.id
        case .next, .previous:
            guard queue.count > 1 else { return false }
            if case .next = command { skip(1) } else { skip(-1) }
            return isPlaying
        case .seek(let position):
            guard position.isFinite, position >= 0, loadedID == item.id, audio.duration > 0 else { return false }
            seek(position)
        case .stop:
            audio.pause()
            audio.seek(0)
        }
        return true
    }

    func seek(_ value: Double) { audio.seek(value) }

    func skip(_ offset: Int) {
        guard !queue.isEmpty else { return }
        let index = currentID.flatMap { queue.firstIndex(of: $0) } ?? 0
        let next: Int
        if shuffle && offset > 0 && queue.count > 1 {
            next = queue.indices.filter { $0 != index }.randomElement() ?? index
        } else { next = ((index + offset) % queue.count + queue.count) % queue.count }
        audio.stop()
        loadedID = nil
        currentID = queue[next]
        if !useDemo { playCurrent() }
    }

    private func finishedPlaying() {
        if repeatEnabled {
            audio.seek(0)
            playCurrent()
        } else if shuffle && queue.count > 1 { skip(1) }
        else if let currentID, let index = queue.firstIndex(of: currentID), index + 1 < queue.count {
            skip(1)
        } else {
            audio.seek(playbackDuration)
        }
    }

    func toggleFavorite(_ item: Track) {
        if favorites.contains(item.id) { favorites.remove(item.id) }
        else { favorites.insert(item.id) }
        persist()
    }

    func addPlaylist(_ title: String) {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        playlists.append(MusicPlaylist(id: UUID(), title: value, subtitle: "你的播放清單", trackIDs: []))
        persist()
    }

    func deletePlaylists(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where playlists.indices.contains(index) { playlists.remove(at: index) }
        persist()
    }

    func add(_ item: Track, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }),
              !playlists[index].trackIDs.contains(item.id) else { return }
        playlists[index].trackIDs.append(item.id)
        persist()
    }

    func playNext(_ item: Track) {
        guard let currentID, let position = queue.firstIndex(of: currentID) else { select(item); return }
        queue.insert(item.id, at: position + 1)
        syncNowPlaying()
    }

    func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty, !isImporting else { return }
        guard canSave else { importNotice = "音樂庫無法讀取，已保留原始資料，暫時無法匯入。"; return }
        isImporting = true
        defer { isImporting = false }
        let report = await store.importFiles(urls)
        guard !report.tracks.isEmpty else {
            importNotice = "沒有匯入任何歌曲。請確認檔案已從雲端下載，且為未受保護、系統可解碼的音樂檔案。"
            return
        }
        let oldTracks = tracks
        let oldQueue = queue
        tracks.append(contentsOf: report.tracks)
        queue.append(contentsOf: report.tracks.map(\.id))
        do { try save() }
        catch {
            tracks = oldTracks
            queue = oldQueue
            store.discard(report.tracks)
            importNotice = "無法儲存匯入的音樂，請檢查 App 的可用儲存空間後重試。"
            return
        }
        if currentID == nil { currentID = report.tracks.first?.id }
        selectedTab = .library
        if !report.failures.isEmpty {
            importNotice = "已匯入 \(report.tracks.count) 首。以下檔案無法匯入：\n" + report.failures.joined(separator: "\n")
        }
    }

    private func save() throws {
        guard !useDemo, canSave else { return }
        try store.save(LibrarySnapshot(tracks: tracks, playlists: playlists, favorites: favorites))
    }
    private func persist() {
        do { try save() }
        catch { importNotice = "變更目前只保留於這次執行，無法寫入音樂庫，請檢查可用儲存空間。" }
    }

    func resetDemo() {
        guard useDemo else { return }
        audio.stop()
        tracks = DemoLibrary.tracks
        playlists = DemoLibrary.playlists
        queue = tracks.map(\.id)
        currentID = tracks.first?.id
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
