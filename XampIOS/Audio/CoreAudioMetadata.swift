import Foundation
import XampCore

struct CoreMetadata: Sendable {
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let sampleRate: Double
    let replayGainTrack: Double?
    let albumArtist: String?
    let trackNumber: Int?
    let discNumber: Int?
}

enum CoreAudioMetadata {
    nonisolated static func read(_ url: URL) throws -> CoreMetadata {
        let values = try XAMPCore.metadata(at: url)
        return CoreMetadata(title: values["title"] as? String ?? "",
                            artist: ArtistName.normalized(values["artist"] as? String ?? ""),
                            album: values["album"] as? String ?? "",
                            duration: (values["duration"] as? NSNumber)?.doubleValue ?? 0,
                            sampleRate: (values["sampleRate"] as? NSNumber)?.doubleValue ?? 0,
                            replayGainTrack: (values["replayGainTrack"] as? NSNumber)?.doubleValue,
                            albumArtist: (values["albumArtist"] as? String).flatMap { $0.isEmpty ? nil : ArtistName.normalized($0) },
                            trackNumber: (values["track"] as? NSNumber)?.intValue.flatMapPositive,
                            discNumber: (values["disc"] as? NSNumber)?.intValue.flatMapPositive)
    }

    nonisolated static func validate(_ url: URL) throws -> Double {
        try XAMPCore.validate(url: url)
    }

    nonisolated static func artwork(_ url: URL) -> Data? {
        XAMPCore.artwork(at: url)
    }
}

private extension Int {
    var flatMapPositive: Int? { self > 0 ? self : nil }
}
