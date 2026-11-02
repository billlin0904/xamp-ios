import AVFoundation
import Foundation

struct SingingRecording: Codable, Identifiable, Sendable, Equatable {
    let id: UUID
    let title: String
    let artist: String
    let date: Date
    let duration: Double
    var audioFilename: String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        var name = ""
        for character in title {
            let part = String(character).unicodeScalars.contains { forbidden.contains($0) } ? "_" : String(character)
            if name.utf8.count + part.utf8.count > 160 { break }
            name += part
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return (name.isEmpty ? "XAMP Recording" : name) + "-" + id.uuidString.prefix(8) + ".m4a"
    }
}

actor SingingExporter {
    static let shared = SingingExporter()
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!

    func save(_ take: SingingTake, to directory: URL) throws -> SingingRecording {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let record = SingingRecording(id: take.id, title: take.title, artist: take.artist, date: take.date, duration: take.duration)
        let destination = directory.appendingPathComponent(record.audioFilename)
        // A retry after metadata failure keeps an already completed audio file.
        if !FileManager.default.fileExists(atPath: destination.path) {
            let mix = take.workDirectory.appendingPathComponent("mix.caf")
            let peak = try renderMix(take, to: mix)
            let pending = take.workDirectory.appendingPathComponent("export.m4a")
            try encode(mix, to: pending, gain: min(1, 0.98 / max(peak, 0.98)))
            try FileManager.default.moveItem(at: pending, to: destination)
        }
        try JSONEncoder().encode(record).write(to: directory.appendingPathComponent(take.id.uuidString + ".json"), options: .atomic)
        // Remove only this generated work directory, after durable audio + metadata.
        try? FileManager.default.removeItem(at: take.workDirectory)
        return record
    }

    /// Same 44.1 kHz frame domain as the player. A negative microphone offset
    /// trims pre-roll; a positive offset pads silence. Chunked float mixing keeps
    /// peaks above unity intact until one common normalization pass.
    func renderMix(_ take: SingingTake, to url: URL) throws -> Float {
        guard take.duration.isFinite, take.duration >= 1, take.duration <= 600,
              take.songStart.isFinite, take.songStart >= 0,
              take.microphoneOffset.isFinite, abs(take.microphoneOffset) < 2,
              take.originalVocalLevel.isFinite, (0...1).contains(take.originalVocalLevel),
              take.stems.gain.isFinite, (0...1).contains(take.stems.gain) else { throw SingingError.invalidTiming }
        let backing = try reader(take.stems.backing), vocals = try reader(take.stems.vocals), microphone = try reader(take.microphone)
        let count = Int64((take.duration * 44100).rounded()), start = Int64((take.songStart * 44100).rounded())
        guard start + count <= backing.length, start + count <= vocals.length else { throw SingingError.invalidTiming }
        let offset = Int64((take.microphoneOffset * 44100).rounded())
        let writer = try AVAudioFile(forWriting: url, settings: Self.format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        var peak: Float = 0
        for position in stride(from: Int64(0), to: count, by: 4096) {
            try Task.checkCancellation()
            let frames = Int(min(4096, count - position))
            let b = try read(backing, start: start + position, count: frames)
            let v = try read(vocals, start: start + position, count: frames)
            let voice = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(frames))!
            voice.frameLength = AVAudioFrameCount(frames)
            for c in 0..<2 { voice.floatChannelData![c].initialize(repeating: 0, count: frames) }
            let micPosition = position - offset
            let leading = Int(min(Int64(frames), max(0, -micPosition)))
            let available = Int(min(Int64(frames - leading), max(0, microphone.length - max(0, micPosition))))
            if available > 0 {
                let m = try read(microphone, start: max(0, micPosition), count: available)
                for c in 0..<2 { voice.floatChannelData![c].advanced(by: leading).update(from: m.floatChannelData![c], count: available) }
            }
            for c in 0..<2 { for i in 0..<frames {
                let value = take.stems.gain * (b.floatChannelData![c][i] + take.originalVocalLevel * v.floatChannelData![c][i]) + voice.floatChannelData![c][i]
                guard value.isFinite else { throw SingingError.captureFailed }
                voice.floatChannelData![c][i] = value; peak = max(peak, abs(value))
            } }
            try writer.write(from: voice)
        }
        return peak
    }
    private func encode(_ source: URL, to destination: URL, gain: Float) throws {
        let input = try reader(source)
        // Replacing an interrupted export is safe: this is an unpublished temp.
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        let writer = try AVAudioFile(forWriting: destination,
            settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
                       AVEncoderBitRateKey: 256000], commonFormat: .pcmFormatFloat32, interleaved: false)
        for position in stride(from: Int64(0), to: input.length, by: 4096) {
            try Task.checkCancellation()
            let count = Int(min(4096, input.length - position)), buffer = try read(input, start: position, count: count)
            for c in 0..<2 { for i in 0..<count { buffer.floatChannelData![c][i] *= gain } }
            try writer.write(from: buffer)
        }
    }
    private func reader(_ url: URL) throws -> AVAudioFile {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard file.processingFormat.sampleRate == 44100, file.processingFormat.channelCount == 2 else { throw SingingError.invalidTiming }
        return file
    }
    private func read(_ file: AVAudioFile, start: Int64, count: Int) throws -> AVAudioPCMBuffer {
        file.framePosition = start
        let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(count))!
        try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
        guard Int(buffer.frameLength) == count else { throw SingingError.captureFailed }
        return buffer
    }
}
