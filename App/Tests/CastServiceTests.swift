import AVFoundation
import Foundation
import Network
import SoulbeetCore
import Testing

@testable import Soulbeet

extension CastSpeaker {
    static func fake(_ name: String) -> CastSpeaker {
        CastSpeaker(
            record: ["id": name, "fn": name, "md": "Google Nest Mini"],
            endpoint: .service(name: name, type: "_googlecast._tcp", domain: "local.", interface: nil))!
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
final class CastServiceTests {
    private let bench: PlayerBench
    private let cast: CastService
    private var channels: [FakeCastChannel] = []
    private let kitchen = CastSpeaker.fake("Kitchen")
    private var player: PlayerService { bench.player }
    private var channel: FakeCastChannel { channels[channels.count - 1] }

    init() async throws {
        bench = try await PlayerBench()
        weak var owner: CastServiceTests?
        cast = CastService(
            player: bench.player, connection: bench.connection,
            open: { _ in
                let channel = FakeCastChannel()
                owner?.channels.append(channel)
                return channel
            }, limits: (.milliseconds(300), .milliseconds(400), .milliseconds(20)))
        owner = self
    }

    private func eventually(_ line: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(condition(), "\(channels.map(\.types)) \(cast.state) \(player.state) \(player.notice ?? "-")", sourceLocation: line)
    }

    /// What was loaded last, as the speaker reports it.
    private func playing(_ state: String = "PLAYING", at seconds: Double) throws -> [String: Any] {
        let item = try #require(channel.last("QUEUE_LOAD")?.items.first)
        return ["playerState": state, "currentTime": seconds, "currentItemId": 1, "media": try #require(item["media"])]
    }

    private func answerLoad(at seconds: Double) async throws {
        try await eventually { channel.last("QUEUE_LOAD") != nil }
        channel.media(channel.last("QUEUE_LOAD")!.request, try playing(at: seconds))
        try await eventually { player.state == .playing }
    }

    private func moveToKitchen() async throws {
        cast.move(to: kitchen)
        try await eventually { !channels.isEmpty && channel.last("LAUNCH") != nil }
        channel.status(channel.last("LAUNCH")!.request)
        try await eventually { cast.state == .on(kitchen) }
    }

    // MARK: There and back

    @Test func theMusicGoesOnThereAndComesBack() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        bench.engine.move(to: 42)
        try await moveToKitchen()
        #expect(!bench.engine.isPlaying && bench.engine.currentID == nil && player.isElsewhere && cast.volume == 0.5)
        try await eventually { channel.last("QUEUE_LOAD") != nil }
        let load = channel.last("QUEUE_LOAD")!
        #expect(load.values["currentTime"] as? Double == 42 && load.songs == ["a"] && load.items[0]["autoplay"] as? Bool == true)
        try await answerLoad(at: 42)
        try await eventually { channel.last("QUEUE_INSERT")?.songs == ["b", "c", "d", "e"] }
        channel.media(0, try playing(at: 60))
        try await eventually { player.exactPosition >= 60 }
        cast.moveBack()
        #expect(channel.types.last == "STOP" && channel.isClosed && cast.state == .none && !player.isElsewhere)
        try await eventually { bench.engine.loaded.count == 2 && player.state == .playing }
        #expect(bench.engine.starts.last.map { $0 >= 60 && $0 < 62 } == true)
    }

    @Test func pausedMusicStaysPaused() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        bench.engine.move(to: 42)
        player.pause()
        try await moveToKitchen()
        #expect(player.state == .paused && player.position == 42 && channel.last("QUEUE_LOAD") == nil)
        player.resume()
        try await answerLoad(at: 42)
        #expect(channel.last("QUEUE_LOAD")?.values["currentTime"] as? Double == 42)
        player.pause()
        cast.moveBack()
        #expect(player.state == .paused && bench.engine.loaded.count == 1)
    }

    /// Moving is not a new play.
    @Test func thePlayGoesOn() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        let before = bench.reporter.counter.snapshot?.playId
        try await moveToKitchen()
        try await answerLoad(at: 0)
        #expect(before != nil && bench.reporter.counter.snapshot?.playId == before)
    }

