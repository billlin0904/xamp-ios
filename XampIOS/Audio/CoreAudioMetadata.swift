import Foundation
import XampCore

struct CoreMetadata: Sendable {
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let sampleRate: Double
    let replayGainTrack: Double?
}

enum CoreAudioMetadata {
    nonisolated static func read(_ url: URL) throws -> CoreMetadata {
        let values = try XAMPCore.metadata(at: url)
        return CoreMetadata(title: values["title"] as? String ?? "",
                            artist: values["artist"] as? String ?? "",
                            album: values["album"] as? String ?? "",
                            duration: (values["duration"] as? NSNumber)?.doubleValue ?? 0,
                            sampleRate: (values["sampleRate"] as? NSNumber)?.doubleValue ?? 0,
                            replayGainTrack: (values["replayGainTrack"] as? NSNumber)?.doubleValue)
    }

    nonisolated static func validate(_ url: URL) throws -> Double {
        try XAMPCore.validate(url: url)
    }

    nonisolated static func artwork(_ url: URL) -> Data? {
        XAMPCore.artwork(at: url)
    }
}
