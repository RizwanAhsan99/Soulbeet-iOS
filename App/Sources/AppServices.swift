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

    private var hasSongs = false
    private var downloaded: Set<String> = []

    init() {
        let session = SessionService()
        self.session = session
        sync = SyncService(session: session)
        signIn = SignInModel(session: session)
        library = LibraryStore { session.core }
        artwork = ArtworkStore { session.core }
    }

    /// Whether the library was here before, so that an empty list means there is nothing to show.
    var hasSynced: Bool { hasSongs || sync.lastSync != nil }
    var isOffline: Bool { !connection.isOnline || sync.status == .offline }
    func isOutOfReach(_ song: FfiTrack) -> Bool { isOffline && !downloaded.contains(song.id) }

    /// Call at the start and after every sync.
    func libraryChanged() async {
        artwork.librarySynced()
        downloaded = (try? await library.downloadedIDs()) ?? []
        hasSongs = await library.hasSongs()
    }
}
