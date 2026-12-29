import SwiftUI

/// The line that is sung, between the cover and the title. Opens all lyrics.
struct PlayerLyricsLine: View {
    let lyrics: Lyrics
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var current: Int?

    var body: some View {
        // Nobody sings before the first line, or where a line is empty.
        let words = current.map { lyrics.lines[$0].text } ?? ""
        Button(action: open) {
            // Always as high as two lines, so that nothing below moves.
            Text("\n").role(.title, weight: .bold).hidden()
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    Text(words.isEmpty ? "♪" : words).role(.title, weight: .bold).foregroundStyle(Palette.text)
                        .lineLimit(2).minimumScaleFactor(0.6)
                        .multilineTextAlignment(.leading)
                        .id(current)
                        .transition(
                            reducesMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .offset(y: 24).combined(with: .opacity), removal: .offset(y: -24).combined(with: .opacity)))
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .clipped()
        .animation(.easeOut(duration: 0.25), value: current)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .followsLyrics(lyrics, current: $current)
        .accessibilityLabel(words.isEmpty ? "Music" : words)
        .accessibilityHint("Opens the lyrics")
    }
}

extension View {
    /// Keeps `current` at the line that is sung.
    func followsLyrics(_ lyrics: Lyrics, current: Binding<Int?>) -> some View {
        modifier(LyricsClock(lyrics: lyrics, current: current))
    }

    /// Asks for the lyrics of the song that plays, again for the next song and when the network is back.
    func loadsLyrics() -> some View { modifier(LyricsLoader()) }
}

private struct LyricsLoader: ViewModifier {
    @Environment(AppServices.self) private var services

    private struct Request: Equatable {
        let songID: String?
        let isOnline: Bool
    }

    func body(content: Content) -> some View {
        let song = services.shown.currentSong
        content.task(id: Request(songID: song?.id, isOnline: services.connection.isOnline)) { await services.lyrics.show(song) }
    }
}

private struct LyricsClock: ViewModifier {
    let lyrics: Lyrics
    @Binding var current: Int?
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scene

    private struct Clock: Equatable {
        let isRunning: Bool
        let position: Double
    }

    func body(content: Content) -> some View {
        let player = services.shown
        // The player tells its place only twice a second, and at once after a jump.
        content.task(id: Clock(isRunning: player.state == .playing && scene != .background, position: player.position)) {
            repeat {
                let line = lyrics.current(at: player.exactPosition)
                if line != current { current = line }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            } while player.state == .playing && scene != .background
        }
    }
}
