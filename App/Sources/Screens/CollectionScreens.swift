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
                        AlbumCard(album: album, side: side)
                    }
                }
                .padding(16)
            }
        }
    }
}

struct AlbumsList: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(emptyText: "No Albums", emptyIcon: "square.stack", load: services.library.albums, isEmpty: \.isEmpty) {
            AlbumGrid(albums: $0)
        }
    }
}

struct ArtistRow: View {
    let artist: FfiArtist

    var body: some View {
        NavigationLink(value: Route.artist(id: artist.id)) {
            HStack(spacing: 12) {
                CoverView(id: artist.coverArtId, side: 44, icon: "music.mic").clipShape(.circle)
                Text(artist.name).role(.body).foregroundStyle(Palette.text)
            }
        }
    }
}

struct ArtistsList: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        Loaded(emptyText: "No Artists", emptyIcon: "music.mic", load: services.library.artists, isEmpty: \.isEmpty) { artists in
            PlainList { ForEach(artists, id: \.id) { ArtistRow(artist: $0) } }
        }
    }
}

struct SongsList: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let order = services.choices.order(of: .songs)
        Loaded(
            emptyText: "No Songs", emptyIcon: "music.note", order: order, load: { try await services.library.songs(by: order) },
            isEmpty: \.isEmpty
        ) { songs in
            PlainList {
                PlayRow(songs: songs)
                SongRows(songs: songs)
            }
            .pageActions { SortMenu(list: .songs) }
        }
    }
}

struct PlaylistsList: View {
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// The pinned ones have handles. Dragging without them would open the menu of the row and choose something in it.
    @State private var isArranging = false

    var body: some View {
        let pins = services.choices.pinnedPlaylists
        Loaded(
            emptyText: "No Playlists", emptyIcon: "music.note.list", load: services.library.playlists, isEmpty: \.isEmpty
        ) { playlists in
            // Without those that are not in the library now.
            let shownPins = pins.filter { id in playlists.contains { $0.id == id } }
            let canArrange = shownPins.count > 1
            let all = pinnedFirst(playlists, pins: pins)
            PlainList {
                // iOS takes a row back that is dropped among those that cannot move, so they are gone meanwhile.
                ForEach(isArranging ? Array(all.prefix(shownPins.count)) : all, id: \.id) { playlist in
                    let isPinned = pins.contains(playlist.id)
                    NavigationLink(value: Route.playlist(id: playlist.id, name: playlist.name)) {
                        NamedRow(
                            cover: playlist.coverArtId, icon: "music.note.list", name: playlist.name,
                            detail: songCount(Int(playlist.songCount)), side: 52, isPinned: isPinned)
                    }
                    .swipeActions(edge: .leading) { pinButton(playlist.id, isPinned: isPinned).tint(Palette.surfaceHighest) }
                    .contextMenu {
                        if !isArranging {
                            pinButton(playlist.id, isPinned: isPinned)
                            if isPinned, canArrange { arrangeButton }
                        }
                    }
                    .navigationLinkIndicatorVisibility(isArranging ? .hidden : .automatic)
                    .moveDisabled(!isArranging)
                }
                .onMove { services.choices.arrangePins(moved(shownPins, from: $0, to: $1)) }
            }
            .animation(reducesMotion ? nil : .snappy, value: pins)
            .environment(\.editMode, .constant(isArranging ? .active : .inactive))
            .pageActions {
                if isArranging {
                    Button("Done") { arrange(false) }
                } else if canArrange {
                    Menu("More", systemImage: "ellipsis") { arrangeButton }
                }
            }
            // One may be deleted on the server meanwhile.
            .onChange(of: canArrange) { if !canArrange { arrange(false) } }
        }
    }

    private var arrangeButton: some View {
        Button("Rearrange Pins", systemImage: "line.3.horizontal") { arrange(true) }
    }

    private func arrange(_ on: Bool) { withAnimation(reducesMotion ? nil : .snappy) { isArranging = on } }

    private func pinButton(_ id: String, isPinned: Bool) -> some View {
        Button(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin") {
            services.choices.setPinned(!isPinned, playlist: id)
        }
    }
}

/// A cover with a name and something about it.
struct NamedRow: View {
    let cover: String?
    let icon: String
    let name: String
    let detail: String?
    var side: CGFloat = 44
    var isPinned = false
    @ScaledMetric(relativeTo: .footnote) private var pinSize: CGFloat = 11
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(spacing: 12) {
            // Large text needs the whole width.
            if !textSize.isAccessibilitySize { CoverView(id: cover, side: side, icon: icon) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).role(.body).foregroundStyle(Palette.text)
                if isPinned || detail != nil {
                    HStack(spacing: 6) {
                        if isPinned {
                            Image(systemName: "pin.fill").font(.system(size: pinSize)).foregroundStyle(Palette.green)
                                .accessibilityLabel("Pinned")
                        }
                        if let detail { Text(detail).role(.small).foregroundStyle(Palette.textSecondary) }
                    }
                }
            }
        }
    }
}

struct FavoritesList: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let order = services.choices.order(of: .favorites)
        Loaded(
            emptyText: "No Favorites", emptyIcon: "heart", order: order,
            load: { await sortedAside(try await services.library.favorites(), by: order, given: .newestFirst) }, isEmpty: \.isEmpty
        ) { songs in
            PlainList {
                PlayRow(songs: songs)
                SongRows(songs: songs)
            }
            .pageActions { SortMenu(list: .favorites) }
        }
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

