import SoulbeetCore
import SwiftUI

struct NowPlayingScreen: View {
    /// Opens a page behind this screen.
    let open: (Route) -> Void
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingQueue = false

    var body: some View {
        let player = services.player
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 24) {
                    CoverView(
                        id: player.currentSong?.coverArtId,
                        side: max(0, min(space.size.width - 64, space.size.height * 0.48)))
                    if let song = player.currentSong { links(song) }
                    ProgressSlider()
                    controls
                    modes
                }
                .padding(.horizontal, 32).padding(.vertical, 28)
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .bottom) { NoticeView().animation(.default, value: player.notice) }
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "chevron.down") { dismiss() }
                .labelStyle(.iconOnly).font(.body.weight(.semibold)).padding(20)
        }
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isShowingQueue) { QueueScreen() }
        .onChange(of: player.queue.current == nil) { if player.queue.current == nil { dismiss() } }
    }

    private func links(_ song: FfiTrack) -> some View {
        VStack(spacing: 4) {
            Button { song.albumId.map { open(.album(id: $0)) } } label: {
                Text(song.title).font(.title2.bold())
            }
            .disabled(song.albumId == nil)
            .accessibilityHint("Opens the album")
            Button { song.artistId.map { open(.artist(id: $0)) } } label: {
                Text(song.artistName).font(.title3).foregroundStyle(.secondary)
            }
            .disabled(song.artistId == nil)
            .accessibilityHint("Opens the artist")
            if song.isDiscovery { DiscoveryLabel().padding(.top, 4) }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.center)
        .lineLimit(3)
    }

    private var controls: some View {
        HStack(spacing: 36) {
            Button { services.player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 28)).frame(width: 52, height: 52)
            }
            .accessibilityLabel("Previous")
            PlayPauseButton(size: 40)
            Button { services.player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 28)).frame(width: 52, height: 52)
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

private struct ProgressSlider: View {
    @Environment(AppServices.self) private var services
    /// Where the finger is. The music moves when it lets go.
    @State private var dragged: Double?

    var body: some View {
        let player = services.player
        let length = max(player.duration, 1)
        let shown = min(dragged ?? player.position, length)
        VStack(spacing: 4) {
            Slider(value: Binding { shown } set: { dragged = $0 }, in: 0...length) { isEditing in
                if isEditing {
                    dragged = player.position
                } else if let target = dragged {
                    player.seek(to: target)
                    dragged = nil
                }
            }
            .accessibilityLabel("Position")
            .accessibilityValue("\(spokenTime(Int64(shown))) of \(spokenTime(Int64(length)))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: player.seek(to: player.position + 10)
                case .decrement: player.seek(to: player.position - 10)
                @unknown default: break
                }
            }
            HStack {
                Text(playingTime(Int64(shown)))
                Spacer()
                Text(playingTime(Int64(player.duration)))
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .onChange(of: player.queue.current?.id) { dragged = nil }
    }
}
