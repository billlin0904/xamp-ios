import AVFoundation
import Foundation
import CryptoKit

struct LibrarySnapshot: Codable {
    var version = 1
    var tracks: [Track]
    var playlists: [MusicPlaylist]
    var favorites: Set<String>
}

struct ImportReport: Sendable {
    var tracks: [Track] = []
    var failures: [String] = []
    var duplicates = 0
    var lyricFailures: [String] = []
    var recoveredFingerprints: [String: String] = [:]
}

/// Only relative, app-owned filenames are persisted; provider URLs never escape import.
struct MusicLibraryStore: Sendable {
    let root: URL
    let documentsDirectory: URL
    var mediaDirectory: URL { root.appendingPathComponent("Music", isDirectory: true) }
    var indexURL: URL { root.appendingPathComponent("library.json") }
    var lyricsDirectory: URL { root.appendingPathComponent("Lyrics", isDirectory: true) }

    init(root: URL? = nil, documentsRoot: URL? = nil) {
        self.root = root ?? URL.applicationSupportDirectory.appendingPathComponent("XAMP", isDirectory: true)
        documentsDirectory = documentsRoot ?? (root.map { $0.appendingPathComponent("Documents", isDirectory: true) } ?? URL.documentsDirectory)
    }

    func mediaURL(for track: Track) -> URL? {
        if let path = track.documentRelativePath {
            // Documents is user-visible. Reject traversal and symlinks escaping its
            // resolved root rather than treating index data as an arbitrary file URL.
            let parts = path.components(separatedBy: "/")
            guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
                  !path.contains("\\"), !path.contains("\u{0}") else { return nil }
            let base = documentsDirectory.resolvingSymlinksInPath().standardizedFileURL
            var component = base
            for part in parts {
                component.appendPathComponent(part)
                if let attributes = try? FileManager.default.attributesOfItem(atPath: component.path),
                   attributes[.type] as? FileAttributeType == .typeSymbolicLink { return nil }
            }
            let candidate = documentsDirectory.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
            guard candidate.path.hasPrefix(base.path + "/") else { return nil }
            return candidate
        }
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

    func importFiles(_ urls: [URL], existingTracks: [Track] = [], skipDuplicates: Bool = false) async -> ImportReport {
        var report = ImportReport()
        var known = Set(existingTracks.compactMap(\.contentFingerprint))
        if skipDuplicates {
            report.recoveredFingerprints = await Task.detached {
                var values: [String: String] = [:]
                for track in existingTracks where track.contentFingerprint == nil {
                    if let url = mediaURL(for: track), let digest = try? Self.fingerprint(url) { values[track.id] = digest }
                }
                return values
            }.value
            known.formUnion(report.recoveredFingerprints.values)
        }
        let sidecars = Dictionary(urls.filter { $0.pathExtension.lowercased() == "lrc" }
            .map { (LocalMusicScanner.pairKey($0), $0) }, uniquingKeysWith: { first, _ in first })
        for url in urls where url.pathExtension.lowercased() != "lrc" {
            do {
                guard let track = try await importFile(url, known: skipDuplicates ? known : [],
                                                       lyricsSource: sidecars[LocalMusicScanner.pairKey(url)], report: &report) else {
                    report.duplicates += 1; continue
                }
                report.tracks.append(track)
                if let hash = track.contentFingerprint { known.insert(hash) }
            }
            catch { report.failures.append(url.lastPathComponent) }
        }
        return report
    }

    private func importFile(_ source: URL, known: Set<String>, lyricsSource: URL?, report: inout ImportReport) async throws -> Track? {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let ext = source.pathExtension.lowercased()
        let destination = mediaDirectory.appendingPathComponent(id).appendingPathExtension(ext.isEmpty ? "audio" : ext)
        var committed = false
        defer {
            if !committed {
                try? FileManager.default.removeItem(at: destination)
                if let lyrics = lyricsURL(for: id) { try? FileManager.default.removeItem(at: lyrics) }
            }
        }
        let digest = try await Task.detached(priority: .userInitiated) {
            var coordinationError: NSError?
            var copyError: (any Error)?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
                do { try FileManager.default.copyItem(at: readable, to: destination) }
                catch { copyError = error }
            }
            if let error = coordinationError ?? (copyError as NSError?) { throw error }
            return try Self.fingerprint(destination)
        }.value
        if known.contains(digest) { return nil }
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
        let track = Track(id: id, title: title, artist: artist, album: album, duration: duration,
                     format: ext.isEmpty ? "音訊" : ext.uppercased(), artwork: .sand,
                     isDemo: false, localFilename: destination.lastPathComponent,
                     originalFilename: source.lastPathComponent, contentFingerprint: digest,
                     albumArtist: clean(metadata?.albumArtist), trackNumber: metadata?.trackNumber,
                     discNumber: metadata?.discNumber ?? AlbumGrouping.folderDiscNumber(source.deletingLastPathComponent().lastPathComponent),
                     albumFolderID: AlbumGrouping.sourceFolderID(source), albumMetadataVersion: 1)
        if let lyricsSource {
            do { _ = try await importLyrics(lyricsSource, for: track) }
            catch { report.lyricFailures.append(lyricsSource.lastPathComponent) }
        }
        committed = true
        return track
    }

