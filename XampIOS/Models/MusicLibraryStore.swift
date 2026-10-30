import AVFoundation
import Foundation

struct LibrarySnapshot: Codable {
    var version = 1
    var tracks: [Track]
    var playlists: [MusicPlaylist]
    var favorites: Set<String>
}

struct ImportReport: Sendable {
    var tracks: [Track] = []
    var failures: [String] = []
}

/// Only relative, app-owned filenames are persisted; provider URLs never escape import.
struct MusicLibraryStore: Sendable {
    let root: URL
    var mediaDirectory: URL { root.appendingPathComponent("Music", isDirectory: true) }
    var indexURL: URL { root.appendingPathComponent("library.json") }

    init(root: URL? = nil) {
        self.root = root ?? URL.applicationSupportDirectory.appendingPathComponent("XAMP", isDirectory: true)
    }

    func mediaURL(for track: Track) -> URL? {
        guard let name = track.localFilename, name == (name as NSString).lastPathComponent,
              !name.isEmpty, name != ".", name != ".." else { return nil }
        return mediaDirectory.appendingPathComponent(name)
    }

    func prepareForPlayback(_ track: Track) throws -> URL {
        guard let url = mediaURL(for: track) else { throw CocoaError(.fileNoSuchFile) }
        // App-owned audio must remain readable for the next track after the phone locks.
        // Protection is still unavailable until the first device unlock following a reboot.
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                             ofItemAtPath: url.path)
        return url
    }

    func load() throws -> LibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return nil }
        let snapshot = try JSONDecoder().decode(LibrarySnapshot.self, from: Data(contentsOf: indexURL))
        guard snapshot.version == 1 else { throw CocoaError(.fileReadUnknown) }
        return snapshot
    }

    func save(_ snapshot: LibrarySnapshot) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: indexURL, options: .atomic)
    }

    func importFiles(_ urls: [URL]) async -> ImportReport {
        var report = ImportReport()
        for url in urls {
            do { report.tracks.append(try await importFile(url)) }
            catch { report.failures.append(url.lastPathComponent) }
        }
        return report
    }

    private func importFile(_ source: URL) async throws -> Track {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let ext = source.pathExtension.lowercased()
        let destination = mediaDirectory.appendingPathComponent(id).appendingPathExtension(ext.isEmpty ? "audio" : ext)
        var committed = false
        defer { if !committed { try? FileManager.default.removeItem(at: destination) } }
        var coordinationError: NSError?
        var copyError: (any Error)?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
            do { try FileManager.default.copyItem(at: readable, to: destination) }
            catch { copyError = error }
        }
        if let error = coordinationError ?? (copyError as NSError?) { throw error }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                             ofItemAtPath: destination.path)
        // Import and playback share the C++ AudioToolbox streaming decoder.
        // Native work runs off the main actor and returns only Sendable values.
        let (duration, metadata) = try await Task.detached(priority: .userInitiated) {
            let duration = try CoreAudioMetadata.validate(destination)
            return (duration, try? CoreAudioMetadata.read(destination))
        }.value
        func clean(_ value: String?) -> String? {
            guard let value else { return nil }
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        // The shared reader supplies a filename when a title tag is absent.
        let taggedTitle = clean(metadata?.title)
        let title = taggedTitle == destination.deletingPathExtension().lastPathComponent
            ? source.deletingPathExtension().lastPathComponent
            : taggedTitle ?? source.deletingPathExtension().lastPathComponent
        let artist = clean(metadata?.artist) ?? "未知演出者"
        let album = clean(metadata?.album) ?? "匯入的音樂"
        committed = true
        return Track(id: id, title: title, artist: artist, album: album, duration: duration,
                     format: ext.isEmpty ? "音訊" : ext.uppercased(), artwork: .sand,
                     isDemo: false, localFilename: destination.lastPathComponent)
    }

    func discard(_ tracks: [Track]) {
        for track in tracks { if let url = mediaURL(for: track) { try? FileManager.default.removeItem(at: url) } }
    }
}
