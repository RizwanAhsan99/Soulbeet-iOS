import Foundation
import SQLite3
import SoulbeetCore
import Testing

@testable import Soulbeet

/// With the real core, without a connection.
@Suite(.timeLimit(.minutes(1)))
struct CoreStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: "CoreStoreTests-\(UUID().uuidString)")
    private var store: CoreStore {
        CoreStore(data: folder.appending(path: "Soulbeet"), artwork: folder.appending(path: "Artwork"))
    }
    private let session = SavedSession(
        account: Account(server: URL(string: "https://music.invalid")!, userID: "u1", username: "alice"),
        token: "abc", renewedAt: .now, isLeaving: false)

    @Test func opensClosesAndDeletesTheLibrary() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for _ in 1...2 {
            let core = try await store.open(session)
            #expect(try await core.listOfflineTracks().isEmpty)
            #expect(try await core.outboxSummary().pendingCount == 0)
            try await core.shutdown()
        }
        let library = store.data.appending(path: "library.sqlite")
        #expect(FileManager.default.fileExists(atPath: library.path))
        #expect(try store.data.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        try store.deleteEverything()
        #expect(!FileManager.default.fileExists(atPath: store.data.path))
        #expect(!FileManager.default.fileExists(atPath: store.artwork.path))
        try store.deleteEverything()
    }

    /// Up to 0.6.2 there was a limit to choose, and it may still be saved.
    @Test(arguments: [nil, 2_147_483_648] as [UInt64?])
    func onlyThePhoneLimitsDownloads(saved: UInt64?) async throws {
        let name = folder.lastPathComponent
        defer {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults().removePersistentDomain(forName: name)
        }
        if let saved { UserDefaults(suiteName: name)?.set(saved, forKey: "storageLimit") }
        var store = store
        store.settings = name
        let core = try await store.open(session)
        #expect(try await core.cachePolicy().maxBytes == UInt64(Int64.max))
        try await core.shutdown()
    }

    @Test func opensWithOfflineOnly() async throws {
        let name = folder.lastPathComponent
        defer {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults().removePersistentDomain(forName: name)
        }
        UserDefaults(suiteName: name)?.set(true, forKey: "offlineOnly")
        var store = store
        store.settings = name
        let core = try await store.open(session)
        // Refused before anything is sent: the server's address does not exist, and that would be another error.
        await #expect(throws: FfiError.Offline(detail: "bootstrap disabled in offline_only mode")) {
            _ = try await core.fetchBootstrap()
        }
        try await core.shutdown()
    }

    /// What the app relies on: the core changes the library on the phone before it reaches the server.
    @Test(arguments: [true, false])
    func aDiscoverySongIsKeptOrDroppedAtOnce(keeps: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await store.open(session).shutdown()
        var database: OpaquePointer?
        try #require(sqlite3_open(store.data.appending(path: "library.sqlite").path, &database) == SQLITE_OK)
        // Closing does not wait for every background task of the core. The core itself waits as long.
        sqlite3_busy_timeout(database, 5_000)
        let rows = """
            INSERT INTO tracks (id, title, artist_name, album_name, is_discovery, updated_at)
            VALUES ('a', 'Song', 'Artist', 'Album', 1, 0);
            INSERT INTO discovery_tracks (id, song_id, artist, title, status, updated_at)
            VALUES ('pick', 'a', 'Artist', 'Song', 'pending', 0);
            """
        let result = sqlite3_exec(database, rows, nil, nil, nil)
        #expect(result == SQLITE_OK, "\(result)")
        sqlite3_close(database)

        let core = try await store.open(session)
        #expect(try await core.getTracksByIds(ids: ["a"]).first?.isDiscovery == true)
        #expect(try await core.listDiscoveryTriage(pendingOnly: true).map(\.id) == ["pick"])
        _ = try await core.enqueueMutation(
            mutation: keeps
                ? .star(songId: "a", discoveryTrackId: "pick")
                : .drop(songId: "a", discoveryTrackId: "pick", confirmDelete: false))
        let song = try await core.getTracksByIds(ids: ["a"]).first
        #expect(keeps ? song?.isDiscovery == false && song?.starred == true : song == nil)
        #expect(try await core.outboxSummary().pendingCount == 1)
        #expect(core.oneStarDeletion() == nil)
        try await core.shutdown()
    }

    /// iOS moves the app's folder with every update.
    @Test func findsCoversAfterTheFolderMoved() async throws {
        let files = FileManager.default
        let workingFolder = files.currentDirectoryPath
        defer {
            files.changeCurrentDirectoryPath(workingFolder)
            try? files.removeItem(at: folder)
        }
        func store(in place: URL) -> CoreStore {
            CoreStore(
                data: place.appending(path: "Soulbeet"),
                artwork: URL(filePath: "Artwork", directoryHint: .isDirectory, relativeTo: place))
        }
        let old = folder.appending(path: "old", directoryHint: .isDirectory)
        let new = folder.appending(path: "new", directoryHint: .isDirectory)
        try files.createDirectory(at: old.appending(path: "Artwork"), withIntermediateDirectories: true)
        try Data("cover".utf8).write(to: old.appending(path: "Artwork/x.jpg"))
        #expect(files.changeCurrentDirectoryPath(old.path))
        try await store(in: old).open(session).shutdown()
        var database: OpaquePointer?
        try #require(sqlite3_open(old.appending(path: "Soulbeet/library.sqlite").path, &database) == SQLITE_OK)
        // Closing does not wait for every background task of the core.
        sqlite3_busy_timeout(database, 5_000)
        let row = """
            INSERT INTO cover_art_cache
            (cover_art_id, local_path, content_type, size_bytes, downloaded_at, last_accessed_at)
            VALUES ('c', 'Artwork/x.jpg', 'image/jpeg', 5, 0, 0);
            """
        let result = sqlite3_exec(database, row, nil, nil, nil)
        #expect(result == SQLITE_OK, "\(result)")
        sqlite3_close(database)

        try files.moveItem(at: old, to: new)
        #expect(files.changeCurrentDirectoryPath(new.path))
        let core = try await store(in: new).open(session)
        let found = try await core.getOrFetchCoverArt(coverArtId: "c", size: 600)
        #expect(try Data(contentsOf: URL(filePath: found)) == Data("cover".utf8))
        try await core.shutdown()
    }

    /// What the app relies on: the core frees the file of a removed heart only when something is pinned again.
    @Test func aRemovedHeartFreesItsFileAfterPinningAgain() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await store.open(session).shutdown()
        let library = store.data.appending(path: "library.sqlite")
        func change(_ sql: String) throws {
            var database: OpaquePointer?
            try #require(sqlite3_open(library.path, &database) == SQLITE_OK)
            defer { sqlite3_close(database) }
            sqlite3_busy_timeout(database, 2000)
            try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK, "\(String(cString: sqlite3_errmsg(database)))")
        }
        try FileManager.default.createDirectory(at: store.data.appending(path: "Audio"), withIntermediateDirectories: true)
        for (id, album) in [("a", "x"), ("b", "y"), ("c", "x")] {
            let file = "\(UUID().uuidString).mp3"
            try Data("song".utf8).write(to: store.data.appending(path: "Audio/\(file)"))
            try change("""
                INSERT INTO tracks (id, title, artist_name, album_id, album_name, starred, updated_at)
                VALUES ('\(id)', '\(id)', 'Artist', '\(album)', '\(album)', \(id == "c" ? 0 : 1), 0);
                INSERT INTO offline_downloads
                (track_id, local_path, format, size_bytes, pinned, downloaded_at, last_accessed_at)
                VALUES ('\(id)', 'content://soulbeet-ios/\(file)', 'mp3', 4, 0, 0, 0);
                """)
        }
        let core = try await store.open(session)
        _ = try await core.pin(target: .album(id: "x"))
        _ = try await core.pin(target: .starred)
        _ = try await core.clearUnpinnedCache()
        #expect(try await Set(core.listOfflineTracks().map(\.trackId)) == ["a", "b", "c"])
        // Both hearts go. The album still keeps "a".
        try change("UPDATE tracks SET starred = 0;")
        _ = try await core.pin(target: .starred)
        _ = try await core.clearUnpinnedCache()
        #expect(try await Set(core.listOfflineTracks().map(\.trackId)) == ["a", "c"])
        try await core.shutdown()
    }

    @Test func theAppKeepsARelativePathForCovers() {
        #expect(CoreStore().artwork.relativePath == "Artwork")
        #expect(CoreStore().artwork.absoluteURL.path == URL.cachesDirectory.appending(path: "Artwork").path)
    }

    @Test func keepsADamagedLibrary() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: store.data, withIntermediateDirectories: true)
        let library = store.data.appending(path: "library.sqlite")
        let damaged = Data(repeating: 7, count: 8192)
        try damaged.write(to: library)
        await #expect(throws: (any Error).self) { _ = try await store.open(session) }
        #expect(try Data(contentsOf: library) == damaged)
    }
}
