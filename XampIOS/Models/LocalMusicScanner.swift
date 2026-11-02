import Foundation

struct DiscoveredMusic: Identifiable, Sendable {
    var id: URL { url }
    let url: URL
    let relativePath: String
    let lyricsURL: URL?
}

struct MusicScanResult: Sendable {
    var files: [DiscoveredMusic] = []
    var unreadableFolders = 0
    var reachedLimit = false
}

struct FolderImportRequest: Identifiable {
    let id = UUID()
    let url: URL
}

enum LocalMusicScanner {
    static let audioExtensions: Set<String> = ["flac", "wav", "wave", "mp3", "m4a", "aac", "aif", "aiff", "aifc", "caf", "mp4", "alac"]
    static let maximumFiles = 10_000

    static func scan(_ root: URL) async throws -> MusicScanResult {
        let access = root.startAccessingSecurityScopedResource()
        defer { if access { root.stopAccessingSecurityScopedResource() } }
        let worker = Task.detached(priority: .userInitiated) { try enumerate(root) }
        return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }

    private static func enumerate(_ root: URL) throws -> MusicScanResult {
        let manager = FileManager.default
        guard try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory == true,
              try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        var result = MusicScanResult()
        var audio: [URL] = []
        var lyrics: [String: URL] = [:]
        var visited = 0
        guard let enumerator = manager.enumerator(at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in
                result.unreadableFolders += 1
                return true
            }) else { throw CocoaError(.fileReadNoPermission) }
        for case let url as URL in enumerator {
            try Task.checkCancellation()
            visited += 1
            guard visited <= 100_000 else { result.reachedLimit = true; break }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else {
                result.unreadableFolders += 1; continue
            }
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            guard values.isRegularFile == true else { continue }
            let ext = url.pathExtension.lowercased()
            if ext == "lrc" { lyrics[pairKey(url)] = url }
            if audioExtensions.contains(ext) {
                if audio.count < maximumFiles { audio.append(url) }
                else { result.reachedLimit = true }
            }
        }
        let prefix = root.standardizedFileURL.path + "/"
        result.files = audio.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }.map {
            let path = $0.standardizedFileURL.path
            return DiscoveredMusic(url: $0, relativePath: path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : $0.lastPathComponent,
                                   lyricsURL: lyrics[pairKey($0)])
        }
        return result
    }

    static func pairKey(_ url: URL) -> String {
        // Keep directory identity; songs with the same name in different albums must not share lyrics.
        url.deletingLastPathComponent().standardizedFileURL.path + "/" +
        url.deletingPathExtension().lastPathComponent.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}
