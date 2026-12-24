import AppKit
import MediaPlayer

/// Now Playing (Control Centre, the menu bar's media controls) and the keyboard's media keys.
@MainActor
final class NowPlaying {
    struct Handlers {
        var play: () -> Void
        var pause: () -> Void
        var toggle: () -> Void
        var next: () -> Void
        var previous: () -> Void
    }

    private var handlers: Handlers?
    /// Off in unit tests, which must not show up in the Mac's own media controls.
    var isEnabled = true

    func install(_ handlers: Handlers) {
        self.handlers = handlers
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in self?.run { $0.play() } ?? .commandFailed }
        center.pauseCommand.addTarget { [weak self] _ in self?.run { $0.pause() } ?? .commandFailed }
        center.stopCommand.addTarget { [weak self] _ in self?.run { $0.pause() } ?? .commandFailed }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.run { $0.toggle() } ?? .commandFailed }
        center.nextTrackCommand.addTarget { [weak self] _ in self?.run { $0.next() } ?? .commandFailed }
        center.previousTrackCommand.addTarget { [weak self] _ in self?.run { $0.previous() } ?? .commandFailed }
        for command in [center.seekForwardCommand, center.seekBackwardCommand, center.changePlaybackPositionCommand,
                        center.skipForwardCommand, center.skipBackwardCommand] as [MPRemoteCommand] {
            command.isEnabled = false
        }
    }

    private nonisolated func run(_ body: @escaping @MainActor (Handlers) -> Void) -> MPRemoteCommandHandlerStatus {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { [weak self] in
                if let handlers = self?.handlers { body(handlers) }
            }
        }
        return .success
    }

    /// Called whenever the mix or the play state changes.
    func update(mixName: String, playing: Bool, hasPlayed: Bool) {
        guard isEnabled else { return }
        let center = MPNowPlayingInfoCenter.default()
        guard hasPlayed else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: mixName,
            MPMediaItemPropertyArtist: "Murmura",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        center.playbackState = playing ? .playing : .paused
    }
}
