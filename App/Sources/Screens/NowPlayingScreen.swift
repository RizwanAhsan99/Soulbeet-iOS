import SoulbeetCore
import SwiftUI

struct NowPlayingScreen: View {
    /// Opens a page behind this screen.
    let open: (Route) -> Void
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isShowingQueue = false

    var body: some View {
        let player = services.player
        // Keep and Drop need room too.
        let isPick = player.currentSong.flatMap { services.edits.pick(for: $0) } != nil
        GeometryReader { space in
            ScrollView {
                VStack(spacing: isPick ? 14 : 24) {
                    CoverView(
                        id: player.currentSong?.coverArtId,
                        side: max(0, min(space.size.width - 64, space.size.height * (textSize.isAccessibilitySize ? 0.2 : isPick ? 0.32 : 0.42))))
                    if let song = player.currentSong {
                        // Balanced, so that the title stays in the middle.
                        HStack(spacing: 0) {
                            Color.clear.frame(width: 48, height: 48)
                            links(song).frame(maxWidth: .infinity)
                            HeartButton(song: song)
                        }
                        .padding(.horizontal, -12)
                    }
                    // A new song ends a drag that began in the one before.
                    ProgressBar().id(player.queue.current?.id)
                    controls
                    if let song = player.currentSong {
                        RatingStars(song: song)
                        if isPick {
                            HStack(spacing: 16) { DecisionButtons(song: song) }.buttonStyle(.bordered).lineLimit(1)
                                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        }
                    }
                    modes
                }
                .padding(.horizontal, 32).padding(.vertical, 28)
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .bottom) { NoticeView() }
        .editQuestions(isInFront: !isShowingQueue)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 48)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Close")
            .padding(4)
        }
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isShowingQueue) { QueueScreen() }
        .onChange(of: player.queue.current == nil) { if player.queue.current == nil { dismiss() } }
    }

    private func links(_ song: FfiTrack) -> some View {
        // High enough to tap, with the two texts close together.
        VStack(spacing: 4) {
            Button { song.albumId.map { open(.album(id: $0)) } } label: {
                Text(song.title).font(.title2.bold()).frame(minHeight: 44, alignment: .bottom).contentShape(.rect)
            }
            .disabled(song.albumId == nil)
            .accessibilityHint("Opens the album")
            Button { song.artistId.map { open(.artist(id: $0, albumID: song.albumId)) } } label: {
                Text(song.artistName).font(.title3).foregroundStyle(.secondary)
                    .frame(minHeight: 44, alignment: .top).contentShape(.rect)
            }
            .disabled(song.artistId == nil)
            .accessibilityHint("Opens the artist")
            if song.isDiscovery { DiscoveryLabel(song: song).padding(.top, 4) }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.center)
        .lineLimit(textSize.isAccessibilitySize ? 2 : 3)
        // Any larger, and the buttons would leave the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var controls: some View {
        HStack(spacing: 36) {
            Button { services.player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 28)).frame(width: 52, height: 52).contentShape(.rect)
            }
            .accessibilityLabel("Previous")
            PlayPauseButton(size: 40)
            Button { services.player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 28)).frame(width: 52, height: 52).contentShape(.rect)
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
    }

    private var modes: some View {
        let player = services.player
        let queue = player.queue
        return HStack {
            Button { player.setShuffled(!queue.isShuffled) } label: {
                Image(systemName: "shuffle").modeStyle(isOn: queue.isShuffled)
            }
            .accessibilityLabel("Shuffle")
            .accessibilityValue(queue.isShuffled ? "On" : "Off")
            Spacer()
            Button { player.setRepeatMode(queue.repeatMode.following) } label: {
                Image(systemName: queue.repeatMode == .one ? "repeat.1" : "repeat").modeStyle(isOn: queue.repeatMode != .off)
            }
            .accessibilityLabel("Repeat")
            .accessibilityValue(queue.repeatMode.name)
            Spacer()
            Button { isShowingQueue = true } label: { Image(systemName: "list.bullet").modeStyle(isOn: false) }
                .accessibilityLabel("Queue")
        }
        .buttonStyle(.plain)
    }
}

extension PlayQueue.RepeatMode {
    fileprivate var following: Self {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }

    fileprivate var name: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .all: "All"
        case .one: "This song"
        }
    }
}

extension Image {
    fileprivate func modeStyle(isOn: Bool) -> some View {
        font(.system(size: 20, weight: .medium))
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(width: 48, height: 48)
            .background(isOn ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: .circle)
            .contentShape(.rect)
    }
}

func scrubTarget(at x: Double, width: Double, length: Double) -> Double {
    width > 0 ? min(max(x / width, 0), 1) * length : 0
}

/// Not a `Slider`: on iOS 27 that does not report when the finger lets go.
private struct ProgressBar: View {
    @Environment(AppServices.self) private var services
    /// Where the finger is. The music moves when it lets go. Resets itself, even if iOS cancels the touch.
    @GestureState private var dragged: Double?

    var body: some View {
        let player = services.player
        let length = max(player.duration, 1)
        let shown = min(dragged ?? player.position, length)
        VStack(spacing: 0) {
            GeometryReader { space in
                let width = space.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(dragged == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                        .frame(width: width * shown / length)
                }
                .frame(height: dragged == nil ? 7 : 12)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($dragged) { touch, dragged, _ in
                            dragged = scrubTarget(at: touch.location.x, width: width, length: length)
                        }
                        .onEnded { player.seek(to: scrubTarget(at: $0.location.x, width: width, length: length)) }
                )
                .animation(.snappy(duration: 0.2), value: dragged == nil)
            }
            .frame(height: 44)
            HStack {
                Text(playingTime(Int64(shown)))
                Spacer()
                Text(playingTime(Int64(player.duration)))
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(spokenTime(Int64(shown))) of \(spokenTime(Int64(length)))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.seek(to: player.position + 10)
            case .decrement: player.seek(to: player.position - 10)
            @unknown default: break
            }
        }
    }
}
