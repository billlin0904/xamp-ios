import AVFoundation
import Foundation

/// Two file players share one engine, one render clock and one scheduled start.
/// Rewind/seek schedules both stems from the same frame; volume changes never
/// restart playback. The original C++ transport remains the normal music path.
@MainActor
final class KaraokePlayback {
    let stems: KaraokeStems
    private let engine = AVAudioEngine()
    private let backing = AVAudioPlayerNode()
    private let vocals = AVAudioPlayerNode()
    private let backingFile: AVAudioFile
    private let vocalsFile: AVAudioFile
    private var startFrame: Int64 = 0
    private var pausedPosition = 0.0
    private var generation = 0
    private let manualRendering: Bool
    private let microphoneMixer = AVAudioMixerNode()
    private let monitorMixer = AVAudioMixerNode()
    private var syntheticMicrophone: AVAudioPlayerNode?
    private var syntheticFile: AVAudioFile?
    private var captureWriter: SingingCaptureWriter?
    private var captureContext: SingingContext?
    private var captureHostTime: UInt64?
    private var captureSongStart = 0.0
    private var captureDate = Date()
    var hasCapture: Bool { captureWriter != nil }
    var microphoneLevel: Float { captureWriter?.snapshot().peak ?? 0 }
    var captureFailed: Bool { captureWriter?.snapshot().failed ?? false }
    var capturedDuration: Double { max(0, position - captureSongStart) }
    var monitoring: Bool { get { monitorMixer.outputVolume > 0 } set { monitorMixer.outputVolume = newValue ? 0.7 : 0 } }
    private(set) var isPlaying = false
    private(set) var isFinished = false
    var hasError: Bool { isPlaying && !engine.isRunning }
    var duration: Double { stems.duration }
    var vocalLevel: Float { get { vocals.volume } set { vocals.volume = min(max(newValue.isFinite ? newValue : 1, 0), 1) } }
    var position: Double {
        guard isPlaying, let render = backing.lastRenderTime, let time = backing.playerTime(forNodeTime: render) else { return pausedPosition }
        return min(duration, max(0, Double(startFrame) / 44100 + Double(max(0, time.sampleTime)) / time.sampleRate))
    }

    init(stems: KaraokeStems, vocalLevel: Float, manualRendering: Bool = false,
         singing: SingingContext? = nil, syntheticInput: URL? = nil) throws {
        self.stems = stems
        self.manualRendering = manualRendering
        backingFile = try AVAudioFile(forReading: stems.backing)
        vocalsFile = try AVAudioFile(forReading: stems.vocals)
        guard stems.frames > 0, stems.gain.isFinite, stems.gain > 0, stems.gain <= 1,
              backingFile.length == stems.frames, vocalsFile.length == stems.frames,
              backingFile.processingFormat.sampleRate == 44100, vocalsFile.processingFormat.sampleRate == 44100,
              backingFile.processingFormat.channelCount == 2, vocalsFile.processingFormat.channelCount == 2 else {
            throw KaraokeError.invalidAudio
        }
        engine.attach(backing); engine.attach(vocals)
        let mixer = engine.mainMixerNode
        engine.connect(backing, to: mixer, fromBus: 0, toBus: 0, format: backingFile.processingFormat)
        engine.connect(vocals, to: mixer, fromBus: 0, toBus: 1, format: vocalsFile.processingFormat)
        mixer.outputVolume = stems.gain
        if let singing {
            try FileManager.default.createDirectory(at: singing.workDirectory, withIntermediateDirectories: true)
            captureContext = singing
            engine.attach(microphoneMixer); engine.attach(monitorMixer)
            if let syntheticInput {
                // Developer fixtures exercise the same resampling/tap graph
                // without requesting or recording a person's microphone.
                let node = AVAudioPlayerNode(), file = try AVAudioFile(forReading: syntheticInput)
                syntheticMicrophone = node; syntheticFile = file
                engine.attach(node); engine.connect(node, to: microphoneMixer, format: file.processingFormat)
                node.scheduleFile(file, at: nil)
            } else {
                let input = engine.inputNode, format = engine.inputNode.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else { throw SingingError.inputUnavailable }
                engine.connect(input, to: microphoneMixer, format: format)
            }
            let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
            engine.connect(microphoneMixer, to: monitorMixer, format: format)
            engine.connect(monitorMixer, to: mixer, fromBus: 0, toBus: 2, format: format)
            monitorMixer.outputVolume = 0
            let writer = try SingingCaptureWriter(url: singing.workDirectory.appendingPathComponent("microphone.caf"),
                                                 format: format, maximumDuration: stems.duration)
            captureWriter = writer
            microphoneMixer.installTap(onBus: 0, bufferSize: 1024, format: format, block: writer.makeTap())
        }
        if manualRendering {
            try engine.enableManualRenderingMode(.offline, format: backingFile.processingFormat, maximumFrameCount: 4096)
        }
        self.vocalLevel = vocalLevel
        schedule(frame: 0)
    }