    @Test func aDownloadedSongComesFromTheServer() async throws {
        bench.core.answers.files = ["a", "b"]
        player.isDownloaded = { [core = bench.core] in core.answers.files.contains($0) }
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 0)
        let media = channel.last("QUEUE_LOAD")?.items.first?["media"] as? [String: Any]
        #expect((media?["contentId"] as? String)?.hasPrefix("https://") == true)
    }

    // MARK: What does not touch the speaker

    @Test func theIPhonesConnectionDoesNotMatter() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 0)
        try await eventually { channel.last("QUEUE_INSERT") != nil }
        bench.connection.update(isOnline: false, isLimited: false)
        try await Task.sleep(for: .milliseconds(50))
        #expect(player.state == .playing && channel.last("QUEUE_REMOVE") == nil && bench.engine.loaded.count == 1)
        player.next()
        #expect(player.currentSong?.id == "b" && player.notice == nil)
    }

    @Test func aSongItCannotPlayComesAsMP3AndThenIsSkipped() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 0)
        func fail() async throws -> String {
            let count = channel.types.count { $0 == "QUEUE_LOAD" }
            channel.media(channel.last("QUEUE_LOAD")!.request, ["playerState": "IDLE", "idleReason": "ERROR"])
            try await eventually { channel.types.count { $0 == "QUEUE_LOAD" } == count + 1 }
            let media = channel.last("QUEUE_LOAD")!.items[0]["media"] as? [String: Any]
            return URL(string: media?["contentId"] as? String ?? "")?.path ?? ""
        }
        #expect(try await fail() == "/a/mp3320")
        #expect(try await fail() == "/b/original")
        #expect(player.currentSong?.id == "b" && player.notice?.hasPrefix("Skipped") == true)
    }

    // MARK: Going wrong

    @Test func aSpeakerThatDoesNotAnswerChangesNothing() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        cast.move(to: kitchen)
        #expect(cast.state == .connecting(kitchen))
        cast.move(to: .fake("Bath"))
        try await eventually { player.notice == "Couldn’t reach Kitchen. Nothing was changed." }
        #expect(cast.state == .none && player.state == .playing && bench.engine.isPlaying && channels.count == 1 && channel.isClosed)
    }

    @Test func aServerThatNeedsACookieIsToldAtOnce() async throws {
        bench.core.answers.hasNoKey = true
        await player.play(bench.songs, at: 0, shuffled: false)
        cast.move(to: kitchen)
        try await eventually { player.notice == "Your server does not let speakers play its music." }
        #expect(cast.state == .none && channels.isEmpty && player.state == .playing)
    }

    @Test func aLostSpeakerIsLookedForAndThenGivenUp() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        channel.breakDown()
        try await eventually { cast.state == .reconnecting(kitchen) }
        // It never answers. Nothing plays here by itself.
        try await eventually { cast.state == .none }
        #expect(player.notice == "Lost the connection to Kitchen. It may still be playing.")
        #expect(player.state == .paused && player.position >= 30 && !player.isElsewhere && bench.engine.loaded.count == 1)
        #expect(channels.count > 2 && !channels.contains { $0 !== channels[0] && $0.types.contains("LAUNCH") })
    }

    @Test func aLostSpeakerComesBack() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        let load = try playing(at: 35)
        channel.breakDown()
        try await eventually { channels.count == 2 }
        channel.status(channel.last("GET_STATUS")!.request)
        try await eventually { cast.state == .on(kitchen) }
        channel.media(channel.last("GET_STATUS")!.request, load)
        try await eventually { player.position >= 35 }
        #expect(player.state == .playing && player.isElsewhere && channel.last("QUEUE_LOAD") == nil)
    }

    /// While the iPhone is locked, iOS closes every line.
    @Test func behindTheLockItWaitsWithLooking() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        cast.screenChanged(isOnScreen: false)
        channel.breakDown()
        try await eventually { cast.state == .reconnecting(kitchen) }
        try await Task.sleep(for: .milliseconds(600))
        #expect(cast.state == .reconnecting(kitchen) && channels.count == 1)
        cast.screenChanged(isOnScreen: true)
        try await eventually { channels.count == 2 }
        channel.status(channel.last("GET_STATUS")!.request)
        try await eventually { cast.state == .on(kitchen) }
    }

    @Test func itNeverTakesTheSpeakerFromOthers() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        channel.status(app: "SPOTIFY", session: "s2")
        try await eventually { player.notice == "Kitchen is playing something else." }
        #expect(player.state == .paused && !player.isElsewhere && cast.state == .none && channel.last("STOP") == nil)
    }

    @Test func offlineOnlyBringsTheMusicBackPaused() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        bench.connection.settings.isOfflineOnly = true
        try await eventually { cast.state == .none }
        #expect(player.state == .paused && channel.types.last == "STOP")
        cast.move(to: kitchen)
        #expect(cast.state == .none)
    }

    @Test func closingTheAccountStopsTheSpeaker() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 30)
        cast.close()
        #expect(channel.types.last == "STOP" && channel.isClosed && cast.state == .none && cast.volume == nil)
    }

    @Test func aCallDoesNotPauseTheSpeaker() async throws {
        await player.play(bench.songs, at: 0, shuffled: false)
        try await moveToKitchen()
        try await answerLoad(at: 0)
        let artwork = ArtworkStore { nil }
        let controls = SystemControls(player: player, artwork: artwork)
        controls.interrupted([AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        #expect(player.state == .playing)
    }
}
