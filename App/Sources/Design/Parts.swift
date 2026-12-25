import SwiftUI

/// The green button that starts music.
struct PlayCircle: View {
    var isPlaying = false
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(Palette.greenInk)
            // A triangle looks off when it stands in the exact middle.
            .offset(x: isPlaying ? 0 : size * 0.03)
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
