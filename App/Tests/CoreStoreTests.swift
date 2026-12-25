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

    @Test(arguments: [nil, 8_589_934_592] as [UInt64?])
    func opensWithTheSavedLimit(saved: UInt64?) async throws {
        let name = folder.lastPathComponent
        defer {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults().removePersistentDomain(forName: name)
        }
        if let saved { UserDefaults(suiteName: name)?.set(saved, forKey: "storageLimit") }
        var store = store
        store.settings = name
        let core = try await store.open(session)
        #expect(try await core.cachePolicy().maxBytes == saved ?? 4_294_967_296)
        try await core.shutdown()
    }

    /// What the app relies on: the core changes the library on the phone before it reaches the server.
    @Test(arguments: [true, false])
    func aDiscoverySongIsKeptOrDroppedAtOnce(keeps: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await store.open(session).shutdown()
        var database: OpaquePointer?
        try #require(sqlite3_open(store.data.appending(path: "library.sqlite").path, &database) == SQLITE_OK)
        let rows = """
            INSERT INTO tracks (id, title, artist_name, album_name, is_discovery, updated_at)
            VALUES ('a', 'Song', 'Artist', 'Album', 1, 0);
            INSERT INTO discovery_tracks (id, song_id, artist, title, status, updated_at)
            VALUES ('pick', 'a', 'Artist', 'Song', 'pending', 0);
            """
        #expect(sqlite3_exec(database, rows, nil, nil, nil) == SQLITE_OK)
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
