import AVFoundation
import Foundation

enum SingingError: LocalizedError {
    case permission, inputUnavailable, tooShort, invalidTiming, captureFailed, noSpace
    var errorDescription: String? {
        switch self {
        case .permission: "尚未允許麥克風，請在系統設定中開啟 XAMP 2 的麥克風權限。"
        case .inputUnavailable: "目前沒有可用的麥克風，請確認音訊裝置後再試。"
        case .tooShort: "錄音太短，請至少錄製一秒。"
        case .invalidTiming: "無法對齊這次錄音，請重新錄製。"
        case .captureFailed: "錄音未能完整寫入，請確認可用空間後再試。"
        case .noSpace: "錄音空間不足，請先清出儲存空間。"
        }
    }
}

struct SingingContext: Sendable {
    let title: String
    let artist: String
    let workDirectory: URL
}

struct SingingTake: Sendable {
    let id: UUID
    let title: String
    let artist: String
    let date: Date
    let stems: KaraokeStems
    let microphone: URL
    /// Microphone frame zero relative to the scheduled accompaniment start.
    let microphoneOffset: Double
    let songStart: Double
    let duration: Double
    let originalVocalLevel: Float
    var workDirectory: URL { microphone.deletingLastPathComponent() }
}

/// AVAudioEngine invokes taps on its own thread. The file and statistics are
/// exclusively accessed under this lock, including removal/finalization.
final class SingingCaptureWriter: @unchecked Sendable {
    struct Snapshot {
        var frames: Int64 = 0
        var firstHostTime: UInt64?
        var firstSampleTime: Int64?
        var peak: Float = 0
        var failed = false
    }
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var state = Snapshot()
    private let maximumFrames: Int64

    init(url: URL, format: AVAudioFormat, maximumDuration: Double) throws {
        maximumFrames = Int64((maximumDuration + 2) * format.sampleRate)
        file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }
    func append(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        lock.lock(); defer { lock.unlock() }
        guard let file, !state.failed else { return }
        guard state.frames + Int64(buffer.frameLength) <= maximumFrames,
              let channels = buffer.floatChannelData else { state.failed = true; return }
        if state.frames == 0 {
            state.firstHostTime = time.isHostTimeValid ? time.hostTime : nil
            state.firstSampleTime = time.isSampleTimeValid ? time.sampleTime : nil
        }
        var peak: Float = 0
        for c in 0..<Int(buffer.format.channelCount) {
            for i in 0..<Int(buffer.frameLength) {
                let value = channels[c][i]
                guard value.isFinite else { state.failed = true; return }
                peak = max(peak, abs(value))
            }
        }
        do { try file.write(from: buffer); state.frames += Int64(buffer.frameLength); state.peak = min(peak, 1) }
        catch { state.failed = true }
    }
    func snapshot() -> Snapshot { lock.lock(); defer { lock.unlock() }; return state }
    func close() -> Snapshot { lock.lock(); defer { lock.unlock() }; file = nil; return state }
    nonisolated func makeTap() -> AVAudioNodeTapBlock {
        // The ObjC tap typedef is not @Sendable. Construct its closure outside
        // MainActor so Swift does not assert the UI executor on the audio queue.
        { [self] buffer, when in append(buffer, at: when) }
    }
}

enum SingingRoute {
    static func permitsMonitoring(_ outputs: [AVAudioSession.Port]) -> Bool {
        !outputs.isEmpty && outputs.allSatisfy { [.headphones, .usbAudio, .lineOut, .bluetoothHFP, .bluetoothA2DP].contains($0) }
    }
    static func identity(_ session: AVAudioSession) -> String {
        (session.currentRoute.inputs + session.currentRoute.outputs).map(\.uid).joined(separator: "|")
    }
}
