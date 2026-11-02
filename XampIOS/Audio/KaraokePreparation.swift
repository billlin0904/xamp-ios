import AVFoundation
import CryptoKit
import Foundation
import XampCore

/// Only generated audio is held here. Source music and library metadata are never overwritten.
struct KaraokeStems: Sendable, Equatable {
    let directory: URL
    let frames: Int64
    let gain: Float
    var backing: URL { directory.appendingPathComponent("backing.caf") }
    var vocals: URL { directory.appendingPathComponent("vocals.caf") }
    var duration: Double { Double(frames) / 44100 }
}

enum KaraokeError: LocalizedError {
    case modelUnavailable, invalidModel, invalidAudio, tooLong, insufficientSpace, busy
    var errorDescription: String? {
        switch self {
        case .modelUnavailable: "找不到伴奏模型，請重新安裝完整版 XAMP。"
        case .invalidModel: "伴奏模型沒有產生有效音訊，原始音樂已保留。"
        case .invalidAudio: "這個檔案無法製作伴奏。"
        case .tooLong: "目前支援為 10 分鐘以內的歌曲製作伴奏。"
        case .insufficientSpace: "可用空間不足，請先清出儲存空間再製作伴奏。"
        case .busy: "正在處理另一首歌曲，請稍後再試。"
        }
    }
}

struct KaraokeCacheRecord: Codable {
    let key: String
    let model: String
    let frames: Int64
    let gain: Float
}

