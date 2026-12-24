import AVFoundation
import SoulbeetCore
import UIKit

/// The playback checks. Each one logs its own result or throws the reason it failed.
@MainActor
final class ProbePlayer {
    private let session: CoreSession
    private let log: ProbeLog
    private let player = AVQueuePlayer()
    private var stalls: Task<Void, Never>?

    init(session: CoreSession, log: ProbeLog) {
        self.session = session
        self.log = log
        #if targetEnvironment(simulator)
            player.volume = 0.1
        #endif
    }

    /// Two songs are queued. The third is looked up only after the second starts, while the phone is locked.
    func streamLocked(_ songs: [FfiTrack]) async throws {
        let direct = songs.filter { playsDirectly(suffix: $0.suffix) && $0.durationSecs > 100 }
        guard direct.count >= 3 else { throw ProbeFailure(text: "This needs three songs that iOS plays directly.") }
        try begin()
        defer { end() }
        log.note("Lock the phone now. This takes about 3 minutes.")

        let first = try await streamItem(direct[0], as: .losslessFlac)
        let second = try await streamItem(direct[1], as: .losslessFlac)
        let start = ContinuousClock.now
        player.insert(first, after: nil)
        player.insert(second, after: nil)
        try await playing(first, for: 0.3)
        log.note("First song started after \(text(ContinuousClock.now - start)).")
        await player.seek(to: seconds(direct[0].durationSecs - 90))
        log.note("Skipped to \(direct[0].durationSecs - 90) s. \(state)")
        try await until("The second song did not start.", within: 120) { self.player.currentItem === second }
        let lockedAtFirst = noteLock("Second song started")

        let third = try await streamItem(direct[2], as: .losslessFlac)
        player.insert(third, after: second)
        try await playing(second, for: 2)
        await player.seek(to: seconds(direct[1].durationSecs - 45))
        log.note("Skipped to \(direct[1].durationSecs - 45) s. \(state)")
        try await until("The third song did not start.", within: 75) { self.player.currentItem === third }
        let lockedAtSecond = noteLock("Third song started")
        try await playing(third, for: 10)

        guard lockedAtFirst, lockedAtSecond else {
            throw ProbeFailure(text: "All three songs played, but the phone was not locked at both changes.")
        }
        log.pass("Stream while locked")
    }

    func streamAsMP3(_ songs: [FfiTrack]) async throws {
        let needsConversion = songs.first { !playsDirectly(suffix: $0.suffix) }
        guard let song = needsConversion ?? songs.first else { throw ProbeFailure(text: "The library has no songs.") }
        if needsConversion == nil { log.note("No song needs conversion, so this converts one that does not.") }
        try begin()
        defer { end() }

        let item = try await streamItem(song, as: .customTranscode(format: "mp3", maxBitRate: 320))
        let start = ContinuousClock.now
        player.insert(item, after: nil)
        try await playing(item, for: 0.3)
        log.note("Converted \(song.suffix ?? "?") song started after \(text(ContinuousClock.now - start)).")
        try await playing(item, for: 10)

        let length = Double(song.durationSecs)
        log.note("Length: \(Int(length)) s in the library, \(text(item.duration)) in the player.")
        for part in [0.6, 0.2] {
            let target = length * part
            let asked = ContinuousClock.now
            await player.seek(to: seconds(target), toleranceBefore: .zero, toleranceAfter: .zero)
            try await until("Playback did not continue after skipping to \(Int(part * 100))%.", within: 20) {
                let now = item.currentTime().seconds
                return now > target + 0.2 && now < target + 25
            }
            let took = ContinuousClock.now - asked
            log.note("Skipped to \(Int(part * 100))% in \(text(took)).")
            guard took <= .seconds(2) else { throw ProbeFailure(text: "Skipping took longer than 2 seconds.") }
            try await playing(item, for: 2)
        }

        // The time shown can be right while the music is not. Only the end of the song proves the place.
        await player.seek(to: seconds(length - 10), toleranceBefore: .zero, toleranceAfter: .zero)
        let last = ContinuousClock.now
        try await until("The end came too late after skipping near it.", within: 14) { self.player.currentItem !== item }
        let rest = ContinuousClock.now - last
        log.note("Skipped to 10 s before the end, which came after \(text(rest)).")
        guard rest > .seconds(7) else { throw ProbeFailure(text: "The end came too early.") }
        log.pass("MP3 conversion")
    }

    func playDownloadOffline() async throws {
        guard let song = try await session.core.listOfflineTracks().first else {
            throw ProbeFailure(text: "Download a song first.")
        }
        let source = try await session.core.resolvePlaybackSourceWithOffline(
            trackId: song.trackId, profile: .losslessFlac, offlineOnly: true)
        guard case .localFile = source else { throw ProbeFailure(text: "The core did not return the download.") }
        try begin()
        defer { end() }
        let item = AVPlayerItem(asset: try makeAsset(source, storage: session.storage))
        player.insert(item, after: nil)
        try await playing(item, for: 10)
        log.pass("Offline download")
    }

    // MARK: - Steps

    private func streamItem(_ song: FfiTrack, as profile: FfiAudioQualityProfile) async throws -> AVPlayerItem {
        let source = try await session.core.resolveStreamSource(trackId: song.id, profile: profile)
        guard case .streamUrl = source else { throw ProbeFailure(text: "The core did not return a stream.") }
        return AVPlayerItem(asset: try makeAsset(source, storage: session.storage))
    }

    private func begin() throws {
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)
        player.removeAllItems()
        stalls = Task { [log] in
            for await _ in NotificationCenter.default.notifications(named: AVPlayerItem.playbackStalledNotification)
                .map({ _ in () })
            {
                log.note("Playback stalled.")
            }
        }
        player.play()
    }

    private func end() {
        stalls?.cancel()
        player.pause()
        player.removeAllItems()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Waits until `item` has moved forward by this many seconds.
    private func playing(_ item: AVPlayerItem, for length: Double) async throws {
        try await until("The song did not start.", within: 30) {
            self.player.currentItem === item && item.status == .readyToPlay
        }
        let start = item.currentTime().seconds
        try await until("The song stopped moving.", within: length + 20) {
            item.currentTime().seconds >= start + length
        }
    }

    private func until(_ failure: String, within limit: Double, _ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(limit)
        let items = player.items()
        while !done() {
            for item in items + player.items() where item.status == .failed {
                let error = item.error.map(plainText) ?? "unknown reason"
                throw ProbeFailure(text: "iOS could not play the song. \(error)")
            }
            guard ContinuousClock.now < deadline else { throw ProbeFailure(text: "\(failure) \(state)") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private var state: String {
        let item = player.currentItem
        let status = switch player.timeControlStatus {
        case .playing: "playing"
        case .paused: "paused"
        default: "waiting (\(player.reasonForWaitingToPlay?.rawValue ?? "no reason"))"
        }
        return "Player: \(status) at \(text(item?.currentTime() ?? .invalid)) of \(text(item?.duration ?? .invalid)), "
            + "\(player.items().count) queued."
    }

    private func noteLock(_ event: String) -> Bool {
        let locked = !UIApplication.shared.isProtectedDataAvailable
        log.note("\(event). Phone locked: \(locked ? "yes" : "no").")
        return locked
    }

    private func seconds(_ value: Int64) -> CMTime { seconds(Double(value)) }
    private func seconds(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: 600) }
    private func text(_ duration: Duration) -> String {
        (duration / .seconds(1)).formatted(.number.precision(.fractionLength(1))) + " s"
    }
    private func text(_ time: CMTime) -> String { time.isNumeric ? "\(Int(time.seconds)) s" : "unknown" }
}
