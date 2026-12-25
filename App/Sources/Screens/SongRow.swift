import SoulbeetCore
import SwiftUI

struct CoverView: View {
    let id: String?
    let side: CGFloat
    var icon = "music.note"

    @Environment(AppServices.self) private var services
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    private struct Request: Equatable {
        let id: String?
        let side: CGFloat
        let sync: Date?
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
                Image(systemName: icon).font(.system(size: side * 0.35)).foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: min(10, side * 0.12)))
        .accessibilityHidden(true)
        .task(id: Request(id: id, side: side, sync: services.sync.lastSync)) {
            let new = await services.artwork.image(id: id, points: side, scale: scale)
            if !Task.isCancelled { image = new }
        }
    }
}

struct SongRow: View {
    enum Lead: Equatable {
        case cover
        case number(Int64?)
    }

    let song: FfiTrack
    var lead = Lead.cover
    let play: () -> Void
    @Environment(AppServices.self) private var services

    var body: some View {
        let isDimmed = services.isOutOfReach(song)
        let isCurrent = services.player.currentSong?.id == song.id
        Button(action: play) { content }
            .buttonStyle(.plain)
            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .opacity(isDimmed ? 0.4 : 1)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isDimmed ? "Not on your iPhone" : "")
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var content: some View {
        HStack(spacing: 12) {
            switch lead {
            case .cover: CoverView(id: song.coverArtId, side: 44)
            case .number(let number):
                Text(number.map { "\($0)" } ?? "").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).lineLimit(2)
                HStack(spacing: 6) {
                    if song.isDiscovery {
                        Text("Discovery")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                    Text(song.artistName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Text(playingTime(song.durationSecs)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityLabel(spokenTime(song.durationSecs))
        }
        .contentShape(.rect)
    }
}

func playingTime(_ seconds: Int64) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
}

func spokenTime(_ seconds: Int64) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
}
