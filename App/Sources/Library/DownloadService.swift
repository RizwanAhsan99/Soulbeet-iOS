import Foundation
import Observation
import SoulbeetCore
import UIKit

/// Loads what the user wants to keep on this phone, one song after the other.
/// The core knows what is kept and which songs are missing, also after a restart.
@MainActor
@Observable
final class DownloadService {
    enum Progress: Equatable {
        /// Its turn has not come, or nothing loads right now.
        case waiting(missing: Int)
        case loading(done: Int, of: Int)
        /// Songs that failed. The core allows another try later, and `download(_:)` at once.
        case incomplete(missing: Int)
        case complete
    }

    /// Why nothing loads although songs are missing.
    enum Pause: Equatable { case offline, needsWiFi, limitReached, phoneFull }

    static let limits: [UInt64] = [2, 4, 8, 16, 32, 64].map { $0 * 1_073_741_824 }
    private static let reserve: Int64 = 1_000_000_000

    private(set) var pause: Pause?
    private(set) var collections: [FfiPinTarget: Progress] = [:]
    /// Every song on this phone.
    private(set) var songIDs: Set<String> = []
    private(set) var stats: FfiCacheStats?
    /// After each song that was saved.
    @ObservationIgnored var onSaved: (FfiTrack) -> Void = { _ in }
    /// Whether favorites download by themselves.
    var keepsFavorites: Bool { collections[.starred] != nil }
    /// Until the app is closed. Favorites wait for Wi-Fi anyway.
    var usesMobileData = false { didSet { start() } }

    private var loading: FfiPinTarget?
    /// As of the last look after a sync, to see which hearts are gone.
    private var favorites: Set<String>?
    private var running: Task<Void, Never>?
    private var runAgain = false
    private var retry: Task<Void, Never>?
    private var reads = 0

    private var isOnScreen = true
    /// The app left the screen during this song, so iOS may have cut it off.
    private var mayBreakOff = false
    private var triedAgain: Set<String> = []
    private var extraTime = UIBackgroundTaskIdentifier.invalid

    private let session: SessionService
    private let connection: Connection
    private let library: LibraryStore
    private let defaults: UserDefaults
    private let freeSpace: () -> Int64

    init(
        session: SessionService, connection: Connection, library: LibraryStore, defaults: UserDefaults = .standard,
        freeSpace: @escaping () -> Int64 = { DownloadService.freeSpaceOnThisPhone }
    ) {
        self.session = session
        self.connection = connection
        self.library = library
        self.defaults = defaults
        self.freeSpace = freeSpace
        follow({ [weak self] in self.map { [$0.connection.isOnline, $0.connection.isLimited] } }) { [weak self] _ in
            self?.start()
        }
    }

    // MARK: What the user asks for

    /// Also tries again what failed before.
    func download(_ target: FfiPinTarget) async throws {
        guard let core = library(isOpenFor: nil) else { return }
        _ = try await core.pin(target: target)
        if pause == .limitReached { pause = nil }
        await refresh()
    }

    /// Deletes the songs that no other download needs.
    func remove(_ target: FfiPinTarget) async throws {
        guard let core = library(isOpenFor: nil) else { return }
        _ = try await core.unpin(target: target)
        _ = try await core.clearUnpinnedCache()
        if pause == .limitReached { pause = nil }
        await refresh()
    }

    func setKeepsFavorites(_ on: Bool) async throws {
        if on { try await download(.starred) } else { try await remove(.starred) }
    }

    /// Throws `AudioStorageFull` when the downloads need more. Then the old limit stays.
    func setLimit(_ bytes: UInt64) async throws {
        guard let core = library(isOpenFor: nil) else { return }
        var policy = try await core.cachePolicy()
        policy.maxBytes = bytes
        try await core.setCachePolicy(policy: policy)
        CoreStore.setLimit(bytes, in: defaults)
        if pause == .limitReached { pause = nil }
        await refresh()
    }

