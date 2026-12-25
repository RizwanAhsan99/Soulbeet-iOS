import Observation
import SoulbeetCore

/// Everything that lives as long as the app. Screens find it in the environment.
@MainActor
@Observable
final class AppServices {
    let session: SessionService
    let sync: SyncService
    let signIn: SignInModel
    let connection = Connection()
    let library: LibraryStore
    let artwork: ArtworkStore
    let player: PlayerService
    private let keeper: QueueKeeper
    private let controls: SystemControls

    private var hasSongs = false
    private var downloaded: Set<String> = []

    init() {
        let session = SessionService()
        self.session = session
        sync = SyncService(session: session)
        signIn = SignInModel(session: session)
        library = LibraryStore { session.core }
        artwork = ArtworkStore { session.core }
        player = PlayerService(session: session, sync: sync, library: library, connection: connection)
        let reporter = PlayReporter(player: player) { session.core }
        keeper = QueueKeeper(player: player, reporter: reporter, library: library) { session.core }
        controls = SystemControls(player: player, artwork: artwork)
        session.beforeClosing = { [keeper] in await keeper.close() }
    }

    /// Whether the library was here before, so that an empty list means there is nothing to show.
    var hasSynced: Bool { hasSongs || sync.lastSync != nil }
    var isOffline: Bool { !connection.isOnline || sync.status == .offline }
    func isOutOfReach(_ song: FfiTrack) -> Bool { isOffline && !downloaded.contains(song.id) }

    func play(_ songs: [FfiTrack], at index: Int = 0, shuffled: Bool = false) {
        guard songs.indices.contains(index) else { return }
        if !shuffled, isOutOfReach(songs[index]) { return player.tell("This song is not on your iPhone.") }
        if shuffled, songs.allSatisfy(isOutOfReach) { return player.tell("These songs are not on your iPhone.") }
        Task { await player.play(songs, at: index, shuffled: shuffled) }
    }

    func screenChanged(isOnScreen: Bool) {
        sync.screenChanged(isOnScreen: isOnScreen)
        if !isOnScreen { keeper.save() }
    }

    /// Call when a library was opened.
    func libraryOpened() async { await keeper.restore() }

    /// Call at the start and after every sync.
    func libraryChanged() async {
        artwork.librarySynced()
        downloaded = (try? await library.downloadedIDs()) ?? []
        hasSongs = await library.hasSongs()
        await player.libraryChanged()
    }
}
