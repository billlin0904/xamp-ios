import AVFoundation
import Observation
import XampCore

@MainActor @Observable
final class LocalAudioPlayer: NSObject {
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var outputName = "尚未開始播放"
    private(set) var activeOutputMode = AudioOutputMode.pcm
    var signalPath: String {
        guard loadedURL != nil else { return "尚未開始播放" }
        return activeOutputMode == .dsd64DoP ? "PCM → DSD64 · 2.8224 MHz · DoP 176.4 kHz" : "PCM"
    }
    @ObservationIgnored private let player = XAMPCorePlayer()
    @ObservationIgnored private let forcedOutputMode: AudioOutputMode?
    @ObservationIgnored private var loadedURL: URL?
    @ObservationIgnored private var configuredRate: Double = 0
    @ObservationIgnored private var configuredRoute = ""
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored var onError: ((String) -> Void)?

    init(outputMode: AudioOutputMode? = nil) {
        self.forcedOutputMode = outputMode
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mediaReset), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }

    func load(_ url: URL) throws {
        stop()
        let session = AVAudioSession.sharedInstance()
        activeOutputMode = forcedOutputMode ?? AudioOutputMode.preferred
        try session.setCategory(.playback, mode: .default)
        let rate: Double
        if activeOutputMode == .dsd64DoP {
            // Preferences are hints. Activate first, then inspect the actual
            // route and rate; never resample the DoP carrier to a fallback rate.
            try session.setActive(false)
            try session.setPreferredSampleRate(176_400)
            try session.setActive(true)
            if session.outputNumberOfChannels != 2 { try session.setPreferredOutputNumberOfChannels(2) }
            try validateDoPRoute()
            rate = session.sampleRate
            try player.loadDoP(url: url)
        } else {
            if let metadata = try? CoreAudioMetadata.read(url), metadata.sampleRate > 0 {
                try? session.setPreferredSampleRate(metadata.sampleRate)
            }
            try session.setActive(true)
            rate = session.sampleRate
            try player.load(url: url, sampleRate: rate)
        }
        loadedURL = url
        configuredRate = rate
        configuredRoute = session.currentRoute.outputs.map(\.uid).joined(separator: "|")
        duration = player.duration
        updateOutputName()
        onStateChange?()
    }

    func play() throws {
        guard loadedURL != nil else { throw CocoaError(.fileNoSuchFile) }
        try AVAudioSession.sharedInstance().setActive(true)
        if activeOutputMode == .dsd64DoP { try validateDoPRoute() }
        try reconfigureOutputIfNeeded()
        try player.play()
        isPlaying = player.isPlaying
        position = player.position
        onStateChange?()
        startTicker()
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard let self else { return }
                self.position = self.player.position
                if self.player.hasError {
                    self.pause()
                    self.onError?(self.activeOutputMode == .dsd64DoP ? "DoP 已停止：輸出裝置／音量改變，或 DSD 轉換緩衝不足。請確認 USB DAC 與系統音量，再重新選取歌曲。" : "無法繼續解碼這個音樂檔案，請重新選取歌曲。")
                    return
                }
                if self.player.isFinished {
                    self.pause()
                    self.onFinish?()
                    return
                }
                if self.isPlaying != self.player.isPlaying {
                    self.isPlaying = self.player.isPlaying
                    self.onStateChange?()
                }
            }
        }
    }

    func pause() {
        player.pause()
        position = player.position
        isPlaying = false
        ticker?.cancel()
        ticker = nil
        onStateChange?()
    }

    func seek(_ value: Double) {
        guard loadedURL != nil else { return }
        let bounded = min(max(value.isFinite ? value : 0, 0), duration)
        do {
            try player.seek(to: bounded)
            position = player.position
            onStateChange?()
        } catch {
            pause()
            onError?("無法跳到指定位置：\(error.localizedDescription)")
        }
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        player.stop()
        loadedURL = nil
        configuredRate = 0
        configuredRoute = ""
        position = 0
        duration = 0
        isPlaying = false
        onStateChange?()
    }

    private func updateOutputName() {
        outputName = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName).joined(separator: "、")
    }

    private func validateDoPRoute() throws {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        let requirements = DoPRouteRequirements(
            confirmed: UserDefaults.standard.bool(forKey: AudioOutputMode.confirmationKey),
            isWired: outputs.count == 1 && outputs.first.map { [.usbAudio, .headphones, .lineOut].contains($0.portType) } == true,
            channels: session.outputNumberOfChannels,
            sampleRate: session.sampleRate, volume: session.outputVolume)
        if let message = requirements.failure {
            throw NSError(domain: "XAMP.DoP", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    private func reconfigureOutputIfNeeded() throws {
        let rate = AVAudioSession.sharedInstance().sampleRate
        if activeOutputMode == .dsd64DoP {
            try validateDoPRoute()
            return
        }
        guard let url = loadedURL, abs(rate - configuredRate) > 1 else { return }
        let savedPosition = player.position
        player.pause()
        isPlaying = false
        do {
            try player.load(url: url, sampleRate: rate)
            try player.seek(to: savedPosition)
            configuredRate = rate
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
            if self.loadedURL != nil && self.activeOutputMode == .dsd64DoP {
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
                if resume, !self.player.isPlaying { try self.play() }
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
}
