import AVFoundation
import MediaPlayer
import SoulbeetCore
import UIKit

enum InterruptionAction { case pause, resume, nothing }

func interruptionAction(_ info: [AnyHashable: Any], wasPlaying: Bool) -> InterruptionAction {
    let type = (info[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
    switch type {
    case .began: return .pause
    case .ended:
        let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        return wasPlaying && options.contains(.shouldResume) ? .resume : .nothing
    default: return .nothing
    }
}

/// Headphones that go away must not turn the speaker on.
func pausesForRouteChange(_ info: [AnyHashable: Any]) -> Bool {
    (info[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
}

func nowPlayingInfo(_ song: FfiTrack, duration: Double, position: Double, isPlaying: Bool) -> [String: Any] {
    [
        MPMediaItemPropertyTitle: song.title,
        MPMediaItemPropertyArtist: song.artistName,
        MPMediaItemPropertyAlbumTitle: song.albumName,
        MPMediaItemPropertyPlaybackDuration: duration,
        MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
        MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
    ]
}

/// iOS calls this closure on its own thread, so it must not belong to the main actor.
func lockScreenArtwork(_ image: UIImage) -> MPMediaItemArtwork {
    MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
}

/// The lock screen, Control Center, headphones and calls.
@MainActor
final class SystemControls {
    private let player: PlayerService
    private let artwork: ArtworkStore
    private var cover: (id: String, image: MPMediaItemArtwork)?
    private var wasPlaying = false
    private var notifications: [any NSObjectProtocol] = []

    init(player: PlayerService, artwork: ArtworkStore) {
        self.player = player
        self.artwork = artwork
        player.observe { [weak self] change in
            switch change {
            case .song, .state, .seeked: self?.update()
            case .moved, .queue: break
            }
        }
        addCommands()
        on(AVAudioSession.interruptionNotification) { $0.interrupted($1) }
        on(AVAudioSession.routeChangeNotification) { if pausesForRouteChange($1), !$0.player.isElsewhere { $0.player.pause() } }
    }

    func interrupted(_ info: [AnyHashable: Any]) {
        // A call does not need the speaker.
        if player.isElsewhere { return wasPlaying = false }
        switch interruptionAction(info, wasPlaying: wasPlaying) {
        case .pause:
            // The player itself can notice the call first.
            wasPlaying = player.isActive || player.wasStoppedBySystem
            player.pause()
        case .resume:
            wasPlaying = false
            player.resume()
        case .nothing:
            wasPlaying = false
        }
    }

    // MARK: -

    private func update() {
        let center = MPNowPlayingInfoCenter.default()
        guard let song = player.currentSong else { return center.nowPlayingInfo = nil }
        var info = nowPlayingInfo(
            song, duration: player.duration, position: player.position, isPlaying: player.state == .playing)
        if let cover, cover.id == song.coverArtId { info[MPMediaItemPropertyArtwork] = cover.image }
        center.nowPlayingInfo = info
        guard let id = song.coverArtId, cover?.id != id else { return }
        Task {
            guard let image = await artwork.image(id: id, points: 600, scale: 1), player.currentSong?.coverArtId == id,
                cover?.id != id
            else { return }
            cover = (id, lockScreenArtwork(image))
            update()
        }
    }

    private func addCommands() {
        let commands = MPRemoteCommandCenter.shared()
        func add(_ command: MPRemoteCommand, _ action: @escaping @MainActor @Sendable (PlayerService) -> Void) {
            command.isEnabled = true
            command.addTarget { @Sendable [weak player] _ in
                DispatchQueue.main.async { if let player { action(player) } }
                return .success
            }
        }
        add(commands.playCommand) { $0.resume() }
        add(commands.pauseCommand) { $0.pause() }
        add(commands.togglePlayPauseCommand) { $0.togglePlay() }
        add(commands.nextTrackCommand) { $0.next() }
        add(commands.previousTrackCommand) { $0.previous() }
        commands.changePlaybackPositionCommand.isEnabled = true
        commands.changePlaybackPositionCommand.addTarget { @Sendable [weak player] event in
            guard let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else {
                return .commandFailed
            }
            DispatchQueue.main.async { player?.seek(to: seconds) }
            return .success
        }
        for command in [
            commands.stopCommand, commands.skipForwardCommand, commands.skipBackwardCommand, commands.seekForwardCommand,
            commands.seekBackwardCommand, commands.changePlaybackRateCommand, commands.changeRepeatModeCommand,
            commands.changeShuffleModeCommand, commands.ratingCommand, commands.likeCommand, commands.dislikeCommand,
            commands.bookmarkCommand,
        ] { command.isEnabled = false }
    }

    private func on(_ name: Notification.Name, _ action: @escaping @MainActor (SystemControls, [AnyHashable: Any]) -> Void) {
        notifications.append(
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                nonisolated(unsafe) let info = note.userInfo ?? [:]
                MainActor.assumeIsolated { if let self { action(self, info) } }
            })
    }
}
