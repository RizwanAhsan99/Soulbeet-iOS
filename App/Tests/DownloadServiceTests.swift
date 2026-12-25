import Foundation
import SoulbeetCore
import Testing

@testable import Soulbeet

@MainActor
@Suite(.timeLimit(.minutes(1)))
final class DownloadServiceTests {
    private let core = FakeCore()
    private let store: SessionStore
    private let folder = URL.temporaryDirectory.appending(path: "DownloadServiceTests-\(UUID().uuidString)")
    private let session: SessionService
    private let connection = Connection()
    private let defaults: UserDefaults
    private let downloads: DownloadService
    private var space: Int64 = 50_000_000_000
    private let album = FfiPinTarget.album(id: "x")

    init() async throws {
        core.answers.songs = ["a", "b", "c"].map { .fake($0) }
        core.answers.members = [album: ["a", "b"]]
        store = SessionStore(service: folder.lastPathComponent, mark: folder.appending(path: "installed"))
        defaults = try #require(UserDefaults(suiteName: folder.lastPathComponent))
        _ = try store.load()
        let server = try #require(URL(string: "https://example.com"))
        let account = Account(server: server, userID: "u1", username: "alice")
        try store.save(SavedSession(account: account, token: "old", renewedAt: .now, isLeaving: false))
        let session = SessionService(
            store: store, cores: FakeCores(core),
            client: { _ in SignInClient(server: server, configuration: StubServer.configuration) },
            stepLimit: .milliseconds(100))
        self.session = session
        weak var owner: DownloadServiceTests?
        downloads = DownloadService(
            session: session, connection: connection, library: LibraryStore { session.core }, defaults: defaults,
            freeSpace: { owner?.space ?? 0 })
        owner = self
        session.beforeClosing = { [downloads] in downloads.stop() }
        await session.start()
        try await session.connect()
    }

    isolated deinit {
        try? store.clear()
        defaults.removePersistentDomain(forName: folder.lastPathComponent)
        try? FileManager.default.removeItem(at: folder)
    }

    private var asked: [String] { core.journal.all.filter { $0.hasPrefix("download ") } }

