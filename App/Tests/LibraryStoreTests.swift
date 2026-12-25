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

    /// Navidrome has pages only for the artists of albums. A guest's name leads to the album's artist.
    @Test func aGuestLeadsToTheArtistOfTheAlbum() async throws {
        core.answers.artists = [
            FfiArtist(
                id: "logic", name: "Logic", albumCount: 1, coverArtId: nil, starred: false, musicbrainzId: nil,
                updatedAt: 0)
        ]
        core.answers.albums = [
            FfiAlbum(
                id: "everybody", name: "Everybody", artistId: "logic", artistName: "Logic", year: nil, genre: nil,
                songCount: 1, durationSecs: 200, coverArtId: nil, starred: false, createdAt: nil, updatedAt: 0)
        ]
        let own = try await library.artist(id: "logic", albumID: "everybody")
        let guest = try await library.artist(id: "logic and guests", albumID: "everybody")
        let unknown = try await library.artist(id: "guest", albumID: nil)
        #expect(own?.artist.id == "logic" && own?.albums.count == 1)
        #expect(guest?.artist.id == "logic" && guest?.albums.count == 1)
        #expect(unknown == nil)
    }
}