/// Core ML predictions are chunked; memory use is independent of song length.
actor KaraokePreparation {
    static let shared = KaraokePreparation()
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    private let root: URL
    private var separator: KaraokeSeparator?
    private var busy = false
    private let budget: Int64 = 768 * 1024 * 1024

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("XAMP/Karaoke", isDirectory: true)
    }

    func prepare(_ source: URL, progress: @Sendable (Double) async -> Void) async throws -> KaraokeStems {
        guard !busy else { throw KaraokeError.busy }
        busy = true
        defer { busy = false; separator = nil }
        try Task.checkCancellation()
        let key = try Self.fingerprint(source)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = root.appendingPathComponent(key, isDirectory: true)
        if let stems = try cached(at: destination, key: key) { await progress(1); return stems }
        // Recover after termination during a prediction or a background timeout.
        for old in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            where old.lastPathComponent.hasPrefix("pending-") {
            try FileManager.default.removeItem(at: old)
        }
        // A previous failed or OS-purged cache is generated data, safe to replace.
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        let decoder = XAMPCoreDecoder()
        try decoder.load(url: source, sampleRate: 44100)
        guard decoder.duration > 0, decoder.duration.isFinite else { throw KaraokeError.invalidAudio }
        guard decoder.duration <= 600 else { throw KaraokeError.tooLong }
        try evict(keeping: nil)
        let required = Int64(decoder.duration * 44100 * 2 * 4 * 3) + 256 * 1024 * 1024
        if let free = try root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           free < required { throw KaraokeError.insufficientSpace }
        let temporary = root.appendingPathComponent("pending-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let sourceFile = temporary.appendingPathComponent("source.caf")
        var frames: Int64 = 0, mean = 0.0, m2 = 0.0, channelEnergy = 0.0
        do {
            let writer = try Self.writer(sourceFile)
            while true {
                try Task.checkCancellation()
                let data = try decoder.read(frames: 8192)
                if data.isEmpty { break }
                let count = data.count / 8
                guard count > 0 else { throw KaraokeError.invalidAudio }
                let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(count))!
                buffer.frameLength = AVAudioFrameCount(count)
                try data.withUnsafeBytes { bytes in
                    for i in 0..<count {
                        let l = bytes.loadUnaligned(fromByteOffset: i * 8, as: Float.self)
                        let r = bytes.loadUnaligned(fromByteOffset: i * 8 + 4, as: Float.self)
                        guard l.isFinite, r.isFinite else { throw KaraokeError.invalidAudio }
                        buffer.floatChannelData![0][i] = l; buffer.floatChannelData![1][i] = r
                        frames += 1
                        let mono = Double(l + r) / 2, delta = mono - mean
                        mean += delta / Double(frames); m2 += delta * (mono - mean)
                        channelEnergy += (Double(l) * Double(l) + Double(r) * Double(r)) / 2
                    }
                }
                try writer.write(from: buffer)
                if frames % (8192 * 8) < 8192 { await progress(min(0.15, Double(frames) / (decoder.duration * 44100) * 0.15)) }
            }
        }
        guard frames > 0 else { throw KaraokeError.invalidAudio }
        let monoStd = sqrt(max(0, m2 / Double(max(1, frames - 1))))
        let std = monoStd > 1e-5 ? monoStd : sqrt(channelEnergy / Double(frames))
        await progress(0.16)
        if separator == nil { separator = try KaraokeSeparator() }
        let peak = try await separate(sourceFile, frames: frames, mean: Float(mean), std: Float(std), directory: temporary, progress: progress)
        try Task.checkCancellation()
        try FileManager.default.removeItem(at: sourceFile)
        let gain = min(1, 0.95 / max(peak, 0.95))
        let record = KaraokeCacheRecord(key: key, model: KaraokeSeparator.version, frames: frames, gain: gain)
        try JSONEncoder().encode(record).write(to: temporary.appendingPathComponent("ready.json"), options: .atomic)
        try FileManager.default.moveItem(at: temporary, to: destination)
        try evict(keeping: key)
        await progress(1)
        return KaraokeStems(directory: destination, frames: frames, gain: gain)
    }

    private func separate(_ url: URL, frames: Int64, mean: Float, std: Float, directory: URL,
                          progress: @Sendable (Double) async -> Void) async throws -> Float {
        let reader = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let backing = try Self.writer(directory.appendingPathComponent("backing.caf"))
        let vocals = try Self.writer(directory.appendingPathComponent("vocals.caf"))
        let n = StemDSP.segmentSamples, step = n * 3 / 4
        let weights = (0..<n).map { Float(min($0 + 1, n - $0)) / Float(n / 2) }
        var accum = [[Float](repeating: 0, count: n), [Float](repeating: 0, count: n)]
        var sums = [Float](repeating: 0, count: n), peak: Float = 0
        for offset in stride(from: Int64(0), to: frames, by: step) {
            try Task.checkCancellation()
            let valid = Int(min(Int64(n), frames - offset))
            let input = try Self.read(reader, from: offset, count: valid)
            var normalized = [[Float](repeating: 0, count: n), [Float](repeating: 0, count: n)]
            if std > 1e-7 {
                for c in 0..<2 { for i in 0..<valid { normalized[c][i] = (input.floatChannelData![c][i] - mean) / std } }
            }
            let predicted = std > 1e-7 ? try autoreleasepool { try separator!.vocals(left: normalized[0], right: normalized[1]) }
                : [[Float](repeating: 0, count: n), [Float](repeating: 0, count: n)]
            for i in 0..<valid {
                sums[i] += weights[i]
                for c in 0..<2 { accum[c][i] += (predicted[c][i] * std + mean) * weights[i] }
            }
            let emitted = Int(min(Int64(step), frames - offset))
            let v = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(emitted))!
            let b = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(emitted))!
            v.frameLength = AVAudioFrameCount(emitted); b.frameLength = AVAudioFrameCount(emitted)
            for c in 0..<2 {
                for i in 0..<emitted {
                    let original = input.floatChannelData![c][i]
                    let vocal = accum[c][i] / max(sums[i], 1e-12)
                    let instrumental = original - vocal
                    guard vocal.isFinite, instrumental.isFinite else { throw KaraokeError.invalidModel }
                    v.floatChannelData![c][i] = vocal; b.floatChannelData![c][i] = instrumental
                    peak = max(peak, abs(original), abs(instrumental))
                }
                accum[c].removeFirst(emitted); accum[c].append(contentsOf: repeatElement(0, count: emitted))
            }
            sums.removeFirst(emitted); sums.append(contentsOf: repeatElement(0, count: emitted))
            try vocals.write(from: v); try backing.write(from: b)
            await progress(0.2 + 0.78 * Double(offset + Int64(emitted)) / Double(frames))
        }
        return peak
    }

    private func cached(at directory: URL, key: String) throws -> KaraokeStems? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("ready.json")),
              let record = try? JSONDecoder().decode(KaraokeCacheRecord.self, from: data),
              record.key == key, record.model == KaraokeSeparator.version, record.frames > 0,
              record.gain.isFinite, record.gain > 0, record.gain <= 1 else { return nil }
        let stems = KaraokeStems(directory: directory, frames: record.frames, gain: record.gain)
        for url in [stems.backing, stems.vocals] {
            guard let file = try? AVAudioFile(forReading: url), file.length == record.frames,
                  file.processingFormat.sampleRate == 44100, file.processingFormat.channelCount == 2 else { return nil }
        }
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: directory.path)
        return stems
    }

    func remove(_ stems: KaraokeStems) throws {
        guard stems.directory.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL else { return }
        try FileManager.default.removeItem(at: stems.directory)
    }

    private func evict(keeping key: String?) throws {
        let directories = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { !$0.lastPathComponent.hasPrefix("pending-") && !$0.lastPathComponent.hasPrefix(".") }
        let items = directories.map { url -> (URL, Int64, Date) in
            let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            let bytes = files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            return (url, bytes, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var total = items.reduce(Int64(0)) { $0 + $1.1 }
        for item in items where total > budget && item.0.lastPathComponent != key {
            try FileManager.default.removeItem(at: item.0); total -= item.1
        }
    }

    static func fingerprint(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        hash.update(data: Data(KaraokeSeparator.version.utf8))
        while let data = try file.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation(); hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    private static func writer(_ url: URL) throws -> AVAudioFile {
        try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }
    private static func read(_ file: AVAudioFile, from position: Int64, count: Int) throws -> AVAudioPCMBuffer {
        file.framePosition = position
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
        guard Int(buffer.frameLength) == count else { throw KaraokeError.invalidAudio }
        return buffer
    }
}
