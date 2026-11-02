import CryptoKit
import Foundation

enum AlbumGrouping {
    private static func normalized(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    private static func artistKey(_ text: String) -> String {
        normalized(text).replacingOccurrences(of: " ", with: "")
    }
    private static func albumArtist(_ track: Track) -> String? {
        track.albumArtist.flatMap { normalized($0).isEmpty ? nil : ArtistName.normalized($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
    static func folderDiscNumber(_ name: String) -> Int? {
        guard let range = name.range(of: #"(?i)^(?:CD|DISC|DISK)[ _-]*([0-9]+)$"#, options: .regularExpression) else { return nil }
        return Int(name[range].filter(\.isNumber)).flatMap { $0 > 0 && $0 <= 999 ? $0 : nil }
    }
    static func sourceFolderID(_ file: URL) -> String {
        var folder = file.deletingLastPathComponent()
        if folderDiscNumber(folder.lastPathComponent) != nil { folder.deleteLastPathComponent() }
        return SHA256.hash(data: Data(folder.standardizedFileURL.path.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static func documentFolder(_ track: Track) -> String? {
        guard let path = track.documentRelativePath else { return nil }
        var parts = path.split(separator: "/").map(String.init)
        guard parts.count > 1 else { return nil }
        parts.removeLast()
        if let last = parts.last, folderDiscNumber(last) != nil { parts.removeLast() }
        return parts.joined(separator: "/")
    }
    private static func disc(_ track: Track) -> Int? {
        track.discNumber ?? track.documentRelativePath.flatMap {
            folderDiscNumber(($0 as NSString).deletingLastPathComponent.components(separatedBy: "/").last ?? "")
        }
    }
    private static func title(_ track: Track) -> String {
        let value = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard disc(track) != nil else { return value }
        // A disc suffix is merged only when a real disc tag/folder supports it.
        return value.replacingOccurrences(of: #"(?i)\s+(?:DISC|DISK|CD)\s*[0-9]+$"#, with: "", options: .regularExpression)
    }

    static func albums(from tracks: [Track]) -> [Album] {
        func context(_ track: Track) -> String {
            normalized(title(track)) + "\u{0}" +
                (track.albumFolderID ?? documentFolder(track) ?? ("artist:" + artistKey(track.artist)))
        }
        // Missing ALBUMARTIST can inherit the unique tagged album artist from
        // the same source folder; ambiguous folders stay separate.
        var contextualArtists: [String: Set<String>] = [:]
        for track in tracks {
            if let artist = albumArtist(track) { contextualArtists[context(track), default: []].insert(artistKey(artist)) }
        }
        var order: [String] = []
        var groups: [String: [(Int, Track)]] = [:]
        for (index, track) in tracks.enumerated() {
            let explicit = albumArtist(track).map(artistKey)
            let known = contextualArtists[context(track)] ?? []
            let owner = explicit ?? (known.count == 1 ? known.first! : "folder:" + context(track))
            let key = normalized(title(track)) + "\u{0}" + owner
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append((index, track))
        }
        return order.compactMap { key in
            guard let entries = groups[key], let first = entries.first?.1 else { return nil }
            let sorted = entries.sorted {
                let leftDisc = disc($0.1) ?? 1, rightDisc = disc($1.1) ?? 1
                if leftDisc != rightDisc { return leftDisc < rightDisc }
                let leftTrack = $0.1.trackNumber ?? Int.max, rightTrack = $1.1.trackNumber ?? Int.max
                return leftTrack == rightTrack ? $0.0 < $1.0 : leftTrack < rightTrack
            }.map(\.1)
            let tagged = entries.compactMap { albumArtist($0.1) }.first
            var counts: [String: Int] = [:]
            for (_, track) in entries { counts[artistKey(track.artist), default: 0] += 1 }
            let primary = entries.max { counts[artistKey($0.1.artist), default: 0] < counts[artistKey($1.1.artist), default: 0] }?.1.artist
            return Album(title: title(first), artist: tagged ?? primary ?? first.artist,
                         artwork: first.artwork, tracks: sorted, groupingID: key)
        }
    }
}
