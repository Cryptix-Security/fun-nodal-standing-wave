import MediaPlayer

/// Puts Nodal Glass on the lock screen and in Control Center, with a working play and pause button,
/// so the sound can be stopped without unlocking the phone.
@MainActor
final class NowPlaying {
    private var registered = false

    func register(play: @escaping () -> Void, pause: @escaping () -> Void, toggle: @escaping () -> Void) {
        guard !registered else { return }
        registered = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { _ in play(); return .success }
        center.pauseCommand.addTarget { _ in pause(); return .success }
        center.togglePlayPauseCommand.addTarget { _ in toggle(); return .success }
        for command in [center.nextTrackCommand, center.previousTrackCommand, center.skipForwardCommand,
                        center.skipBackwardCommand, center.changePlaybackPositionCommand] {
            command.isEnabled = false
        }
    }

    func update(playing: Bool, subtitle: String) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Nodal Glass",
            MPMediaItemPropertyArtist: subtitle,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }
}
