import AVFoundation
import Observation
import UIKit
import XampCore

@MainActor @Observable
final class LocalAudioPlayer: NSObject {
    private(set) var isPlaying = false
    private(set) var position: Double = 0 { didSet { positionSampleUptime = ProcessInfo.processInfo.systemUptime } }
    @ObservationIgnored private(set) var positionSampleUptime = ProcessInfo.processInfo.systemUptime
    private(set) var duration: Double = 0
    private(set) var outputName = "尚未開始播放"
    private(set) var activeOutputMode = AudioOutputMode.pcm
    private(set) var isRecording = false
    private(set) var recordingDuration = 0.0
    private(set) var microphoneLevel: Float = 0
    private(set) var isMonitoring = false
    var canMonitor: Bool { SingingRoute.permitsMonitoring(AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType)) }
    var signalPath: String {
        guard loadedURL != nil else { return "尚未開始播放" }
        if karaokePlayer != nil { return "卡拉 OK · PCM 44.1 kHz → 混音 → \(ResamplingSettings.rateTitle(outputSampleRate))" }
        return activeResampling.path(source: sourceSampleRate, output: outputSampleRate, mode: activeOutputMode)
    }
    private(set) var sourceSampleRate: Double = 0
    private(set) var outputSampleRate: Double = 0
    private(set) var activeResampling = ResamplingSettings()
    private(set) var activeDoPFormat: DoPFormat?
    private(set) var sampleRateNote: String?
    @ObservationIgnored private let player = XAMPCorePlayer()
    @ObservationIgnored private var karaokePlayer: KaraokePlayback?
    var isKaraokeActive: Bool { karaokePlayer != nil }
    private var backendPosition: Double { karaokePlayer?.position ?? player.position }
    private var backendFinished: Bool { karaokePlayer?.isFinished ?? player.isFinished }
    private var backendPlaying: Bool { karaokePlayer?.isPlaying ?? player.isPlaying }
    private var backendError: Bool { karaokePlayer?.hasError ?? player.hasError }
    @ObservationIgnored private let forcedOutputMode: AudioOutputMode?
    @ObservationIgnored private var loadedURL: URL?
    @ObservationIgnored private var configuredRate: Double = 0
    @ObservationIgnored private var configuredRoute = ""
    @ObservationIgnored private var captureRoute = ""
    @ObservationIgnored private var previousIOBufferDuration: TimeInterval?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored var onError: ((String) -> Void)?
    @ObservationIgnored var onRecordedTake: ((SingingTake) -> Void)?
    @ObservationIgnored var onRecordingError: ((String) -> Void)?

    init(outputMode: AudioOutputMode? = nil) {
        self.forcedOutputMode = outputMode
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mediaReset), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    func load(_ url: URL, karaoke: KaraokeStems? = nil, vocalLevel: Float = 0.2) throws {
        stop()
        let session = AVAudioSession.sharedInstance()
        activeOutputMode = karaoke == nil ? (forcedOutputMode ?? AudioOutputMode.preferred) : .pcm
        activeResampling = karaoke == nil ? .preferred : ResamplingSettings()
        sourceSampleRate = karaoke == nil ? ((try? CoreAudioMetadata.read(url).sampleRate) ?? 48000) : 44100
        try session.setCategory(.playback, mode: .default)
        let rate: Double
        if activeOutputMode.isDoP {
            let format = try DoPFormat.inspect(url, mode: activeOutputMode)
            activeDoPFormat = format
            sourceSampleRate = format.sourceRate
            // Preferences are hints. Activate first, then inspect the actual
            // route and rate; never resample the DoP carrier to a fallback rate.
            try session.setActive(false)
            try session.setPreferredSampleRate(format.carrierRate)
            try session.setActive(true)
            if session.outputNumberOfChannels != 2 { try session.setPreferredOutputNumberOfChannels(2) }
            try validateDoPRoute()
            rate = session.sampleRate
            if activeOutputMode == .dsd128DirectDoP { try player.loadDSD128(url: url) }
            else { try player.loadDoP(url: url, resampler: activeResampling.coreOptions) }
        } else {
            // Preferences are requests. Decode directly to the negotiated route
            // rate, so the system never silently converts our already-converted PCM.
            try session.setActive(false)
            try session.setPreferredSampleRate(activeResampling.targetRate(sourceRate: sourceSampleRate, mode: .pcm))
            try session.setActive(true)
            rate = session.sampleRate
            if let karaoke { karaokePlayer = try KaraokePlayback(stems: karaoke, vocalLevel: vocalLevel) }
            else { try player.load(url: url, sampleRate: rate, resampler: activeResampling.coreOptions) }
        }
        loadedURL = url
        configuredRate = rate
        updateSampleRate(rate)
        configuredRoute = session.currentRoute.outputs.map(\.uid).joined(separator: "|")
        duration = karaokePlayer?.duration ?? player.duration
        updateOutputName()
        onStateChange?()
    }

    func play() throws {
        guard loadedURL != nil else { throw CocoaError(.fileNoSuchFile) }
        try AVAudioSession.sharedInstance().setActive(true)
        if activeOutputMode.isDoP { try validateDoPRoute() }
        try reconfigureOutputIfNeeded()
        if let karaokePlayer { try karaokePlayer.play() } else { try player.play() }
        isPlaying = backendPlaying
        position = backendPosition
        onStateChange?()
        startTicker()
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard let self else { return }
                self.position = self.backendPosition
                if self.isRecording {
                    self.microphoneLevel = self.karaokePlayer?.microphoneLevel ?? 0
                    self.recordingDuration = self.karaokePlayer?.capturedDuration ?? 0
                    if self.karaokePlayer?.captureFailed == true { self.pause(); return }
                }
                if self.backendError {
                    self.pause()
                    self.onError?(self.activeOutputMode.isDoP ? "DoP 已停止：輸出裝置／音量改變，或 DSD 轉換緩衝不足。請確認 USB DAC 與系統音量，再重新選取歌曲。" : "無法繼續解碼這個音樂檔案，請重新選取歌曲。")
                    return
                }
                if self.backendFinished {
                    self.pause()
                    self.onFinish?()
                    return
                }
                if self.isPlaying != self.backendPlaying {
                    self.isPlaying = self.backendPlaying
                    self.onStateChange?()
                }
            }
        }
    }

    func pause() {
        if isRecording { finishSinging(restorePlayback: true) }
        if let karaokePlayer { karaokePlayer.pause() } else { player.pause() }
        position = backendPosition
        isPlaying = false
        ticker?.cancel()
        ticker = nil
        onStateChange?()
    }

    func seek(_ value: Double) {
        guard loadedURL != nil else { return }
        if isRecording { pause() }
        let bounded = min(max(value.isFinite ? value : 0, 0), duration)
        do {
            if let karaokePlayer { try karaokePlayer.seek(bounded) } else { try player.seek(to: bounded) }
            position = backendPosition
            onStateChange?()
        } catch {
            pause()
            onError?("無法跳到指定位置：\(error.localizedDescription)")
        }
    }

    func stop() {
        if isRecording { finishSinging(restorePlayback: false) }
        ticker?.cancel()
        ticker = nil
        player.stop()
        karaokePlayer?.stop(); karaokePlayer = nil
        loadedURL = nil
        configuredRate = 0
        sourceSampleRate = 0; outputSampleRate = 0; sampleRateNote = nil
        activeDoPFormat = nil
        configuredRoute = ""
        position = 0
        duration = 0
        isPlaying = false
        onStateChange?()
    }

    func setVocalLevel(_ level: Float) { karaokePlayer?.vocalLevel = level }

    func startSinging(_ context: SingingContext) throws {
        guard !isRecording, let current = karaokePlayer else { throw SingingError.inputUnavailable }
        let stems = current.stems, level = current.vocalLevel
        let saved = current.position >= current.duration - 0.1 ? 0 : current.position
        pause(); current.stop()
        do {
            let session = AVAudioSession.sharedInstance()
            previousIOBufferDuration = session.preferredIOBufferDuration
            try session.setActive(false)
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try session.setPreferredSampleRate(44100)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            guard session.isInputAvailable else { throw SingingError.inputUnavailable }
            let replacement = try KaraokePlayback(stems: stems, vocalLevel: level, singing: context)
            karaokePlayer = replacement
            try replacement.seek(saved)
            configuredRate = session.sampleRate; updateSampleRate(configuredRate)
            captureRoute = SingingRoute.identity(session)
            configuredRoute = session.currentRoute.outputs.map(\.uid).joined(separator: "|")
            try replacement.play()
            isRecording = true; isMonitoring = false; recordingDuration = 0; microphoneLevel = 0
            isPlaying = true; position = saved
            updateOutputName(); startTicker(); onStateChange?()
        } catch {
            karaokePlayer?.stop()
            restoreIOPreference()
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            karaokePlayer = try? KaraokePlayback(stems: stems, vocalLevel: level)
            try? karaokePlayer?.seek(saved)
            position = saved; isPlaying = false
            throw error
        }
    }

    func setMonitoring(_ enabled: Bool) {
        isMonitoring = isRecording && enabled && canMonitor
        karaokePlayer?.monitoring = isMonitoring
    }

    private func finishSinging(restorePlayback: Bool) {
        guard isRecording, let current = karaokePlayer else { return }
        isRecording = false; isMonitoring = false; microphoneLevel = 0
        let saved = max(position, current.position), stems = current.stems, level = current.vocalLevel
        let result = Result { try current.finishTake(endingAt: saved) }
        current.stop(); karaokePlayer = nil
        restoreIOPreference()
        // Stop the input-enabled graph even after a write error, so the mic is
        // never left open by pause, a route change, lock, or changing songs.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        if restorePlayback {
            do {
                let replacement = try KaraokePlayback(stems: stems, vocalLevel: level)
                karaokePlayer = replacement; try replacement.seek(saved)
            } catch { onRecordingError?("錄音已結束，請重新選取歌曲播放。") }
        }
        position = saved; isPlaying = false
        switch result {
        case .success(let take): if let take { onRecordedTake?(take) }
        case .failure(let error): onRecordingError?(error.localizedDescription)
        }
    }
    private func restoreIOPreference() {
        if let previousIOBufferDuration { try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(previousIOBufferDuration) }
        previousIOBufferDuration = nil
    }

    private func updateSampleRate(_ rate: Double) {
        outputSampleRate = rate
        let requested = activeResampling.targetRate(sourceRate: sourceSampleRate, mode: activeOutputMode)
        sampleRateNote = activeOutputMode == .pcm && abs(requested - rate) > 1
            ? "裝置實際輸出 \(ResamplingSettings.rateTitle(rate))；要求 \(ResamplingSettings.rateTitle(requested))。" : nil
    }

    private func updateOutputName() {
        outputName = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName).joined(separator: "、")
    }

    private func validateDoPRoute() throws {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        let requirements = DoPRouteRequirements(
            confirmed: UserDefaults.standard.bool(forKey: AudioOutputMode.confirmationKey) &&
                (activeOutputMode != .dsd128DirectDoP || UserDefaults.standard.bool(forKey: AudioOutputMode.dsd128ConfirmationKey)),
            isWired: outputs.count == 1 && outputs.first.map { [.usbAudio, .headphones, .lineOut].contains($0.portType) } == true,
            channels: session.outputNumberOfChannels,
            sampleRate: session.sampleRate, volume: session.outputVolume,
            requiredSampleRate: activeDoPFormat?.carrierRate ?? 176_400,
            modeLabel: activeOutputMode == .dsd128DirectDoP ? "DSD128" : "DSD64")
        if let message = requirements.failure {
            throw NSError(domain: "XAMP.DoP", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    private func reconfigureOutputIfNeeded() throws {
        let rate = AVAudioSession.sharedInstance().sampleRate
        if let current = karaokePlayer {
            guard abs(rate - configuredRate) > 1 || current.hasError else { return }
            let saved = current.hasError ? position : current.position
            let level = current.vocalLevel, resume = current.isPlaying
            current.stop()
            let replacement = try KaraokePlayback(stems: current.stems, vocalLevel: level)
            karaokePlayer = replacement
            try replacement.seek(saved)
            if resume { try replacement.play() }
            configuredRate = rate; updateSampleRate(rate); position = saved; isPlaying = replacement.isPlaying
            return
        }
        if activeOutputMode.isDoP {
            try validateDoPRoute()
            return
        }
        guard let url = loadedURL, abs(rate - configuredRate) > 1 else { return }
        let savedPosition = player.position
        player.pause()
        isPlaying = false
        do {
            try player.load(url: url, sampleRate: rate, resampler: activeResampling.coreOptions)
            try player.seek(to: savedPosition)
            configuredRate = rate
            updateSampleRate(rate)
            position = player.position
        } catch {
            stop()
            throw error
        }
    }

    @objc nonisolated private func interruption(_ note: Notification) {
        guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              type == AVAudioSession.InterruptionType.began.rawValue else { return }
        // Resume explicitly after calls/Siri, preserving the previous behavior.
        Task { @MainActor [weak self] in self?.pause() }
    }

    @objc nonisolated private func routeChanged(_ note: Notification) {
        let unplugged = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.updateOutputName()
            if self.isRecording {
                let session = AVAudioSession.sharedInstance()
                if SingingRoute.identity(session) != self.captureRoute || abs(session.sampleRate - self.configuredRate) > 1 { self.pause() }
                return
            }
            if self.loadedURL != nil && self.activeOutputMode.isDoP {
                // Notifications raised while configuring the session may reach
                // this MainActor task after load() returns. Native observers
                // latch changes occurring while DoP is loaded; an earlier,
                // queued event must not invalidate an unchanged new output.
                let session = AVAudioSession.sharedInstance()
                let route = session.currentRoute.outputs.map(\.uid).joined(separator: "|")
                if !self.player.hasError && route == self.configuredRoute &&
                    session.sampleRate == self.configuredRate && session.outputVolume == 1 {
                    self.onStateChange?()
                    return
                }
                self.pause()
                self.onError?("音訊裝置已變更，DoP 播放已停止。請確認 USB DAC 後重新選取歌曲。")
                return
            }
            if unplugged { self.pause(); return }
            let resume = self.isPlaying
            do {
                try self.reconfigureOutputIfNeeded()
                if resume, !self.backendPlaying { try self.play() }
                else { self.onStateChange?() }
            } catch { self.onError?("切換音訊輸出失敗：\(error.localizedDescription)") }
        }
    }

    @objc nonisolated private func mediaReset(_ note: Notification) {
        Task { @MainActor [weak self] in
            self?.stop()
            self?.onError?("音訊服務已重設，請重新點選歌曲播放。")
        }
    }
    @objc nonisolated private func enteredBackground(_ note: Notification) {
        Task { @MainActor [weak self] in if self?.isRecording == true { self?.pause() } }
    }
}
