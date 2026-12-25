import SwiftUI

/// The pages that can be opened from more than one place.
enum Route: Hashable {
    case albums, artists, songs, playlists, favorites, downloaded
    case album(id: String)
    /// From a song, with its album: not every artist of a song has a page.
    case artist(id: String, albumID: String? = nil)
    case playlist(id: String, name: String)
}

@MainActor
@Observable
final class Navigator {
    enum Area { case home, library, search }
    var area = Area.home
    var homePath: [Route] = []
    var libraryPath: [Route] = []
    var searchPath: [Route] = []

    /// In the tab that is open.
    func open(_ route: Route) {
        switch area {
        case .home: homePath.append(route)
        case .library: libraryPath.append(route)
        case .search: searchPath.append(route)
        }
    }
}

struct MainScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @State private var navigator = Navigator()
    @State private var isShowingPlayer = false

    var body: some View {
        TabView(selection: $navigator.area) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                NavigationStack(path: $navigator.homePath) {
                    HomeScreen(account: account).routes()
                }
                .aboveTabs { isShowingPlayer = true }
            }
            Tab("Library", systemImage: "square.stack.fill", value: .library) {
                NavigationStack(path: $navigator.libraryPath) {
                    LibraryScreen(account: account).routes()
                }
                .aboveTabs { isShowingPlayer = true }
            }
            Tab("Search", systemImage: "magnifyingglass", value: .search, role: .search) {
                NavigationStack(path: $navigator.searchPath) {
                    SearchScreen().routes()
                }
                .aboveTabs { isShowingPlayer = true }
            }
        }
        .miniPlayer(isShown: services.player.queue.current != nil) { isShowingPlayer = true }
        .sheet(isPresented: $isShowingPlayer) {
            NowPlayingScreen { route in
                isShowingPlayer = false
                navigator.open(route)
            }
        }
        .onChange(of: services.player.notice) {
            if let notice = services.player.notice { AccessibilityNotification.Announcement(notice).post() }
        }
        .onChange(of: services.edits.dropped?.id) {
            if let song = services.edits.dropped {
                AccessibilityNotification.Announcement(droppedText(song) + " Undo is possible for 5 seconds.").post()
            }
        }
        .editQuestions(isInFront: !isShowingPlayer)
        .environment(navigator)
        .task { await services.libraryOpened() }
        .task(id: services.sync.lastSync) { await services.libraryChanged() }
        // Another account starts at the top.
        .id(account)
    }
}

extension View {
    fileprivate func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .albums: AlbumsScreen()
            case .artists: ArtistsScreen()
            case .songs: SongsScreen()
            case .playlists: PlaylistsScreen()
            case .favorites: FavoritesScreen()
            case .downloaded: DownloadedScreen()
            case .album(let id): AlbumScreen(id: id)
            case .artist(let id, let albumID): ArtistScreen(id: id, albumID: albumID)
            case .playlist(let id, let name): PlaylistScreen(id: id, name: name)
            }
        }
    }
}
