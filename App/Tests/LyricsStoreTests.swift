import Foundation
import SoulbeetCore
import Synchronization
import Testing

@testable import Soulbeet

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LyricsStoreTests {
    private static func text(_ words: String) -> String { #"[{"synced":false,"lines":[{"text":"\#(words)"}]}]"# }

    private func start() async throws -> (ServerBench, LyricsStore) {
        let bench = try await ServerBench()
        bench.replies["/api/client/lyrics"] = Self.text("Hello")
        return (bench, LyricsStore(reader: bench.reader))
    }

    private func words(_ store: LyricsStore) -> [String]? {
        if case .found(let lyrics) = store.state { lyrics.lines.map(\.text) } else { nil }
    }

    @Test func asksForTheSong() async throws {
        let (bench, store) = try await start()
        var song = FfiTrack.fake("a")
        song.title = "A & B"
        await store.show(song)
        #expect(words(store) == ["Hello"])
        let query = bench.server.requests.last?.url.query(percentEncoded: true) ?? ""
        #expect(query.contains("song_id=a") && query.contains("title=A%20%26%20B") && query.contains("artist="))
    }

    @Test func theOldSongsAnswerIsDropped() async throws {
        let (bench, store) = try await start()
        bench.replies["/api/client/lyrics"] = Self.text("Old")
        let old = Task { await store.show(.fake("a")) }
        while bench.server.requests.isEmpty { await Task.yield() }
        bench.replies["/api/client/lyrics"] = Self.text("New")
        await store.show(.fake("b"))
        await old.value
        #expect(words(store) == ["New"])
    }

    /// The player can go on while the page is closed.
    @Test func anotherSongsLyricsAreNeverShown() async throws {
        let (_, store) = try await start()
        await store.show(.fake("a"))
        #expect(store.state(of: "a") == store.state && store.state(of: "b") == .loading)
    }

    @Test func asksOnceForASong() async throws {
        let (bench, store) = try await start()
        await store.show(.fake("a"))
        bench.replies["/api/client/lyrics"] = "[]"
        await store.show(.fake("b"))
        #expect(store.state == .missing)
        await store.show(.fake("a"))
        #expect(words(store) == ["Hello"])
        await store.show(.fake("b"))
        #expect(store.state == .missing && bench.server.requests.count == 2)
    }

    @Test func tellsWhyThereIsNothing() async throws {
        let (bench, store) = try await start()
        bench.connection.settings.isOfflineOnly = true
        await store.show(.fake("a"))
        #expect(store.state == .failed("Go online to see lyrics."))
        bench.connection.settings.isOfflineOnly = false
        bench.replies.set("/api/client/lyrics", .init(status: 500))
        await store.retry()
        #expect(store.state == .failed("The server answered with error 500."))
        bench.replies["/api/client/lyrics"] = Self.text("Hello")
        await store.retry()
        #expect(words(store) == ["Hello"])
    }

    @Test func forgetsTheOldAccount() async throws {
        let (bench, store) = try await start()
        await store.show(.fake("a"))
        store.close()
        await store.show(.fake("a"))
        #expect(bench.server.requests.count == 2)
    }
}
