import Foundation
import Observation
import UIKit

enum MusicTab: Hashable, Sendable {
    case home, library, hotlist, search, settings
}

enum MusicSearchScope: String, CaseIterable, Identifiable {
    case all = "全部", title = "歌名", artist = "演出者", album = "專輯", filename = "檔名"
    var id: String { rawValue }
}

enum MusicFilePicker: Equatable {
    case music, folder, lyrics(String)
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
    var originalFilename: String? = nil
    var contentFingerprint: String? = nil
    /// A path inside this app's Documents, used for music transferred by Finder.
    var documentRelativePath: String? = nil
    var albumArtist: String? = nil
    var trackNumber: Int? = nil
    var discNumber: Int? = nil
    var albumFolderID: String? = nil
    var albumMetadataVersion: Int? = nil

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
    var id: String { groupingID ?? (title + "\u{0}" + artist) }
    let title: String
    let artist: String
    let artwork: ArtworkStyle
    let tracks: [Track]
    var groupingID: String? = nil
}

struct MusicPlaylist: Identifiable, Codable, Sendable {
    let id: UUID
    var title: String
    var subtitle: String
    var trackIDs: [String]
}

@MainActor @Observable
final class LibraryModel {
    var selectedTab: MusicTab = .home {
        didSet {
            guard oldValue != selectedTab else { return }
            if selectedTab == .home { playerReturnTab = oldValue }
            showPlayer = false
        }
    }
    private(set) var playerReturnTab: MusicTab = .library
    var searchQuery = ""
    var searchScope: MusicSearchScope = .all
    private(set) var tracks: [Track] = []
    var playlists: [MusicPlaylist] = []
    var queue: [String] = []
    var currentID: String? { didSet { if currentID != oldValue { karaoke.selectTrack(currentID) } } }
    var shuffle = false
    var repeatEnabled = false
    var favorites: Set<String> = []
    var showPlayer = false
    var isFilePickerPresented = false
    private(set) var filePickerKind: MusicFilePicker = .music
    private(set) var lyricsImportingTrackID: String?
    private(set) var lyricsRevision = 0
    var folderImportRequest: FolderImportRequest?
    var importNotice: String?
    private(set) var isImporting = false
    let intro: FirstLaunchIntroPlayer
    let karaoke = KaraokeController()
    let recordings: SingingRecordings
    let audio: LocalAudioPlayer
    let nowPlaying: NowPlayingController
    @ObservationIgnored private let store: MusicLibraryStore
    @ObservationIgnored private let useDemo: Bool
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private var refreshingAlbumMetadata = false
    @ObservationIgnored private var loadedID: String?
    @ObservationIgnored private var lockArtworkTask: Task<Void, Never>?
    @ObservationIgnored private var lockArtworkTrackID: String?
    @ObservationIgnored private var lockArtworkImage: UIImage?

    init(outputMode: AudioOutputMode? = nil, useDemo: Bool = false, storageRoot: URL? = nil, enableSystemControls: Bool = false, intro: FirstLaunchIntroPlayer = FirstLaunchIntroPlayer()) {
        self.intro = intro
        self.audio = LocalAudioPlayer(outputMode: outputMode)
        recordings = SingingRecordings(directory: storageRoot.map { $0.appendingPathComponent("Recordings", isDirectory: true) })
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
        audio.onStateChange = { [weak self] in
            guard let self else { return }
            if self.audio.isPlaying { self.recordings.stopPreview() }
            self.syncNowPlaying()
        }
        audio.onRecordedTake = { [weak self] take in self?.recordings.accept(take) }
        audio.onRecordingError = { [weak self] message in self?.recordings.report(message) }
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
        AlbumGrouping.albums(from: tracks)
    }

