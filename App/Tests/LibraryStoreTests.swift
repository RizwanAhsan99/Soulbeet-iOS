import SoulbeetCore
import Testing

@testable import Soulbeet

@MainActor
struct LibraryStoreTests {
    private let core = FakeCore()
    private var library: LibraryStore { LibraryStore { [core] in core } }

    @Test func keepsTheOrderOfTheIDsAndLeavesOutUnknownOnes() async throws {
        core.answers.songs = [.fake("a"), .fake("b"), .fake("c")]
        let songs = try await library.songs(ids: ["c", "gone", "a", "c"])
        #expect(songs.map(\.id) == ["c", "a", "c"])
    }

    @Test func searchesOnlyThePhone() async throws {
        _ = try await library.search("  blue ")
        #expect(core.journal.all == ["search blue"])
    }

    @Test(arguments: ["", "   "])
    func blankSearchAsksNothing(text: String) async throws {
        let found = try await library.search(text)
        #expect(found.localTracks.isEmpty && core.journal.all.isEmpty)
    }

    @Test func pagesHold500Songs() async throws {
        _ = try await library.songs(sort: .title, ascending: true, page: 2)
        #expect(core.journal.all == ["songs 1000+500"])
    }

    @Test func withoutALibraryThereIsNothing() async throws {
        let library = LibraryStore { nil }
        let songs = try await library.songs(ids: ["a"])
        let albums = try await library.albums()
        #expect(songs.isEmpty && albums.isEmpty)
    }
}
