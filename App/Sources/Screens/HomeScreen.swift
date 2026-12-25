import SoulbeetCore
import SwiftUI

struct HomeScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var home: HomeContent?
    @State private var error: String?
    @State private var isShowingSettings = false
    @State private var isSigningIn = false
    @ScaledMetric(relativeTo: .subheadline) private var cardSide: CGFloat = 140

    private struct Request: Equatable {
        let moment: AppServices.Moment
        let places: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if StatusNotes.isNeeded(services) {
                    VStack(alignment: .leading, spacing: 12) { StatusNotes(isSigningIn: $isSigningIn) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 20))
                        .padding(.horizontal, 16)
                }
                if let home {
                    if !home.tiles.isEmpty { jumpBackIn(home.tiles) }
                    if !home.albums.isEmpty {
                        row("Recently Added", all: .albums) {
                            ForEach(home.albums, id: \.id) { AlbumCard(album: $0, side: min(cardSide, 220)) }
                        }
                    }
                    if !home.playlists.isEmpty {
                        row("Playlists", all: .playlists) {
                            ForEach(home.playlists, id: \.id) { PlaylistCard(playlist: $0, side: min(cardSide, 220)) }
                        }
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .overlay {
            if let error {
                ContentUnavailableView("Could Not Read Your Library", systemImage: "exclamationmark.triangle",
                    description: Text(error))
            } else if home?.isEmpty == true {
                NothingHere(text: "Your Library Is Empty", icon: "music.note.house")
            }
        }
        .navigationTitle("Home")
        .toolbar { Button("Settings", systemImage: "gearshape") { isShowingSettings = true } }
        .refreshable { await services.sync.syncNow() }
        .task(id: Request(moment: services.moment, places: services.recorder.version)) {
            do {
                let new = try await services.library.home()
                guard !Task.isCancelled else { return }
                home = new
                error = nil
            } catch {
                if home == nil { self.error = plainText(error) }
            }
        }
        .sheet(isPresented: $isShowingSettings) { SettingsScreen(account: account) }
        .signInAgain(isPresented: $isSigningIn, account: account)
    }

    private func jumpBackIn(_ tiles: [FfiResumeTile]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Jump Back In").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: textSize.isAccessibilitySize ? 1 : 2),
                spacing: 12
            ) {
                // The place moves on while music plays, but it stays the same tile.
                ForEach(tiles, id: \.collection) { ResumeTile(tile: $0) }
            }
        }
        .padding(.horizontal, 16)
    }

    /// Large text needs the whole width.
    private var heading: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
    }

    private func row(_ title: LocalizedStringKey, all: Route, @ViewBuilder cards: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if !textSize.isAccessibilitySize { Spacer() }
                NavigationLink(value: all) { Text("See All").frame(minWidth: 44, minHeight: 44).contentShape(.rect) }
                    .accessibilityLabel(Text("See All, ") + Text(title))
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) { cards() }.padding(.horizontal, 16)
            }
        }
    }
}

private struct ResumeTile: View {
    let tile: FfiResumeTile
    @Environment(AppServices.self) private var services
    @Environment(Navigator.self) private var navigator
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isDimmed = services.isOffline && !services.downloads.songIDs.contains(tile.songId)
        Button { services.resume(tile) } label: {
            HStack(spacing: 10) {
                CoverView(id: tile.coverArtId, side: 52, icon: tile.playlist ? "music.note.list" : "square.stack")
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.title).font(.subheadline.weight(.medium)).lineLimit(textSize.isAccessibilitySize ? 3 : 2)
                    Text(tile.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(6)
            .frame(minHeight: 64)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .opacity(isDimmed ? 0.4 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isDimmed ? "Not on your iPhone" : "Continues where you stopped")
        .contextMenu {
            if tile.playlist {
                Button("Go to Playlist", systemImage: "music.note.list") {
                    navigator.open(.playlist(id: tile.collectionId, name: tile.title))
                }
            } else {
                Button("Go to Album", systemImage: "square.stack") { navigator.open(.album(id: tile.collectionId)) }
            }
        }
    }
}

struct AlbumCard: View {
    let album: FfiAlbum
    let side: CGFloat

    var body: some View {
        Card(
            route: .album(id: album.id), cover: album.coverArtId, icon: "square.stack", title: album.name,
            subtitle: album.artistName, side: side)
    }
}

private struct PlaylistCard: View {
    let playlist: FfiPlaylist
    let side: CGFloat

    var body: some View {
        Card(
            route: .playlist(id: playlist.id, name: playlist.name), cover: playlist.coverArtId, icon: "music.note.list",
            title: playlist.name, subtitle: songCount(Int(playlist.songCount)), side: side)
    }
}

private struct Card: View {
    let route: Route
    let cover: String?
    let icon: String
    let title: String
    let subtitle: String
    let side: CGFloat

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 2) {
                CoverView(id: cover, side: side, icon: icon).padding(.bottom, 4)
                Text(title).font(.subheadline.weight(.medium)).lineLimit(2)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            .frame(width: side, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

extension FfiResumeTile {
    fileprivate var collection: String { (playlist ? "playlist:" : "album:") + collectionId }
}