    private func eventually(_ line: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition(), "\(core.journal.all) \(downloads.collections)", sourceLocation: line)
    }

    /// Long enough for anything that should not happen.
    private func aMoment() async throws { try await Task.sleep(for: .milliseconds(80)) }

    @Test func downloadsAnAlbumOneSongAfterTheOther() async throws {
        core.answers.holdsDownloads = true
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .loading(done: 0, of: 2) }
        #expect(asked == ["download a original false"])
        core.answers.holdsDownloads = false
        try await eventually { downloads.collections[album] == .complete }
        #expect(asked == ["download a original false", "download b original false"])
        #expect(downloads.songIDs == ["a", "b"] && downloads.stats?.totalAudioBytes == 2 && downloads.pause == nil)
    }

    @Test func tellsWhichSongsWereSaved() async throws {
        core.answers.downloadErrors = ["a": [.Http(detail: "")]]
        var saved: [String] = []
        downloads.onSaved = { saved.append($0.id) }
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .incomplete(missing: 1) }
        #expect(saved == ["b"])
    }

    @Test func asksForMP3WhenIOSDoesNotPlayTheFile() async throws {
        core.answers.songs = [.fake("a", suffix: "opus"), .fake("b", suffix: "flac", isLossless: true)]
        connection.update(isOnline: true, isLimited: true)
        downloads.usesMobileData = true
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .complete }
        #expect(asked == ["download a mp3320 false", "download b original false"])
    }

    @Test func continuesAfterARestart() async throws {
        core.answers.pins = [album]
        core.answers.files = ["a"]
        await downloads.refresh()
        #expect(downloads.songIDs == ["a"])
        try await eventually { downloads.collections[album] == .complete }
        #expect(asked == ["download b original false"])
    }

    @Test func loadsOnlyWhatIsDue() async throws {
        core.answers.pins = [album]
        core.answers.paused = ["a"]
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .incomplete(missing: 1) }
        #expect(asked == ["download b original false"])
    }

    @Test func aSongThatWaitsIsNotAskedForAgainAndAgain() async throws {
        core.answers.pins = [album]
        core.answers.paused = ["a", "b"]
        await downloads.refresh()
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .incomplete(missing: 2) }
        try await aMoment()
        #expect(asked.isEmpty)
    }

    @Test func triesAgainWhenTheCoreSaysSo() async throws {
        core.answers.pins = [album]
        core.answers.paused = ["a", "b"]
        core.answers.retryAt = Int64(Date.now.timeIntervalSince1970)
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .incomplete(missing: 2) }
        core.answers.paused = []
        core.answers.retryAt = nil
        try await eventually { downloads.collections[album] == .complete }
    }

    @Test func waitsForWiFi() async throws {
        connection.update(isOnline: true, isLimited: true)
        try await downloads.download(album)
        try await eventually { downloads.pause == .needsWiFi && downloads.collections[album] == .waiting(missing: 2) }
        #expect(asked.isEmpty)
        downloads.usesMobileData = true
        try await eventually { downloads.collections[album] == .complete }
        #expect(downloads.pause == nil)
    }

    @Test func continuesWhenTheConnectionComesBack() async throws {
        connection.update(isOnline: false, isLimited: false)
        try await downloads.download(album)
        try await eventually { downloads.pause == .offline }
        #expect(asked.isEmpty)
        connection.update(isOnline: true, isLimited: false)
        try await eventually { downloads.collections[album] == .complete }
    }

    /// The app started, and no sync worked so far.
    @Test func saysSoWhenTheServerWasNeverReached() async throws {
        core.answers.bootstrap = .failure(.Http(detail: ""))
        let server = try #require(URL(string: "https://example.com"))
        try await session.finish(
            SignedIn(account: Account(server: server, userID: "u1", username: "alice"), token: "new"))
        #expect(!session.isConnected)
        try await downloads.download(album)
        try await eventually { downloads.pause == .offline }
        #expect(asked.isEmpty)
    }

    @Test func aServerThatIsAwayStopsTheRound() async throws {
        core.answers.downloadErrors = ["a": [.Offline(detail: "")]]
        try await downloads.download(album)
        try await eventually { downloads.pause == .offline }
        try await aMoment()
        #expect(asked == ["download a original false"] && downloads.collections[album] == .waiting(missing: 2))
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .complete }
    }

    @Test func stopsWhenTheLimitIsReached() async throws {
        core.answers.members = [album: ["a", "b", "c"]]
        core.answers.downloadErrors = ["b": [.AudioStorageFull]]
        try await downloads.download(album)
        try await eventually { downloads.pause == .limitReached }
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .incomplete(missing: 2) }
        try await aMoment()
        #expect(asked == ["download a original false", "download b original false"])
        #expect(downloads.songIDs == ["a"] && downloads.pause == .limitReached)
    }

    @Test func stopsWhenThePhoneIsFull() async throws {
        space = 900_000_000
        try await downloads.download(album)
        try await eventually { downloads.pause == .phoneFull }
        #expect(asked.isEmpty)
    }

    @Test func aSongThatFailsDoesNotStopTheOthers() async throws {
        core.answers.downloadErrors = ["a": [.Http(detail: "")]]
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .incomplete(missing: 1) }
        #expect(downloads.songIDs == ["b"])
        // Asking again is a new try.
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .complete }
    }

    /// iOS stops the app in the background, and the song it was loading breaks off.
    @Test func aSongThatBrokeOffInTheBackgroundIsTriedAgainAtOnce() async throws {
        core.answers.holdsDownloads = true
        core.answers.downloadErrors = ["a": [.Http(detail: "")]]
        try await downloads.download(album)
        try await eventually { !asked.isEmpty }
        downloads.screenChanged(isOnScreen: false)
        core.answers.holdsDownloads = false
        try await eventually { downloads.collections[album] == .complete }
    }

    @Test func removingDeletesTheFiles() async throws {
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .complete }
        try await downloads.remove(album)
        #expect(core.journal.all.suffix(2) == ["unpin album:x", "clear unpinned"])
        #expect(downloads.collections.isEmpty && downloads.songIDs.isEmpty && core.answers.files.isEmpty)
    }

    @Test func removingDuringADownloadCleansUpAfterIt() async throws {
        core.answers.holdsDownloads = true
        try await downloads.download(album)
        try await eventually { !asked.isEmpty }
        try await downloads.remove(album)
        core.answers.holdsDownloads = false
        try await eventually { core.journal.all.last == "clear unpinned" && asked.count == 1 && core.journal.all.count { $0 == "clear unpinned" } == 2 }
        try await aMoment()
        #expect(asked == ["download a original false"] && core.answers.files.isEmpty)
        #expect(downloads.songIDs.isEmpty && downloads.collections.isEmpty)
    }

    @Test func aSongOfAnotherDownloadStays() async throws {
        let playlist = FfiPinTarget.playlist(id: "p")
        core.answers.members[playlist] = ["b", "c"]
        try await downloads.download(album)
        try await downloads.download(playlist)
        try await eventually { downloads.collections == [album: .complete, playlist: .complete] }
        try await downloads.remove(album)
        #expect(downloads.songIDs == ["b", "c"])
    }

    @Test func changesTheLimit() async throws {
        try await downloads.setLimit(8_589_934_592)
        #expect(core.answers.maxBytes == 8_589_934_592 && downloads.stats?.maxAudioBytes == 8_589_934_592)
        #expect(CoreStore.limit(in: defaults) == 8_589_934_592)
    }

    @Test func aLowerLimitThatDoesNotFitChangesNothing() async throws {
        core.answers.limitErrors = [.AudioStorageFull]
        await #expect(throws: FfiError.self) { try await downloads.setLimit(2_147_483_648) }
        #expect(CoreStore.limit(in: defaults) == 4_294_967_296)
    }

    @Test func aHigherLimitGoesOn() async throws {
        core.answers.downloadErrors = ["a": [.AudioStorageFull]]
        try await downloads.download(album)
        try await eventually { downloads.pause == .limitReached }
        core.answers.paused = []  // As the core does.
        try await downloads.setLimit(8_589_934_592)
        try await eventually { downloads.collections[album] == .complete && downloads.pause == nil }
    }

    @Test func stopsForAnotherAccount() async throws {
        core.answers.holdsDownloads = true
        try await downloads.download(album)
        try await eventually { !asked.isEmpty }
        try await session.signOut()
        core.answers.holdsDownloads = false
        try await aMoment()
        #expect(asked == ["download a original false"])
        #expect(downloads.collections.isEmpty && downloads.songIDs.isEmpty && downloads.stats == nil)
    }

    @Test func anEndedSessionShowsDownloadsButLoadsNothing() async throws {
        core.answers.pins = [album]
        core.answers.files = ["a"]
        session.sessionEnded()
        await downloads.refresh()
        try await eventually { downloads.collections[album] == .waiting(missing: 1) }
        #expect(downloads.songIDs == ["a"] && asked.isEmpty)
    }

    // MARK: Favorites

    private func keepFavorites(_ ids: [String]) async throws {
        core.answers.members[.starred] = ids
        try await downloads.setKeepsFavorites(true)
        try await eventually { downloads.collections[.starred] == .complete }
    }

    @Test func favoritesFollowTheHearts() async throws {
        #expect(!downloads.keepsFavorites)
        try await keepFavorites(["a"])
        #expect(downloads.keepsFavorites && downloads.songIDs == ["a"])
        core.answers.members[.starred] = ["b", "a"]
        await downloads.refresh()
        try await eventually { downloads.songIDs == ["a", "b"] }
    }

    @Test func favoritesComeLast() async throws {
        core.answers.members[.starred] = ["c"]
        connection.update(isOnline: false, isLimited: false)
        try await downloads.setKeepsFavorites(true)
        try await downloads.download(album)
        connection.update(isOnline: true, isLimited: false)
        try await eventually { downloads.collections == [album: .complete, .starred: .complete] }
        #expect(asked == ["a", "b", "c"].map { "download \($0) original false" })
    }

    @Test func favoritesNeverUseMobileData() async throws {
        core.answers.members[.starred] = ["c"]
        connection.update(isOnline: true, isLimited: true)
        downloads.usesMobileData = true
        try await downloads.setKeepsFavorites(true)
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .complete }
        try await aMoment()
        #expect(downloads.collections[.starred] == .waiting(missing: 1) && downloads.pause == nil)
        #expect(downloads.songIDs == ["a", "b"])
        connection.update(isOnline: true, isLimited: false)
        try await eventually { downloads.collections[.starred] == .complete }
    }

    @Test func aRemovedHeartFreesTheFile() async throws {
        try await keepFavorites(["a", "b"])
        await downloads.refresh(afterSync: true)
        #expect(!core.journal.all.contains("clear unpinned"))
        core.answers.members[.starred] = ["a"]
        // The server may still refuse the change.
        await downloads.refresh()
        #expect(downloads.songIDs == ["a", "b"])
        await downloads.refresh(afterSync: true)
        #expect(downloads.songIDs == ["a"] && core.journal.all.suffix(2) == ["pin starred", "clear unpinned"])
        await downloads.refresh(afterSync: true)
        #expect(core.journal.all.count { $0 == "clear unpinned" } == 1)
    }

    @Test func favoritesBeyondTheLimitStop() async throws {
        try await downloads.download(album)
        try await eventually { downloads.collections[album] == .complete }
        core.answers.members[.starred] = ["c"]
        core.answers.downloadErrors = ["c": [.AudioStorageFull]]
        try await downloads.setKeepsFavorites(true)
        try await eventually { downloads.pause == .limitReached }
        await downloads.refresh()
        try await aMoment()
        #expect(asked.count == 3 && downloads.collections[album] == .complete && downloads.songIDs == ["a", "b"])
    }

    @Test func turningItOffDeletesOnlyWhatNothingElseNeeds() async throws {
        try await downloads.download(album)
        try await keepFavorites(["b", "c"])
        try await eventually { downloads.songIDs == ["a", "b", "c"] }
        try await downloads.setKeepsFavorites(false)
        #expect(!downloads.keepsFavorites && downloads.songIDs == ["a", "b"])
    }
}
