import AVFoundation
import Observation
import XampCore

@MainActor @Observable
final class LocalAudioPlayer: NSObject {
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var outputName = "尚未開始播放"
    @ObservationIgnored private let player = XAMPCorePlayer()
    @ObservationIgnored private var loadedURL: URL?
    @ObservationIgnored private var configuredRate: Double = 0
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored var onError: ((String) -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mediaReset), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }

    func load(_ url: URL) throws {
        stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        // This is a preference, not a claim of bit-perfect or native-rate output.
        if let metadata = try? CoreAudioMetadata.read(url), metadata.sampleRate > 0 {
            try? session.setPreferredSampleRate(metadata.sampleRate)
        }
        try session.setActive(true)
        let rate = session.sampleRate
        try player.load(url: url, sampleRate: rate)
        loadedURL = url
        configuredRate = rate
        duration = player.duration
        updateOutputName()
        onStateChange?()
    }

    func play() throws {
        guard loadedURL != nil else { throw CocoaError(.fileNoSuchFile) }
        try AVAudioSession.sharedInstance().setActive(true)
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
                    self.onError?("無法繼續解碼這個音樂檔案，請重新選取歌曲。")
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
        position = 0
        duration = 0
        isPlaying = false
        onStateChange?()
    }

    private func updateOutputName() {
        outputName = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName).joined(separator: "、")
    }

    private func reconfigureOutputIfNeeded() throws {
        let rate = AVAudioSession.sharedInstance().sampleRate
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
