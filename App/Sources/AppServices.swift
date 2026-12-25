import Foundation
import Observation
import SoulbeetCore

/// Everything that lives as long as the app. Screens find it in the environment.
@MainActor
@Observable
final class AppServices {
    let session: SessionService
    let sync: SyncService
    let signIn: SignInModel
    let connection: Connection
    let library: LibraryStore
    let artwork: ArtworkStore
    let downloads: DownloadService
    let player: PlayerService
    let edits: EditService
    let discoveryPlays: DiscoveryPlays
    private let keeper: QueueKeeper
    private let controls: SystemControls

    private var hasSongs = false

    init() {
        let session = SessionService()
        self.session = session
        let connection = Connection(settings: AppSettings(defaults: .standard))
        self.connection = connection
        let sync = SyncService(session: session, connection: connection)
        self.sync = sync
        signIn = SignInModel(session: session)
        library = LibraryStore { session.core }
        artwork = ArtworkStore { session.core }
        discoveryPlays = DiscoveryPlays { session.core }
        let downloads = DownloadService(session: session, connection: connection, library: library)
        self.downloads = downloads
        player = PlayerService(session: session, sync: sync, library: library, connection: connection)
        edits = EditService(library: library, tell: { [player] in player.tell($0) }) { session.core }
        edits.onDropped = { [player] id in
            player.forget(id)
            Task { await downloads.refresh() }
        }
        downloads.onSaved = { [artwork, library] song in Task { await artwork.keepCovers(of: song, from: library) } }
        sync.onSent = { [weak edits] in await edits?.tellRefused() }
        let reporter = PlayReporter(player: player) { session.core }
        keeper = QueueKeeper(player: player, reporter: reporter, library: library) { session.core }
        controls = SystemControls(player: player, artwork: artwork)
        player.isDownloaded = { downloads.songIDs.contains($0) }
        follow({ connection.isOnline }) { isOnline in if isOnline { sync.syncSoon() } }
        session.beforeClosing = { [keeper, edits] in
            // The last changes can still go out, and the next account must be able to sign in.
            if connection.settings.isOfflineOnly { sync.setOfflineOnly(false) }
            await edits.sendDrop()
            downloads.stop()
            await keeper.close()
        }
    }

    /// Whether the library was here before, so that an empty list means there is nothing to show.
    var hasSynced: Bool { hasSongs || sync.lastSync != nil }
    var isOffline: Bool { player.isOffline }

    /// Lists load again when this changes.
    struct Moment: Equatable {
        let sync: Date?
        let version: Int
    }
    var moment: Moment { Moment(sync: sync.lastSync, version: library.version) }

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

    func setKeepsFavorites(_ on: Bool) {
        Task { do { try await downloads.setKeepsFavorites(on) } catch { player.tell(plainText(error)) } }
    }

    func removeDownload(_ target: FfiPinTarget) {
        Task { do { try await downloads.remove(target) } catch { player.tell(plainText(error)) } }
    }

    /// Changes made here that the server does not have yet.
    func waitingChanges() async -> [WaitingChange] {
        guard let core = session.core, let pending = try? await core.pendingOutbox(),
            let failed = try? await core.deadLetterOutbox()
        else { return [] }
        return Soulbeet.waitingChanges(pending: pending, failed: failed)
    }

    func retryChanges() async {
        do { _ = try await session.core?.retryDeadLetters() } catch { player.tell(plainText(error)) }
        await sync.syncNow()
    }

    func screenChanged(isOnScreen: Bool) {
        sync.screenChanged(isOnScreen: isOnScreen)
        downloads.screenChanged(isOnScreen: isOnScreen)
        edits.isOnScreen = isOnScreen
        guard !isOnScreen else { return }
        keeper.save()
        Task { await edits.sendDrop() }
    }

    /// Call when a library was opened.
    func libraryOpened() async { await keeper.restore() }

    /// Call at the start and after every sync.
    func libraryChanged() async {
        artwork.librarySynced()
        await edits.refresh()
        await downloads.refresh(afterSync: sync.lastSync != nil)
        hasSongs = await library.hasSongs()
        await player.libraryChanged()
    }
}
