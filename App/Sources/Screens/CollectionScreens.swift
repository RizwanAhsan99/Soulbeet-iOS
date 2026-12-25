import SoulbeetCore
import SwiftUI

struct AlbumGrid: View {
    let albums: [FfiAlbum]
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 150

    var body: some View {
        GeometryReader { space in
            let inner = space.size.width - 32
            let columns = max(1, Int((inner + 16) / (width + 16)))
            let side = max(0, (inner - CGFloat(columns - 1) * 16) / CGFloat(columns))
            ScrollView {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(side), spacing: 16, alignment: .top), count: columns),
                    spacing: 20
                ) {
                    ForEach(albums, id: \.id) { album in
                        NavigationLink(value: Route.album(id: album.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                CoverView(id: album.coverArtId, side: side, icon: "square.stack")
                                    .padding(.bottom, 4)
                                Text(album.name).font(.subheadline.weight(.medium)).lineLimit(2)
                                Text(album.artistName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .multilineTextAlignment(.leading)
                            .frame(width: side, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(16)
            }
        }
    }
}

struct AlbumsScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(emptyText: "No Albums", emptyIcon: "square.stack", load: services.library.albums, isEmpty: \.isEmpty) {
            AlbumGrid(albums: $0)
        }
        .navigationTitle("Albums")
    }
}

struct ArtistRow: View {
    let artist: FfiArtist

    var body: some View {
        NavigationLink(value: Route.artist(id: artist.id)) {
            HStack(spacing: 12) {
                CoverView(id: artist.coverArtId, side: 44, icon: "music.mic").clipShape(.circle)
                Text(artist.name)
            }
        }
    }
}

struct ArtistsScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(emptyText: "No Artists", emptyIcon: "music.mic", load: services.library.artists, isEmpty: \.isEmpty) {
            List($0, id: \.id) { ArtistRow(artist: $0) }.listStyle(.plain)
        }
        .navigationTitle("Artists")
    }
}

struct SongsScreen: View {
    private enum Order: String, CaseIterable {
        case title = "Title"
        case artist = "Artist"
        case recent = "Recently Added"

        var sort: FfiTrackSort {
            switch self {
            case .title: .title
            case .artist: .artist
            case .recent: .recentlyAdded
            }
        }
    }

    @Environment(AppServices.self) private var services
    @AppStorage("songOrder") private var order = Order.title

    var body: some View {
        Loaded(emptyText: "No Songs", emptyIcon: "music.note", load: allSongs, isEmpty: \.isEmpty) { songs in
            List {
                PlayButtons(songs: songs)
                SongRows(songs: songs)
            }
            .listStyle(.plain)
        }
        // A new order starts at the top again.
        .id(order)
        .navigationTitle("Songs")
        .toolbar {
            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                Picker("Sort", selection: $order) {
                    ForEach(Order.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                }
            }
        }
    }

    private func allSongs() async throws -> [FfiTrack] {
        var songs: [FfiTrack] = []
        var page = 0
        while true {
            let next = try await services.library.songs(sort: order.sort, ascending: order != .recent, page: page)
            songs += next.tracks
            page += 1
            if next.tracks.isEmpty || songs.count >= next.totalCount { return songs }
        }
    }
}

struct PlaylistsScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(
            emptyText: "No Playlists", emptyIcon: "music.note.list", load: services.library.playlists, isEmpty: \.isEmpty
        ) {
            List($0, id: \.id) { playlist in
                NavigationLink(value: Route.playlist(id: playlist.id, name: playlist.name)) {
                    HStack(spacing: 12) {
                        CoverView(id: playlist.coverArtId, side: 56, icon: "music.note.list")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name)
                            Text(songCount(Int(playlist.songCount))).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle("Playlists")
    }
}

struct FavoritesScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(emptyText: "No Favorites", emptyIcon: "heart", load: services.library.favorites, isEmpty: \.isEmpty) {
            songs in
            List {
                PlayButtons(songs: songs)
                SongRows(songs: songs)
            }
            .listStyle(.plain)
        }
        .navigationTitle("Favorites")
    }
}