/// Starts a list. With `download`, for an album or playlist, there is also a button for that.
struct PlayRow: View {
    let songs: [FfiTrack]
    var playlist: String?
    var download: (target: FfiPinTarget, name: String)?
    @Environment(AppServices.self) private var services

    var body: some View {
        HStack(spacing: 12) {
            if let download {
                shuffle
                DownloadButton(target: download.target, name: download.name).font(.system(size: 20)).modifier(RoundButton())
                Spacer()
            } else {
                ListLength(songs: songs)
                Spacer()
                shuffle
            }
            Button { services.play(songs, playlist: playlist) } label: { PlayCircle(size: 56) }.accessibilityLabel("Play")
        }
        // Without it, a row of a list is one button.
        .buttonStyle(.borderless)
        .listRowSeparator(.hidden)
        .disabled(songs.isEmpty)
    }

    private var shuffle: some View {
        Button { services.play(songs, shuffled: true, playlist: playlist) } label: {
            Image(systemName: "shuffle").font(.system(size: 18, weight: .medium))
        }
        .modifier(RoundButton())
        .accessibilityLabel("Shuffle")
    }
}

struct RoundButton: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(Palette.text).frame(width: 48, height: 48).background(Palette.surfaceHigh, in: .circle)
    }
}

private struct ListLength: View {
    let songs: [FfiTrack]

    var body: some View {
        Text(listLength(count: songs.count, seconds: songs.reduce(0) { $0 + $1.durationSecs }))
            .role(.mono).foregroundStyle(Palette.textSecondary)
    }
}

extension View {
    /// In the bar at the top.
    fileprivate func queueMenu(_ songs: [FfiTrack], sorted list: SortedList? = nil) -> some View {
        pageActions {
            Menu("More", systemImage: "ellipsis") {
                QueueActions(songs: songs)
                if let list { SortOptions(list: list) }
            }
        }
    }
}

private struct PageHeader: View {
    let title: String
    let subtitle: String?
    let coverID: String?
    let icon: String
    let songs: [FfiTrack]
    var mix: FfiPlaylist?

    var body: some View {
        VStack(spacing: 6) {
            CoverView(id: coverID, side: 220, icon: icon).padding(.bottom, 8)
            if let mix, let tag = mixTag(mix) {
                let style = mixStyle(mix.slug ?? "")
                Tag(text: tag, color: style.tag, fill: style.tagFill).accessibilityLabel(tag.capitalized)
            }
            Text(title).role(.titleLarge).foregroundStyle(Palette.text)
            if let subtitle, !subtitle.isEmpty { Text(subtitle).role(.body).foregroundStyle(Palette.textSecondary) }
            ListLength(songs: songs)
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
                PlainList {
                    PageHeader(
                        title: found.album.name, subtitle: subtitle(found.album), coverID: found.album.coverArtId,
                        icon: "square.stack", songs: found.songs)
                    PlayRow(songs: found.songs, download: (.album(id: found.album.id), found.album.name))
                    let discs = Dictionary(grouping: found.songs) { $0.discNumber ?? 1 }.sorted { $0.key < $1.key }
                    ForEach(discs, id: \.key) { disc in
                        Section {
                            SongRows(
                                songs: disc.value, showsNumbers: true, whole: found.songs,
                                start: found.songs.count { ($0.discNumber ?? 1) < disc.key })
                        } header: {
                            if discs.count > 1 { ListHeading("Disc \(disc.key)") }
                        }
                    }
                }
                .queueMenu(found.songs)
            }
        }
        .pageTop("")
    }

    private func subtitle(_ album: FfiAlbum) -> String {
        [album.artistName, album.year.flatMap { $0 > 0 ? "\($0)" : nil }].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ArtistScreen: View {
    let id: String
    let albumID: String?
    @Environment(AppServices.self) private var services
    @State private var name = ""

    var body: some View {
        Loaded(
            emptyText: "This Artist Is No Longer in Your Library", emptyIcon: "music.mic",
            load: { try await services.library.artist(id: id, albumID: albumID) }, isEmpty: { $0 == nil }
        ) { found in
            if let found {
                AlbumGrid(albums: found.albums).onAppear { name = found.artist.name }
            }
        }
        .pageTop(name)
    }
}

struct PlaylistScreen: View {
    let id: String
    let name: String
    @Environment(AppServices.self) private var services
    /// The header has the name, too.
    @State private var hasHeader = false

    var body: some View {
        Loaded(
            emptyText: "No Songs in This Playlist", emptyIcon: "music.note.list",
            order: services.choices.chosen(for: .playlist(id: id, isMix: false)),
            load: { try await services.library.playlist(id: id) }, isEmpty: \.songs.isEmpty
        ) { playlist, songs in
            PlainList {
                PageHeader(
                    title: playlist?.name ?? name, subtitle: shownComment(playlist?.comment), coverID: playlist?.coverArtId,
                    icon: "music.note.list", songs: songs, mix: playlist)
                PlayRow(songs: songs, playlist: id, download: (.playlist(id: id), playlist?.name ?? name))
                SongRows(songs: songs, playlist: id)
            }
            .queueMenu(songs, sorted: .playlist(id: id, isMix: playlist?.isMix ?? false))
            .onAppear { hasHeader = true }
            .onDisappear { hasHeader = false }
        }
        .pageTop(hasHeader ? "" : name)
    }
}