    func play() throws {
        if isPlaying { return }
        if isFinished || pausedPosition >= duration { schedule(frame: 0) }
        try engine.start()
        // Both players use exactly the same host-time start, including resume.
        if hasCapture { captureSongStart = pausedPosition; captureDate = Date() }
        if manualRendering { backing.play(); vocals.play(); syntheticMicrophone?.play() }
        else {
            let when = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.1))
            if hasCapture { captureHostTime = when.hostTime }
            backing.play(at: when); vocals.play(at: when)
            syntheticMicrophone?.play(at: when)
        }
        isPlaying = true
    }
    func pause() {
        pausedPosition = position
        backing.pause(); vocals.pause(); engine.pause()
        isPlaying = false
    }
    func seek(_ seconds: Double) throws {
        guard seconds.isFinite else { throw KaraokeError.invalidAudio }
        let resume = isPlaying
        pause()
        schedule(frame: min(stems.frames, max(0, Int64((min(max(seconds, 0), duration) * 44100).rounded()))))
        if resume, !isFinished { try play() }
    }
    func stop() {
        if let writer = captureWriter { microphoneMixer.removeTap(onBus: 0); _ = writer.close(); captureWriter = nil }
        syntheticMicrophone?.stop()
        generation += 1; backing.stop(); vocals.stop(); engine.stop()
        isPlaying = false; isFinished = false; pausedPosition = 0; startFrame = 0
    }
    /// Remove the tap before closing the file. The caller owns saving this take
    /// and replaces the input-enabled engine with the normal playback graph.
    func finishTake(endingAt savedPosition: Double? = nil) throws -> SingingTake? {
        guard let writer = captureWriter, let context = captureContext else { return nil }
        let end = max(position, savedPosition ?? 0)
        microphoneMixer.removeTap(onBus: 0)
        captureWriter = nil
        let state = writer.close()
        guard !state.failed else { throw SingingError.captureFailed }
        guard state.frames >= 44100, end - captureSongStart >= 1 else { throw SingingError.tooShort }
        let offset: Double
        if let first = state.firstHostTime, let start = captureHostTime {
            offset = first >= start ? AVAudioTime.seconds(forHostTime: first - start) : -AVAudioTime.seconds(forHostTime: start - first)
        } else if manualRendering, let first = state.firstSampleTime { offset = Double(first) / 44100 }
        else { throw SingingError.invalidTiming }
        guard offset.isFinite, abs(offset) < 2 else { throw SingingError.invalidTiming }
        // A tap may hold a final partial buffer on removal. End the saved take
        // at the last captured microphone frame, never invent a silent tail.
        let capturedEnd = Double(state.frames) / 44100 + offset
        let savedDuration = min(end - captureSongStart, duration - captureSongStart, capturedEnd)
        guard savedDuration >= 1 else { throw SingingError.tooShort }
        return SingingTake(id: UUID(), title: context.title, artist: context.artist, date: captureDate,
            stems: stems, microphone: context.workDirectory.appendingPathComponent("microphone.caf"),
            microphoneOffset: offset, songStart: captureSongStart, duration: savedDuration,
            originalVocalLevel: vocalLevel)
    }
    /// Uses the exact playback graph for offline rendering and numeric verification.
    func renderOffline(frames: AVAudioFrameCount) throws -> AVAudioPCMBuffer {
        guard manualRendering, frames > 0, frames <= 4096 else { throw KaraokeError.invalidAudio }
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: frames)!
        for _ in 0..<100 {
            let status = try engine.renderOffline(frames, to: buffer)
            if status == .success { return buffer }
            if status == .error { break }
        }
        throw KaraokeError.invalidAudio
    }
    private func schedule(frame: Int64) {
        generation += 1
        backing.stop(); vocals.stop()
        startFrame = frame; pausedPosition = Double(frame) / 44100
        isFinished = frame == stems.frames
        guard !isFinished else { return }
        let count = AVAudioFrameCount(stems.frames - frame), token = generation
        vocals.scheduleSegment(vocalsFile, startingFrame: frame, frameCount: count, at: nil)
        backing.scheduleSegment(backingFile, startingFrame: frame, frameCount: count, at: nil,
                                completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                self.pausedPosition = self.duration
                self.isPlaying = false; self.isFinished = true
                self.vocals.pause(); self.engine.pause()
            }
        }
    }
}
