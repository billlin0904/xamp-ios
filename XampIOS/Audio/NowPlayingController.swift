import MediaPlayer
import SwiftUI

/// Shared by lock-screen, Control Center and headset commands.
enum RemotePlaybackCommand: Sendable {
    case play, pause, toggle, next, previous, stop
    case seek(Double)
}

struct NowPlayingState: Equatable, Sendable {
    let trackID: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let position: Double
    let isPlaying: Bool
    let queueIndex: Int
    let queueCount: Int
}

@MainActor
final class NowPlayingController {
    private(set) var state: NowPlayingState?
    private(set) var information: [String: Any] = [:]
    var onCommand: ((RemotePlaybackCommand) -> Bool)?
    private let isEnabled: Bool
    private var targets: [(MPRemoteCommand, Any)] = []
    private var artworkStyle: ArtworkStyle?
    private var artwork: MPMediaItemArtwork?
    private var artworkImageID: ObjectIdentifier?
    private var artworkTrackID: String?

    /// Tests and previews do not register handlers or take over the system player.
    init(isEnabled: Bool = false) {
        self.isEnabled = isEnabled
        if isEnabled { registerCommands() }
    }

    func update(_ state: NowPlayingState?, artworkStyle: ArtworkStyle? = nil, artworkImage: UIImage? = nil) {
        self.state = state
        guard let state else {
            information = [:]
            artwork = nil
            artworkTrackID = nil
            self.artworkStyle = nil
            artworkImageID = nil
            if isEnabled {
                MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
                setCommandsEnabled(false, canSkip: false)
            }
            return
        }
        information = [
            MPMediaItemPropertyTitle: state.title,
            MPMediaItemPropertyArtist: state.artist,
            MPMediaItemPropertyAlbumTitle: state.album,
            MPMediaItemPropertyPlaybackDuration: state.duration,
            MPNowPlayingInfoPropertyExternalContentIdentifier: state.trackID,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.position,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: false,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: state.queueIndex,
            MPNowPlayingInfoPropertyPlaybackQueueCount: state.queueCount
        ]
        if artworkTrackID != state.trackID || self.artworkStyle != artworkStyle || artworkImageID != artworkImage.map(ObjectIdentifier.init) {
            artworkTrackID = state.trackID
            self.artworkStyle = artworkStyle
            artworkImageID = artworkImage.map(ObjectIdentifier.init)
            let renderer = ImageRenderer(content: ArtworkView(style: artworkStyle ?? .sand)
                .frame(width: 360, height: 360).environment(\.colorScheme, .dark))
            renderer.scale = 2
            if let image = artworkImage ?? renderer.uiImage {
                artwork = MPMediaItemArtwork(boundsSize: image.size, requestHandler: Self.artworkProvider(image))
            } else { artwork = nil }
        }
        if let artwork { information[MPMediaItemPropertyArtwork] = artwork }
        guard isEnabled else { return }
        // iOS extrapolates elapsed time from rate; publish on state changes, not each UI tick.
        MPNowPlayingInfoCenter.default().nowPlayingInfo = information
        setCommandsEnabled(true, canSkip: state.queueCount > 1)
    }

    @discardableResult func perform(_ command: RemotePlaybackCommand) -> Bool {
        guard state != nil else { return false }
        return onCommand?(command) ?? false
    }

    func disconnect() {
        guard isEnabled else { return }
        for (command, target) in targets { command.removeTarget(target) }
        targets.removeAll()
        update(nil)
    }

    private func registerCommands() {
        let center = MPRemoteCommandCenter.shared()
        register(center.playCommand) { _ in .play }
        register(center.pauseCommand) { _ in .pause }
        register(center.togglePlayPauseCommand) { _ in .toggle }
        register(center.nextTrackCommand) { _ in .next }
        register(center.previousTrackCommand) { _ in .previous }
        register(center.stopCommand) { _ in .stop }
        register(center.changePlaybackPositionCommand) { event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent,
                  event.positionTime.isFinite, event.positionTime >= 0 else { return nil }
            return .seek(event.positionTime)
        }
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
        center.changePlaybackRateCommand.isEnabled = false
        setCommandsEnabled(false, canSkip: false)
    }

    private func register(_ command: MPRemoteCommand,
                          request: @escaping @Sendable (MPRemoteCommandEvent) -> RemotePlaybackCommand?) {
        let target = command.addTarget(handler: Self.commandHandler(owner: self, request: request))
        targets.append((command, target))
    }

    // These factories must be nonisolated: MediaPlayer invokes both callbacks on
    // private queues. Creating the closures in this @MainActor class's methods
    // otherwise makes Swift 6 insert an executor assertion at callback entry.
    nonisolated static func artworkProvider(_ image: UIImage) -> @Sendable (CGSize) -> UIImage {
        { _ in image }
    }

    nonisolated private static func commandHandler(owner: NowPlayingController,
        request: @escaping @Sendable (MPRemoteCommandEvent) -> RemotePlaybackCommand?)
        -> @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak owner] event in
            guard let owner else { return .noSuchContent }
            guard let command = request(event) else { return .commandFailed }
            return dispatch(command, to: owner)
        }
    }

    nonisolated static func dispatch(_ command: RemotePlaybackCommand,
                                    to owner: NowPlayingController) -> MPRemoteCommandHandlerStatus {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { owner.perform(command) ? .success : .commandFailed }
        }
        // Accept without blocking MediaPlayer's queue; execute on the same actor as UI controls.
        Task { @MainActor [weak owner] in owner?.perform(command) }
        return .success
    }

    private func setCommandsEnabled(_ enabled: Bool, canSkip: Bool) {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = enabled
        center.pauseCommand.isEnabled = enabled
        center.togglePlayPauseCommand.isEnabled = enabled
        center.stopCommand.isEnabled = enabled
        center.changePlaybackPositionCommand.isEnabled = enabled
        center.nextTrackCommand.isEnabled = enabled && canSkip
        center.previousTrackCommand.isEnabled = enabled && canSkip
    }
}