    /// Reads everything again, then goes on. Call at the start and after every sync.
    func refresh(afterSync: Bool = false) async {
        await read()
        await followHearts(afterSync: afterSync)
        start()
    }

    /// Deletes the songs whose heart is gone. Only a sync makes that final: the server may refuse the change.
    private func followHearts(afterSync: Bool) async {
        guard keepsFavorites, let core = library(isOpenFor: nil) else { return favorites = nil }
        guard let now = try? await Set(library.songs(in: .starred).map(\.id)), library(isOpenFor: core) != nil else {
            return
        }
        let gone = favorites?.subtracting(now) ?? []
        if afterSync || favorites == nil { favorites = now }
        guard afterSync, !gone.isEmpty, await isKept(.starred, core) else { return }
        // The core notices only when something is pinned again.
        _ = try? await core.pin(target: .starred)
        _ = try? await core.clearUnpinnedCache()
        if pause == .limitReached { pause = nil }
        await read()
    }

    /// Before the library closes. The core finishes the song it is loading, and `DownloadStorage` refuses it.
    func stop() {
        reads += 1
        retry?.cancel()
        favorites = nil
        collections = [:]
        songIDs = []
        stats = nil
        pause = nil
    }

    func screenChanged(isOnScreen: Bool) {
        self.isOnScreen = isOnScreen
        if isOnScreen {
            triedAgain = []
            endExtraTime()
        } else if loading != nil {
            mayBreakOff = true
            endExtraTime()
            extraTime = UIApplication.shared.beginBackgroundTask { [weak self] in
                MainActor.assumeIsolated { self?.endExtraTime() }
            }
        }
    }

    // MARK: Loading

    private func start() {
        guard running == nil else { return runAgain = true }
        running = Task {
            repeat {
                runAgain = false
                await loadMissing()
            } while runAgain
            running = nil
            endExtraTime()
            await planRetry()
        }
    }

    private func loadMissing() async {
        guard let core = library(isOpenFor: nil), case .signedIn = session.state else { return }
        let targets = (try? await core.listPinnedTargets().map(\.target)) ?? []
        var isComplete = true
        // The core lists the newest first. Favorites come after everything the user chose.
        for target in targets.reversed().filter({ $0 != .starred }) + targets.filter({ $0 == .starred }) {
            guard let pending = try? await core.pendingManualPinTracks(target: target) else {
                isComplete = false
                continue
            }
            if target == .starred, connection.isOnline, connection.isLimited { continue }
            if !pending.missing.isEmpty { isComplete = false }
            for id in pending.due {
                let next = await load(id, for: target, core: core)
                loading = nil
                if next == .stop { return await read() }
                await read()
                if next == .nextTarget { break }
            }
        }
        if isComplete || pause != .limitReached { pause = nil }
    }

    private enum Step { case nextSong, nextTarget, stop }

    private func load(_ id: String, for target: FfiPinTarget, core: any SessionCore) async -> Step {
        guard library(isOpenFor: core) != nil, case .signedIn = session.state else { return .stop }
        if let reason = reasonToWait {
            pause = reason
            return .stop
        }
        guard await isKept(target, core) else { return .nextTarget }
        // The library can have lost the song since.
        guard let song = try? await library.songs(ids: [id]).first else { return .nextSong }
        let profile: FfiAudioQualityProfile =
            playsDirectly(suffix: song.suffix) ? .losslessFlac : mp3Fallback(isLimited: false, mobile: .original)

        loading = target
        mayBreakOff = !isOnScreen
        if pause != .limitReached { pause = nil }
        await read()
        do {
            // "pinned" would keep the song by itself, also after its album is removed.
            _ = try await core.downloadTrack(trackId: id, profile: profile, pinned: false, pinSource: nil)
        } catch FfiError.AudioStorageFull {
            guard library(isOpenFor: core) != nil else { return .stop }
            pause = .limitReached
            return .stop
        } catch {
            return await failed(id, for: target, core: core)
        }
        guard library(isOpenFor: core) != nil else { return .stop }
        pause = nil
        onSaved(song)
        if await isKept(target, core) { return .nextSong }
        // Removed in the meantime.
        _ = try? await core.clearUnpinnedCache()
        return .nextTarget
    }

