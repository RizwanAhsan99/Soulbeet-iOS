import AVFoundation
import MediaPlayer
import SoulbeetCore
import Testing
import UIKit

@testable import Soulbeet

struct SystemControlsTests {
    private func interruption(_ type: AVAudioSession.InterruptionType, resume: Bool? = nil) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [AVAudioSessionInterruptionTypeKey: type.rawValue]
        if let resume {
            info[AVAudioSessionInterruptionOptionKey] =
                resume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : UInt(0)
        }
        return info
    }

    @Test func aCallPauses() {
        #expect(interruptionAction(interruption(.began), wasPlaying: true) == .pause)
    }

    @Test func itsEndResumesOnlyWhatPlayedAndOnlyIfAllowed() {
        #expect(interruptionAction(interruption(.ended, resume: true), wasPlaying: true) == .resume)
        #expect(interruptionAction(interruption(.ended, resume: true), wasPlaying: false) == .nothing)
        #expect(interruptionAction(interruption(.ended, resume: false), wasPlaying: true) == .nothing)
        #expect(interruptionAction(interruption(.ended), wasPlaying: true) == .nothing)
        #expect(interruptionAction([:], wasPlaying: true) == .nothing)
    }

    @Test func onlyLosingTheHeadphonesPauses() {
        func info(_ reason: AVAudioSession.RouteChangeReason) -> [AnyHashable: Any] {
            [AVAudioSessionRouteChangeReasonKey: reason.rawValue]
        }
        #expect(pausesForRouteChange(info(.oldDeviceUnavailable)))
        #expect(!pausesForRouteChange(info(.newDeviceAvailable)) && !pausesForRouteChange(info(.categoryChange)))
        #expect(!pausesForRouteChange([:]))
    }

    @Test func tellsIOSWhatPlays() {
        let info = nowPlayingInfo(.fake("a"), duration: 200, position: 42, isPlaying: true)
        #expect(info[MPMediaItemPropertyTitle] as? String == "Song a")
        #expect(info[MPMediaItemPropertyArtist] as? String == "Artist")
        #expect(info[MPMediaItemPropertyAlbumTitle] as? String == "Album")
        #expect(info[MPMediaItemPropertyPlaybackDuration] as? Double == 200)
        #expect(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double == 42)
        #expect(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1)
        let waiting = nowPlayingInfo(.fake("a"), duration: 200, position: 42, isPlaying: false)
        #expect(waiting[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0)
    }

    /// iOS asks for it on its own thread. Tied to the main actor, this would crash.
    @Test func artworkWorksOnAnyThread() async {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        let artwork = await MainActor.run { UncheckedArtwork(value: lockScreenArtwork(image)) }
        let size = await Task.detached { artwork.value.image(at: CGSize(width: 10, height: 10))?.size }.value
        #expect(size == CGSize(width: 10, height: 10))
    }

    @MainActor @Test func resumesAfterACallThatStoppedThePlayerFirst() async throws {
        let bench = try await PlayerBench()
        let controls = SystemControls(player: bench.player, artwork: ArtworkStore { nil })
        await bench.player.play(bench.songs, at: 0, shuffled: false)
        bench.engine.onEvent?(.paused)
        #expect(bench.player.state == .paused)
        controls.interrupted(interruption(.began))
        controls.interrupted(interruption(.ended, resume: true))
        #expect(bench.player.state == .playing)
    }

    @MainActor @Test func staysPausedAfterACallWhenItWasPausedBefore() async throws {
        let bench = try await PlayerBench()
        let controls = SystemControls(player: bench.player, artwork: ArtworkStore { nil })
        await bench.player.play(bench.songs, at: 0, shuffled: false)
        bench.player.togglePlay()
        controls.interrupted(interruption(.began))
        controls.interrupted(interruption(.ended, resume: true))
        #expect(bench.player.state == .paused)
    }
}

private struct UncheckedArtwork: @unchecked Sendable { let value: MPMediaItemArtwork }
