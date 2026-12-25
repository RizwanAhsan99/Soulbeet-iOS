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
    let downloads: DownloadService
    let player: PlayerService
    private let keeper: QueueKeeper
    private let controls: SystemControls

    private var hasSongs = false

    init() {
        let session = SessionService()
        self.session = session
        sync = SyncService(session: session)
        signIn = SignInModel(session: session)
        library = LibraryStore { session.core }
        artwork = ArtworkStore { session.core }
        let downloads = DownloadService(session: session, connection: connection, library: library)
        self.downloads = downloads
        player = PlayerService(session: session, sync: sync, library: library, connection: connection)
        let reporter = PlayReporter(player: player) { session.core }
        keeper = QueueKeeper(player: player, reporter: reporter, library: library) { session.core }
        controls = SystemControls(player: player, artwork: artwork)
        player.isDownloaded = { downloads.songIDs.contains($0) }
        follow({ [connection] in connection.isOnline }) { [sync] isOnline in if isOnline { sync.syncSoon() } }
        session.beforeClosing = { [keeper] in
            downloads.stop()
            await keeper.close()
        }
    }

    /// Whether the library was here before, so that an empty list means there is nothing to show.
    var hasSynced: Bool { hasSongs || sync.lastSync != nil }
    var isOffline: Bool { player.isOffline }
    func isOutOfReach(_ song: FfiTrack) -> Bool { isOffline && !downloads.songIDs.contains(song.id) }

    /// Without an index, it begins with the first song that can play.
    func play(_ songs: [FfiTrack], at index: Int? = nil, shuffled: Bool = false) {
        guard !songs.isEmpty else { return }
        if let index, isOutOfReach(songs[index]) { return player.tell("This song is not on your iPhone.") }
        guard let index = index ?? songs.firstIndex(where: { !isOutOfReach($0) }) else {
            return player.tell("These songs are not on your iPhone.")
        }
        Task { await player.play(songs, at: index, shuffled: shuffled) }
    }

    func download(_ target: FfiPinTarget) {
        Task {
            do {
                try await downloads.download(target)
                if !connection.isOnline {
                    player.tell("Downloads when there is a connection.")
                } else if connection.isLimited, !downloads.usesMobileData {
                    player.tell("Downloads wait for Wi-Fi. Library > Downloaded can change that.")
                }
            } catch {
                player.tell(plainText(error))
            }
        }
    }

    func removeDownload(_ target: FfiPinTarget) {
        Task { do { try await downloads.remove(target) } catch { player.tell(plainText(error)) } }
    }

    func screenChanged(isOnScreen: Bool) {
        sync.screenChanged(isOnScreen: isOnScreen)
        downloads.screenChanged(isOnScreen: isOnScreen)
        if !isOnScreen { keeper.save() }
    }

    /// Call when a library was opened.
    func libraryOpened() async { await keeper.restore() }

    /// Call at the start and after every sync.
    func libraryChanged() async {
        artwork.librarySynced()
        await downloads.refresh()
        hasSongs = await library.hasSongs()
        await player.libraryChanged()
    }
}
