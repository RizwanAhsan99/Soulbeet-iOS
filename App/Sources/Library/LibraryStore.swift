import Foundation
import SoulbeetCore

/// Reads the copy of the library on this phone. Nothing here needs a connection.
@MainActor
final class LibraryStore {
    static let pageSize = 500
    private let core: () -> (any SessionCore)?

    init(core: @escaping () -> (any SessionCore)?) { self.core = core }

    func albums() async throws -> [FfiAlbum] { try await core()?.listAlbums(artistId: nil) ?? [] }
    func artists() async throws -> [FfiArtist] { try await core()?.listArtists() ?? [] }
    func playlists() async throws -> [FfiPlaylist] { try await core()?.listPlaylists() ?? [] }
    func favorites() async throws -> [FfiTrack] { try await core()?.listStarredTracks() ?? [] }

    func songs(sort: FfiTrackSort, ascending: Bool, page: Int) async throws -> FfiTrackPage {
        try await core()?.listTracks(
            query: nil, sort: sort, ascending: ascending, offlineOnly: false, starredOnly: false,
            limit: UInt32(Self.pageSize), offset: UInt32(page * Self.pageSize))
            ?? FfiTrackPage(tracks: [], totalCount: 0)
    }

    func album(id: String) async throws -> (album: FfiAlbum, songs: [FfiTrack])? {
        guard let core = core(), let album = try await core.getAlbum(albumId: id) else { return nil }
        return (album, try await core.listTracksByAlbum(albumId: id))
    }

    /// Navidrome has pages only for the artists of albums. For the others, this is the artist of the album.
    func artist(id: String, albumID: String?) async throws -> (artist: FfiArtist, albums: [FfiAlbum])? {
        guard let core = core() else { return nil }
        var artist = try await core.getArtist(artistId: id)
        if artist == nil, let albumID, let owner = try await core.getAlbum(albumId: albumID)?.artistId {
            artist = try await core.getArtist(artistId: owner)
        }
        guard let artist else { return nil }
        return (artist, try await core.listAlbums(artistId: artist.id))
    }

    func songs(ofPlaylist id: String) async throws -> [FfiTrack] {
        try await core()?.listTracksByPlaylist(playlistId: id) ?? []
    }

    func songs(in target: FfiPinTarget) async throws -> [FfiTrack] {
        switch target {
        case .track(let id): try await songs(ids: [id])
        case .album(let id): try await core()?.listTracksByAlbum(albumId: id) ?? []
        case .playlist(let id): try await songs(ofPlaylist: id)
        default: []
        }
    }

    /// What the user keeps on this phone. The last one comes first.
    struct Kept {
        var albums: [FfiAlbum] = []
        var playlists: [FfiPlaylist] = []
        /// Only those kept by themselves.
        var songs: [FfiTrack] = []
    }

    func downloaded() async throws -> Kept {
        guard let core = core() else { return Kept() }
        let targets = try await core.listPinnedTargets().map(\.target)
        let playlists = try await core.listPlaylists()
        var kept = Kept()
        var songIDs: [String] = []
        for target in targets {
            switch target {
            case .album(let id): if let album = try await core.getAlbum(albumId: id) { kept.albums.append(album) }
            case .playlist(let id): kept.playlists += playlists.filter { $0.id == id }
            case .track(let id): songIDs.append(id)
            default: break
            }
        }
        kept.songs = try await songs(ids: songIDs)
        return kept
    }

    /// In the order given. Songs that are no longer in the library are left out.
    func songs(ids: [String]) async throws -> [FfiTrack] {
        let found = try await core()?.getTracksByIds(ids: ids) ?? []
        let songs = Dictionary(found.map { ($0.id, $0) }) { first, _ in first }
        return ids.compactMap { songs[$0] }
    }

    func search(_ text: String) async throws -> FfiSearchResults {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let core = core() else { return .empty(text) }
        return try await core.searchLocal(query: text, limit: 50)
    }

    func hasSongs() async -> Bool { (try? await core()?.libraryStats().trackCount) ?? 0 > 0 }
}

extension FfiSearchResults {
    static func empty(_ query: String) -> FfiSearchResults {
        FfiSearchResults(
            query: query, offlineOnly: false, elapsedMs: 0, localTracks: [], localAlbums: [], localArtists: [],
            onlineTracks: [], onlineAlbums: [], onlineArtists: [], remoteProvider: nil, remoteFallbackUsed: false)
    }
}
