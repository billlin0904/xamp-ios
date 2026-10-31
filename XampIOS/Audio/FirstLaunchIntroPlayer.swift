import AVFoundation
import Observation

/// A one-time brand welcome, separate from music playback and DoP. The bundled
/// clip itself is only ten seconds; a timer also bounds playback and any skip,
/// app deactivation, interruption, or music start stops it immediately.
@MainActor @Observable
final class FirstLaunchIntroPlayer: NSObject, AVAudioPlayerDelegate {
    static let playedKey = "hasPlayedXAMPWelcomeV1"
    private(set) var isPlaying = false
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clipURL: URL?
    @ObservationIgnored private let volume: Float
    @ObservationIgnored private let maximumDuration: Duration
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var deadline: Task<Void, Never>?

    init(defaults: UserDefaults = .standard,
         clipURL: URL? = Bundle.main.url(forResource: "xamp", withExtension: "mp3"),
         volume: Float = 0.35, maximumDuration: Duration = .seconds(10)) {
        self.defaults = defaults
        self.clipURL = clipURL
        self.volume = volume
        self.maximumDuration = maximumDuration
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption),
            name: AVAudioSession.interruptionNotification, object: nil)
    }

    func playIfNeeded(enabled: Bool = true) {
        guard enabled, !isPlaying, !defaults.bool(forKey: Self.playedKey), let clipURL else { return }
        do {
            let candidate = try AVAudioPlayer(contentsOf: clipURL)
            candidate.delegate = self
            candidate.volume = volume
            candidate.numberOfLoops = 0
            candidate.currentTime = 0
            let session = AVAudioSession.sharedInstance()
            // Ambient respects the silent switch and mixes with existing audio.
            // Never change the user's hardware volume or enable DoP for a sting.
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            candidate.prepareToPlay()
            guard candidate.play() else { return }
            defaults.set(true, forKey: Self.playedKey)
            player = candidate
            isPlaying = true
            deadline = Task { [weak self, maximumDuration] in
                do { try await Task.sleep(for: maximumDuration) } catch { return }
                self?.stop()
            }
        } catch {
            // A brand sound must never prevent entry into the music library.
            stop()
        }
    }

    func stop() {
        deadline?.cancel()
        deadline = nil
        player?.stop()
        player = nil
        isPlaying = false
        // AVAudioSession is shared with music playback. Do not deactivate it.
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in self?.stop() }
    }

    @objc nonisolated private func interruption(_ note: Notification) {
        guard (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor [weak self] in self?.stop() }
    }
}