    /// Backfill old indexes once, without reimporting audio or changing track IDs.
    func refreshAlbumMetadata() async {
        guard !useDemo, canSave, !refreshingAlbumMetadata, !isImporting else { return }
        var renamed = false
        for index in tracks.indices {
            let artist = ArtistName.normalized(tracks[index].artist)
            let albumArtist = tracks[index].albumArtist.map(ArtistName.normalized)
            if artist != tracks[index].artist || albumArtist != tracks[index].albumArtist {
                tracks[index].artist = artist
                tracks[index].albumArtist = albumArtist
                renamed = true
            }
        }
        if renamed { persist(); syncNowPlaying() }
        let pending = tracks.filter { $0.albumMetadataVersion == nil }.compactMap { track in
            store.mediaURL(for: track).map { (track.id, $0) }
        }
        guard !pending.isEmpty else { return }
        refreshingAlbumMetadata = true
        defer { refreshingAlbumMetadata = false }
        let updates = await Task.detached(priority: .utility) {
            var values: [String: CoreMetadata] = [:]
            for (id, url) in pending {
                guard !Task.isCancelled else { break }
                if let metadata = try? CoreAudioMetadata.read(url) { values[id] = metadata }
            }
            return values
        }.value
        guard !Task.isCancelled else { return }
        for index in tracks.indices {
            guard tracks[index].albumMetadataVersion == nil, let metadata = updates[tracks[index].id] else { continue }
            tracks[index].albumArtist = metadata.albumArtist
            tracks[index].trackNumber = metadata.trackNumber
            tracks[index].discNumber = metadata.discNumber
            tracks[index].albumMetadataVersion = 1
        }
        if !updates.isEmpty { persist(); syncNowPlaying() }
    }