    private func failed(_ id: String, for target: FfiPinTarget, core: any SessionCore) async -> Step {
        guard library(isOpenFor: core) != nil else { return .stop }
        if mayBreakOff, triedAgain.insert(id).inserted, await isKept(target, core) {
            // The core would wait 15 minutes. Asking again allows it now.
            _ = try? await core.pin(target: target)
            runAgain = true
            return .nextSong
        }
        // The core notes a song that failed. If it did not, the server gave no answer.
        guard let pending = try? await core.pendingManualPinTracks(target: target), pending.due.contains(id) else {
            return .nextSong
        }
        pause = .offline
        return .stop
    }

    private var reasonToWait: Pause? {
        // The core gets the music server's details with the first sync.
        if !connection.isOnline || !session.isConnected { return .offline }
        if connection.isLimited, !usesMobileData { return .needsWiFi }
        if freeSpace() < Self.reserve { return .phoneFull }
        return nil
    }

    private func isKept(_ target: FfiPinTarget, _ core: any SessionCore) async -> Bool {
        (try? await core.listPinnedTargets().contains { $0.target == target }) ?? true
    }

    private func planRetry() async {
        retry?.cancel()
        guard let core = library(isOpenFor: nil), case .signedIn = session.state else { return }
        var wait: TimeInterval?
        if let date = try? await core.nextPinRetryAt() {
            wait = max(1, Date(timeIntervalSince1970: TimeInterval(date)).timeIntervalSinceNow)
        }
        // iOS says there is a network, so nothing else would tell that the server is back.
        if pause == .offline, connection.isOnline { wait = min(wait ?? 60, 60) }
        guard let wait else { return }
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            await self?.refresh()
        }
    }

    // MARK: Reading

    /// The open library, if it is still this one. Without an argument, whichever is open.
    private func library(isOpenFor core: (any SessionCore)?) -> (any SessionCore)? {
        switch session.state {
        case .signedIn, .ended: core == nil || core === session.core ? session.core : nil
        default: nil
        }
    }

    private func read() async {
        guard let core = library(isOpenFor: nil) else { return }
        reads += 1
        let mine = reads
        guard let targets = try? await core.listPinnedTargets().map(\.target),
            let files = try? await core.listOfflineTracks(), let stats = try? await core.cacheStats()
        else { return }
        var collections: [FfiPinTarget: Progress] = [:]
        for target in targets {
            collections[target] = await progress(of: target, core) ?? self.collections[target]
        }
        // A newer one, or another account.
        guard mine == reads, library(isOpenFor: core) != nil else { return }
        self.collections = collections
        self.stats = stats
        let songIDs = Set(files.map(\.trackId))
        if self.songIDs != songIDs { self.songIDs = songIDs }
    }

    private func progress(of target: FfiPinTarget, _ core: any SessionCore) async -> Progress? {
        guard let pending = try? await core.pendingManualPinTracks(target: target) else { return nil }
        let missing = pending.missing.count
        if missing == 0 { return .complete }
        if loading == target {
            let all = (try? await library.songs(in: target)).map { Set($0.map(\.id)).count } ?? missing
            return .loading(done: max(0, all - missing), of: max(all, missing))
        }
        return pending.due.isEmpty ? .incomplete(missing: missing) : .waiting(missing: missing)
    }

    // MARK: The phone

    private func endExtraTime() {
        guard extraTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extraTime)
        extraTime = .invalid
    }

    nonisolated static var freeSpaceOnThisPhone: Int64 {
        let values = try? URL.applicationSupportDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        // Unknown must not block downloads. The core reports a full phone by itself.
        return values?.volumeAvailableCapacityForImportantUsage ?? .max
    }
}
