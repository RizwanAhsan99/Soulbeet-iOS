import Foundation
import SoulbeetCore

/// An open core for one signed-in account.
@MainActor
final class CoreSession {
    let core: SoulbeetCoreHandle
    let storage: DownloadStorage
    /// Why the server could not be used at the start. Downloads still work then.
    private(set) var connectionError: (any Error)?

    private init(core: SoulbeetCoreHandle, storage: DownloadStorage) {
        self.core = core
        self.storage = storage
    }

    static func open(_ session: Session, log: ProbeLog) async throws -> CoreSession {
        let folder = try dataFolder()
        let core = try await SoulbeetCoreHandle.open(
            config: FfiClientConfig(
                dbPath: folder.appending(path: "library.sqlite").path,
                cacheDir: folder.appending(path: "Cache").path,
                coverArtDir: URL.cachesDirectory.appending(path: "Artwork").path,
                soulbeetBaseUrl: session.server.absoluteString,
                soulbeetAuth: .sessionCookie(token: session.token),
                navidrome: nil,
                deviceId: deviceID(),
                deviceName: "Soulbeet Probe",
                platform: .android,  // The core has no iOS type.
                offlineOnly: false,
                cachePolicy: FfiCachePolicy(
                    maxBytes: 4_294_967_296,
                    coverArtMaxBytes: 268_435_456,
                    wifiOnlyAutoCache: true,
                    prefetchQueueCount: 0,
                    autoPinStarred: false,
                    autoPinWeeklyRadar: false,
                    autoPinActiveSeasonal: false,
                    autoPinDriveMix: false)))
        let storage = DownloadStorage(folder: folder.appending(path: "Audio", directoryHint: .isDirectory))
        core.setSharedAudioStorage(storage: storage)
        let opened = CoreSession(core: core, storage: storage)
        do {
            _ = try await core.enforceCacheBudget()
            try await opened.checkDownloads(log: log)
        } catch {
            log.fail("Downloads", plainText(error))
        }
        do {
            let music = try musicServer(from: await core.fetchBootstrap())
            try await core.setNavidromeCredentials(creds: music)
            let proxied = music.baseUrl.contains("/api/navidrome-proxy")
            log.note("Connected. Music comes \(proxied ? "through Soulbeet" : "straight from Navidrome").")
        } catch {
            opened.connectionError = error
            log.note("No connection at the start: \(plainText(error))")
        }
        return opened
    }

    nonisolated static func musicServer(from bootstrap: FfiClientBootstrap?) throws -> FfiNavidromeCredentials {
        guard let music = bootstrap?.navidrome else { throw SignInError.noMusicServer }
        return music
    }

    func sync() async throws -> FfiSyncReport {
        try await core.syncNow(forceFull: false)
    }

    func songs() async throws -> [FfiTrack] {
        try await core.listTracks(
            query: nil, sort: .title, ascending: true, offlineOnly: false, starredOnly: false, limit: 200, offset: 0
        ).tracks
    }

    /// The same two steps as the Android app: remember the choice, then fetch what is missing.
    func download(_ trackID: String, log: ProbeLog) async throws {
        for id in try await core.pin(target: .track(id: trackID)) {
            let song = try await core.downloadTrack(
                trackId: id, profile: .losslessFlac, pinned: false, pinSource: nil)
            guard storage.sizes(uris: [song.localPath]) == [Int64(song.sizeBytes)] else {
                throw FfiError.Io(detail: "")
            }
            log.note("Downloaded one \(song.format) song, \(song.sizeBytes) bytes.")
        }
        let offline = try await core.listOfflineTracks()
        guard offline.contains(where: { $0.trackId == trackID }) else { throw FfiError.Io(detail: "") }
        DownloadRecord(
            home: NSHomeDirectory(),
            sizes: Dictionary(offline.map { ($0.trackId, $0.sizeBytes) }, uniquingKeysWith: { first, _ in first })
        ).save()
    }

    private func checkDownloads(log: ProbeLog) async throws {
        guard let record = DownloadRecord.load() else { return }
        let moved = record.home != NSHomeDirectory()
        let lost = record.lost(from: try await core.listOfflineTracks())
        let check = "Downloads kept, app folder \(moved ? "moved" : "not moved") (\(record.sizes.count) songs)"
        if lost == 0 { log.pass(check) } else { log.fail(check, "\(lost) missing") }
    }

    func close() async {
        try? await core.shutdown()
    }

    /// Not in backups, and readable while the phone is locked.
    private static func dataFolder() throws -> URL {
        var folder = URL.applicationSupportDirectory.appending(path: "Soulbeet", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder
    }

    private static func deviceID() -> String {
        if let saved = UserDefaults.standard.string(forKey: "deviceID") { return saved }
        let new = UUID().uuidString.lowercased()
        UserDefaults.standard.set(new, forKey: "deviceID")
        return new
    }
}