    func track(_ id: String) -> Track? { tracks.first { $0.id == id } }
    func results(for query: String, scope: MusicSearchScope = .all) -> [Track] {
        func normalized(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
        }
        let terms = normalized(query).split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return [] }
        return tracks.filter { track in
            let field: String
            switch scope {
            case .all: field = "\(track.title) \(track.artist) \(track.album) \(track.originalFilename ?? "") \(track.format)"
            case .title: field = track.title
            case .artist: field = track.artist
            case .album: field = track.album
            case .filename: field = track.originalFilename ?? track.title
            }
            let haystack = normalized(field)
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    var isPlayerVisible: Bool { showPlayer || (selectedTab == .home && currentTrack != nil) }

    func presentPlayer() {
        if selectedTab != .home { playerReturnTab = selectedTab }
        showPlayer = true
    }

    func collapsePlayer() {
        showPlayer = false
        if selectedTab == .home { selectedTab = playerReturnTab == .home ? .library : playerReturnTab }
    }

    func select(_ item: Track, from collection: [Track]? = nil) {
        audio.stop()
        loadedID = nil
        currentID = item.id
        queue = (collection ?? tracks).map(\.id)
        playCurrent()
    }

    func outputSettingsChanged() {
        karaoke.cancelPreparation()
        karaoke.setEnabled(false)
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
        recordings.stopPreview()
        guard let item = currentTrack else { return }
        guard !item.isDemo, store.mediaURL(for: item) != nil else {
            importNotice = "這是介面範例。請先從「＋」匯入音樂檔案。"
            return
        }
        do {
            if loadedID != item.id {
                let url = try store.prepareForPlayback(item)
                try audio.load(url, karaoke: karaoke.enabled ? karaoke.stems : nil, vocalLevel: karaoke.vocalLevel)
                loadedID = item.id
            }
            try audio.play()
        } catch {
            audio.stop()
            loadedID = nil
            importNotice = "無法播放「\(item.title)」：\(error.localizedDescription)"
        }
    }

    func prepareKaraoke() async {
        guard !recordings.isSaving, !recordings.canRetry else { return }
        guard let item = currentTrack, !item.isDemo, let source = currentAudioURL else { return }
        let ready = await karaoke.prepare(id: item.id, source: source)
        guard ready, currentID == item.id else { return }
        setKaraokeEnabled(true)
    }

    func setKaraokeEnabled(_ enabled: Bool) {
        guard let item = currentTrack, !item.isDemo, let url = currentAudioURL else { return }
        recordings.stopPreview()
        karaoke.setEnabled(enabled)
        let savedPosition = audio.position, resume = audio.isPlaying
        do {
            try audio.load(url, karaoke: karaoke.enabled ? karaoke.stems : nil, vocalLevel: karaoke.vocalLevel)
            loadedID = item.id
            audio.seek(min(savedPosition, audio.duration))
            if resume { try audio.play() }
            syncNowPlaying()
        } catch {
            audio.stop(); loadedID = nil; karaoke.setEnabled(false)
            importNotice = "無法切換卡拉 OK：\(error.localizedDescription)"
        }
    }

    func setKaraokeVocalLevel(_ value: Float) {
        guard !audio.isRecording else { return }
        karaoke.setLevel(value)
        audio.setVocalLevel(karaoke.vocalLevel)
    }

    func removeKaraokeCache() async {
        guard !audio.isRecording, !recordings.isSaving, !recordings.canRetry else { return }
        guard let stems = karaoke.stems else { return }
        if karaoke.enabled { setKaraokeEnabled(false) }
        karaoke.clearReady()
        do { try await KaraokePreparation.shared.remove(stems) }
        catch { importNotice = "無法清除伴奏快取：\(error.localizedDescription)" }
    }

    func beginSinging() async {
        guard let track = currentTrack, !track.isDemo, karaoke.stems != nil,
              !audio.isRecording, !recordings.isSaving, !recordings.canRetry, !recordings.requestingPermission else { return }
        guard await recordings.requestPermission() else { return }
        // Permission dialogs suspend this operation; never start a stale song.
        guard !Task.isCancelled, currentID == track.id, karaoke.stems != nil, !recordings.isSaving else { return }
        recordings.stopPreview()
        if !karaoke.enabled || !audio.isKaraokeActive { setKaraokeEnabled(true) }
        guard audio.isKaraokeActive else { return }
        do {
            let free = try URL.cachesDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            let required = Int64(min(600, playbackDuration) * 44100 * 8 * 2) + 64 * 1024 * 1024
            if let free, free < required { throw SingingError.noSpace }
            let work = URL.cachesDirectory.appendingPathComponent("XAMP/Singing/" + UUID().uuidString, isDirectory: true)
            try audio.startSinging(SingingContext(title: track.title, artist: track.artist, workDirectory: work))
        } catch { recordings.report("無法開始錄音：\(error.localizedDescription)") }
    }

    func beginRehearsal() async {
        guard let id = currentID, !recordings.isSaving, !recordings.canRetry, !audio.isRecording else { return }
        if karaoke.stems == nil { await prepareKaraoke() }
        guard !Task.isCancelled, currentID == id, karaoke.stems != nil else { return }
        if !karaoke.enabled || !audio.isKaraokeActive { setKaraokeEnabled(true) }
        guard karaoke.enabled, audio.isKaraokeActive else { return }
        if !audio.isPlaying { playCurrent() }
    }

    func leaveSingingMode(restoringKaraoke enabled: Bool, trackID: String?) {
        karaoke.cancelPreparation()
        if audio.isRecording { audio.pause() }
        recordings.stopPreview()
        let restore = currentID == trackID && enabled
        if karaoke.enabled != restore { setKaraokeEnabled(restore) }
    }

    func previewRecording(_ item: SingingRecording) {
        guard !audio.isRecording, !recordings.isSaving else { return }
        audio.pause(); recordings.togglePreview(item)
    }

    /// Only a successfully loaded real file may claim the system Now Playing surface.
    func syncNowPlaying() {
        guard let item = currentTrack, !item.isDemo, loadedID == item.id, audio.duration > 0 else {
            lockArtworkTask?.cancel()
            lockArtworkTask = nil
            lockArtworkTrackID = nil
            lockArtworkImage = nil
            nowPlaying.update(nil)
            return
        }
        if lockArtworkTrackID != item.id {
            lockArtworkTask?.cancel()
            lockArtworkTrackID = item.id
            let url = store.mediaURL(for: item)
            lockArtworkImage = url.flatMap { AlbumArtworkCache.shared.cachedImage(for: $0) }
            if let url {
                lockArtworkTask = Task { [weak self] in
                    let image = await AlbumArtworkCache.shared.image(for: url)
                    guard !Task.isCancelled, let self, self.currentID == item.id,
                          self.loadedID == item.id, self.lockArtworkTrackID == item.id else { return }
                    self.lockArtworkImage = image
                    self.syncNowPlaying()
                }
            }
        }
        nowPlaying.update(NowPlayingState(trackID: item.id, title: item.title, artist: item.artist,
            album: item.album, duration: audio.duration, position: audio.position,
            isPlaying: audio.isPlaying, queueIndex: queue.firstIndex(of: item.id) ?? 0,
            queueCount: queue.count), artworkStyle: item.artwork,
            artworkImage: lockArtworkImage)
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

    func importScannedFiles(_ files: [DiscoveredMusic], from folder: URL) async {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        // If identical copies exist, retain the one with an explicitly paired lyric first.
        let ordered = files.filter { $0.lyricsURL != nil } + files.filter { $0.lyricsURL == nil }
        await importFiles(ordered.flatMap { item in [item.url] + (item.lyricsURL.map { [$0] } ?? []) }, skipDuplicates: true)
    }

    func loadLyrics(for track: Track) async throws -> LyricsDocument? {
        guard let original = try await store.lyrics(for: track) else { return nil }
        return await TraditionalChineseLyrics.shared.display(original)
    }

    func useOnlineLyrics(_ document: LyricsDocument, for track: Track) async throws {
        guard canSave, tracks.contains(where: { $0.id == track.id }), lyricsImportingTrackID == nil else { throw CocoaError(.fileWriteNoPermission) }
        lyricsImportingTrackID = track.id
        defer { lyricsImportingTrackID = nil }
        try await store.saveLyrics(document, for: track)
        lyricsRevision += 1
    }

    func openMusicPicker() {
        filePickerKind = .music
        isFilePickerPresented = true
    }

    func openFolderPicker() {
        filePickerKind = .folder
        isFilePickerPresented = true
    }

    func openLyricsPicker(for track: Track) {
        guard lyricsImportingTrackID == nil else { return }
        filePickerKind = .lyrics(track.id)
        isFilePickerPresented = true
    }

    func replaceLyrics(_ source: URL, for track: Track) async {
        guard lyricsImportingTrackID == nil else { return }
        lyricsImportingTrackID = track.id
        defer { lyricsImportingTrackID = nil }
        do {
            _ = try await importLyrics(source, for: track)
            lyricsRevision += 1
        } catch { importNotice = "無法匯入歌詞：\(error.localizedDescription)" }
    }

    func importLyrics(_ source: URL, for track: Track) async throws -> LyricsDocument {
        guard canSave, tracks.contains(where: { $0.id == track.id }) else { throw CocoaError(.fileWriteNoPermission) }
        return try await store.importLyrics(source, for: track)
    }

    func importFiles(_ urls: [URL], skipDuplicates: Bool = false) async {
        guard !urls.isEmpty, !isImporting else { return }
        guard urls.contains(where: { $0.pathExtension.lowercased() != "lrc" }) else {
            importNotice = "若要替現有歌曲加入歌詞，請在播放頁按「顯示歌詞 → 匯入歌詞」。也能將同名音樂與 LRC 一起選取匯入。"
            return
        }
        guard canSave else { importNotice = "音樂庫無法讀取，已保留原始資料，暫時無法匯入。"; return }
        isImporting = true
        defer { isImporting = false }
        let report = await store.importFiles(urls, existingTracks: skipDuplicates ? tracks : [], skipDuplicates: skipDuplicates)
        guard !report.tracks.isEmpty else {
            importNotice = report.duplicates > 0
                ? "已略過 \(report.duplicates) 首內容相同的歌曲。" + (report.failures.isEmpty ? "" : "另有 \(report.failures.count) 個檔案無法匯入。")
                : "沒有匯入任何歌曲。請確認檔案已從雲端下載，且為未受保護、系統可解碼的音樂檔案。"
            return
        }
        let oldTracks = tracks
        let oldQueue = queue
        for index in tracks.indices {
            if let hash = report.recoveredFingerprints[tracks[index].id] { tracks[index].contentFingerprint = hash }
        }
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
        if skipDuplicates || !report.failures.isEmpty || !report.lyricFailures.isEmpty {
            var messages = ["已匯入 \(report.tracks.count) 首歌曲。"]
            if report.duplicates > 0 { messages.append("略過 \(report.duplicates) 首重複歌曲。") }
            if !report.failures.isEmpty { messages.append("無法匯入：\n" + report.failures.prefix(20).joined(separator: "\n")) }
            if !report.lyricFailures.isEmpty { messages.append("歌曲已保留，但以下歌詞無法讀取：\n" + report.lyricFailures.prefix(20).joined(separator: "\n")) }
            importNotice = messages.joined(separator: "\n")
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
