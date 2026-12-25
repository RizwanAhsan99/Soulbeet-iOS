import Foundation
import Observation
import SoulbeetCore

/// Lyrics from the user's server, kept while the app is open.
@MainActor
@Observable
final class LyricsStore {
    enum State: Equatable {
        case loading
        case found(Lyrics)
        case missing
        case failed(String)
    }

    private(set) var state = State.loading
    /// Nil for a song without lyrics.
    @ObservationIgnored private var known: [String: Lyrics?] = [:]
    private var song: FfiTrack?
    @ObservationIgnored private var account = 0
    private let reader: ServerReader

    init(reader: ServerReader) { self.reader = reader }

    /// Another song can play before this store hears of it.
    func state(of songID: String?) -> State { song?.id == songID ? state : .loading }

    func show(_ song: FfiTrack?) async {
        self.song = song
        guard let song else { return state = .missing }
        if let lyrics = known[song.id] { return show(lyrics) }
        state = .loading
        let account = account
        do {
            let answers = try await reader.read(
                [LyricsAnswer].self, "api/client/lyrics", ["song_id": song.id, "artist": song.artistName, "title": song.title])
            guard account == self.account else { return }
            let lyrics = Lyrics(answers)
            known[song.id] = .some(lyrics)
            if self.song?.id == song.id { show(lyrics) }
        } catch {
            // Another song came, or the page was closed.
            guard account == self.account, self.song?.id == song.id, !Task.isCancelled else { return }
            state = .failed(reader.connection.isOnline ? plainText(error) : "Go online to see lyrics.")
        }
    }

    func retry() async { await show(song) }

    func close() {
        account += 1
        known = [:]
        song = nil
        state = .loading
    }

    private func show(_ lyrics: Lyrics?) { state = lyrics.map(State.found) ?? .missing }
}