/// A playlist can hold a song twice, so the place in the list is part of the identity.
struct SongRows: View {
    let songs: [FfiTrack]
    var showsNumbers = false
    /// When this is a part of a longer list: that list, and where this part begins.
    var whole: [FfiTrack]?
    var start = 0
    var playlist: String?
    @Environment(AppServices.self) private var services

    var body: some View {
        ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
            SongRow(song: song, lead: showsNumbers ? .number(song.trackNumber) : .cover) {
                services.play(whole ?? songs, at: start + index, playlist: playlist)
            }
        }
    }
}

struct PlayButtons: View {
    let songs: [FfiTrack]
    var playlist: String?
    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout =
            textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Button { services.play(songs, playlist: playlist) } label: {
                Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            Button { services.play(songs, shuffled: true, playlist: playlist) } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .listRowSeparator(.hidden)
        .disabled(songs.isEmpty)
    }
}

extension View {
    /// In the bar at the top.
    fileprivate func collectionActions(_ target: FfiPinTarget, name: String, songs: [FfiTrack]) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                DownloadButton(target: target, name: name)
                Menu("More", systemImage: "ellipsis") { QueueActions(songs: songs) }
            }
        }
    }
}

private struct PageHeader: View {
    let title: String
    let subtitle: String?
    let coverID: String?
    let icon: String

    var body: some View {
        VStack(spacing: 6) {
            CoverView(id: coverID, side: 220, icon: icon).padding(.bottom, 6)
            Text(title).font(.title2.bold())
            if let subtitle { Text(subtitle).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct AlbumScreen: View {
    let id: String
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(
            emptyText: "This Album Is No Longer in Your Library", emptyIcon: "square.stack",
            load: { try await services.library.album(id: id) }, isEmpty: { $0 == nil }
        ) { found in
            if let found {
                List {
                    PageHeader(
                        title: found.album.name, subtitle: subtitle(found.album), coverID: found.album.coverArtId,
                        icon: "square.stack")
                    PlayButtons(songs: found.songs)
                    let discs = Dictionary(grouping: found.songs) { $0.discNumber ?? 1 }.sorted { $0.key < $1.key }
                    ForEach(discs, id: \.key) { disc in
                        Section {
                            SongRows(
                                songs: disc.value, showsNumbers: true, whole: found.songs,
                                start: found.songs.count { ($0.discNumber ?? 1) < disc.key })
                        } header: {
                            if discs.count > 1 { Text("Disc \(disc.key)") }
                        }
                    }
                }
                .listStyle(.plain)
                .collectionActions(.album(id: found.album.id), name: found.album.name, songs: found.songs)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func subtitle(_ album: FfiAlbum) -> String {
        [album.artistName, album.year.flatMap { $0 > 0 ? "\($0)" : nil }].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ArtistScreen: View {
    let id: String
    let albumID: String?
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(
            emptyText: "This Artist Is No Longer in Your Library", emptyIcon: "music.mic",
            load: { try await services.library.artist(id: id, albumID: albumID) }, isEmpty: { $0 == nil }
        ) { found in
            if let found {
                AlbumGrid(albums: found.albums).navigationTitle(found.artist.name)
            }
        }
    }
}

struct PlaylistScreen: View {
    let id: String
    let name: String
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(
            emptyText: "No Songs in This Playlist", emptyIcon: "music.note.list",
            load: { try await services.library.songs(ofPlaylist: id) }, isEmpty: \.isEmpty
        ) { songs in
            List {
                PlayButtons(songs: songs, playlist: id)
                SongRows(songs: songs, playlist: id)
            }
            .listStyle(.plain)
            .collectionActions(.playlist(id: id), name: name, songs: songs)
        }
        .navigationTitle(name)
    }
}
