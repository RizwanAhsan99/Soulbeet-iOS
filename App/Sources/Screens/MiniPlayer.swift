import SoulbeetCore
import SwiftUI

struct PlayPauseButton: View {
    var size: CGFloat = 24
    @Environment(AppServices.self) private var services

    var body: some View {
        let player = services.player
        Button { player.togglePlay() } label: {
            ZStack {
                switch player.state {
                case .loading: ProgressView()
                case .playing: Image(systemName: "pause.fill")
                case .paused, .stopped: Image(systemName: "play.fill")
                }
            }
            .font(.system(size: size))
            .frame(width: max(44, size * 1.8), height: max(44, size * 1.8))
            .contentShape(.rect)
        }
        .accessibilityLabel(player.isActive ? "Pause" : "Play")
        .accessibilityValue(player.state == .loading ? "Loading" : "")
    }
}

struct MiniPlayer: View {
    let open: () -> Void
    @Environment(AppServices.self) private var services

    var body: some View {
        let player = services.player
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 10) {
                    CoverView(id: player.currentSong?.coverArtId, side: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(player.currentSong?.title ?? "").font(.subheadline.weight(.medium))
                        Text(player.currentSong?.artistName ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Now Playing")
            PlayPauseButton(size: 20)
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 18)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
        .padding(.leading, 14).padding(.trailing, 10)
        // The bar has a fixed height.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// What the player wants to say. VoiceOver reads it from `MainScreen`.
struct NoticeView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        ZStack {
            // Undo is there for a short time only, so it comes first.
            if let song = services.edits.dropped {
                HStack(spacing: 16) {
                    Text(droppedText(song))
                    Button("Undo") { services.edits.undoDrop() }.fontWeight(.semibold)
                }
                .noticeStyle()
            } else if let notice = services.player.notice {
                Text(notice).noticeStyle()
            }
        }
        .animation(.default, value: services.player.notice)
        .animation(.default, value: services.edits.dropped?.id)
    }
}

func droppedText(_ song: FfiTrack) -> String { "Dropped “\(song.title)”." }

extension View {
    fileprivate func noticeStyle() -> some View {
        font(.subheadline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .padding(.horizontal, 16).padding(.bottom, 8)
            .transition(.opacity)
    }

    /// Notices, and before iOS 26.1 also the mini player. After that, iOS has a place for it.
    func aboveTabs(open: @escaping () -> Void) -> some View { modifier(AboveTabs(open: open)) }

    @ViewBuilder
    func miniPlayer(isShown: Bool, open: @escaping () -> Void) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isShown) { MiniPlayer(open: open) }
        } else {
            self
        }
    }
}

private struct AboveTabs: ViewModifier {
    let open: () -> Void
    @Environment(AppServices.self) private var services

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                NoticeView()
                if #unavailable(iOS 26.1), services.player.queue.current != nil {
                    MiniPlayer(open: open).padding(.vertical, 8).background(.bar)
                }
            }
        }
    }
}