    func discard(_ tracks: [Track]) {
        for track in tracks {
            // Roll back only imported private copies, never shared Documents originals.
            if track.documentRelativePath == nil, let url = mediaURL(for: track) { try? FileManager.default.removeItem(at: url) }
            if let url = lyricsURL(for: track.id) { try? FileManager.default.removeItem(at: url) }
        }
    }

    private func lyricsURL(for id: String) -> URL? {
        guard !id.isEmpty, id == (id as NSString).lastPathComponent, id != ".", id != ".." else { return nil }
        return lyricsDirectory.appendingPathComponent(id).appendingPathExtension("json")
    }

    func lyrics(for track: Track) async throws -> LyricsDocument? {
        if let url = lyricsURL(for: track.id), FileManager.default.fileExists(atPath: url.path) {
            return try await Task.detached {
                try JSONDecoder().decode(LyricsDocument.self, from: Data(contentsOf: url))
            }.value
        }
        guard let url = mediaURL(for: track) else { return nil }
        // Embedded lyrics stay on-device; importing an LRC takes precedence over tags.
        guard let text = try? await AVURLAsset(url: url).load(.lyrics), !text.isEmpty else { return nil }
        return try LyricsParser.parse(text)
    }

    func importLyrics(_ source: URL, for track: Track) async throws -> LyricsDocument {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        guard let destination = lyricsURL(for: track.id) else { throw CocoaError(.fileWriteInvalidFileName) }
        return try await Task.detached(priority: .userInitiated) {
            var coordinationError: NSError?
            var readResult: Result<LyricsDocument, Error>?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
                readResult = Result {
                    let handle = try FileHandle(forReadingFrom: readable)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: LyricsParser.maximumBytes + 1) ?? Data()
                    return try LyricsParser.parse(LyricsParser.decode(data))
                }
            }
            if let coordinationError { throw coordinationError }
            guard let readResult else { throw LyricsError.unreadable }
            let document = try readResult.get()
            try FileManager.default.createDirectory(at: lyricsDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(document).write(to: destination, options: .atomic)
            return document
        }.value
    }

    func saveLyrics(_ document: LyricsDocument, for track: Track) async throws {
        guard !document.lines.isEmpty, document.lines.contains(where: { !$0.text.isEmpty }),
              let destination = lyricsURL(for: track.id) else { throw LyricsError.empty }
        try await Task.detached(priority: .userInitiated) {
            let data = try JSONEncoder().encode(document)
            guard data.count <= LyricsParser.maximumBytes * 4 else { throw LyricsError.tooLarge }
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at: lyricsDirectory, withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
        }.value
    }

    private static func fingerprint(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let data = try file.read(upToCount: 1024 * 1024), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
