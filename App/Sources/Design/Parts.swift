import SwiftUI

/// The green button that starts music.
struct PlayCircle: View {
    var isPlaying = false
    var size: CGFloat = 44
    var isLoading = false

    var body: some View {
        ZStack {
            if isLoading {
                ProgressView().tint(Palette.greenInk)
            } else {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(Palette.greenInk)
                    // A triangle looks off when it stands in the exact middle.
                    .offset(x: isPlaying ? 0 : size * 0.03)
            }
        }
            .frame(width: size, height: size)
            .background(Palette.greenSolid, in: .circle)
    }
}

/// A short word in capitals, such as the kind of a mix.
struct Tag: View {
    let text: String
    var color = Palette.pink
    var fill = Palette.pinkSurface

    var body: some View {
        Text(text)
            .role(.monoSmall)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(fill, in: .rect(cornerRadius: Corner.xs))
    }
}

/// The title of a part of a page.
struct Heading: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).role(.title).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
    }
}

/// The main button of a page.
struct FilledButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .role(.body, weight: .semibold)
            .foregroundStyle(isEnabled ? Palette.greenInk : Palette.textMuted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: 48)
            // Round enough to stand in a list, which cuts the corners of its rows.
            .background(isEnabled ? Palette.greenSolid : Palette.surfaceHigh, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(.rect)
    }
}

extension View {
    func card(_ fill: Color = Palette.surface, corner: CGFloat = Corner.md) -> some View {
        background(fill, in: .rect(cornerRadius: corner))
            .overlay { RoundedRectangle(cornerRadius: corner).strokeBorder(Palette.border) }
    }

    /// The background behind a page and its lists, and how its text looks unless it says otherwise.
    func page() -> some View {
        role(.body).foregroundStyle(Palette.text).scrollContentBackground(.hidden).background(Palette.canvas)
    }
}
