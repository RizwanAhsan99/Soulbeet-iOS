import SoulbeetCore
import SwiftUI

/// Heart, rating, Keep and Drop, for the menu of a song.
struct EditActions: View {
    let song: FfiTrack
    @Environment(AppServices.self) private var services

    var body: some View {
        let edits = services.edits
        let isHearted = edits.isHearted(song)
        Button(isHearted ? "Remove from Favorites" : "Favorite", systemImage: isHearted ? "heart.slash" : "heart") {
            Task { await edits.setHeart(song, !isHearted) }
        }
        Picker(selection: Binding { edits.rating(of: song) } set: { stars in Task { await edits.rate(song, stars) } }) {
            ForEach((1...5).reversed(), id: \.self) { Text(starCount($0)).tag($0) }
            Text("None").tag(0)
        } label: {
            Label("Rate", systemImage: "star")
        }
        .pickerStyle(.menu)
        DecisionButtons(song: song)
    }
}

/// Nothing for a song that does not wait for a decision.
struct DecisionButtons: View {
    let song: FfiTrack
    @Environment(AppServices.self) private var services

    var body: some View {
        if services.edits.pick(for: song) != nil {
            Button("Keep", systemImage: "checkmark.circle") { Task { await services.edits.keep(song) } }
            Button("Drop", systemImage: "trash", role: .destructive) { services.edits.drop(song) }
        }
    }
}

struct HeartButton: View {
    let song: FfiTrack
    @Environment(AppServices.self) private var services

    var body: some View {
        let isHearted = services.edits.isHearted(song)
        Button { Task { await services.edits.setHeart(song, !isHearted) } } label: {
            Image(systemName: isHearted ? "heart.fill" : "heart").font(.system(size: 24))
                .foregroundStyle(isHearted ? AnyShapeStyle(.pink) : AnyShapeStyle(.secondary))
                .frame(width: 48, height: 48).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Favorite")
        .accessibilityAddTraits(isHearted ? .isSelected : [])
    }
}

struct RatingStars: View {
    let song: FfiTrack
    @Environment(AppServices.self) private var services

    var body: some View {
        let stars = services.edits.rating(of: song)
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { star in
                Button { rate(star == stars ? 0 : star) } label: {
                    Image(systemName: star <= stars ? "star.fill" : "star").font(.system(size: 22))
                        .foregroundStyle(star <= stars ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(stars == 0 ? "None" : starCount(stars))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: rate(min(5, stars + 1))
            case .decrement: rate(max(0, stars - 1))
            @unknown default: break
            }
        }
    }

    private func rate(_ stars: Int) { Task { await services.edits.rate(song, stars) } }
}

func starCount(_ stars: Int) -> String { stars == 1 ? "1 star" : "\(stars) stars" }

extension View {
    /// Asks before a change that the user may not expect. Only the screen in front can show it.
    func editQuestions(isInFront: Bool = true) -> some View { modifier(EditQuestions(isInFront: isInFront)) }
}

private struct EditQuestions: ViewModifier {
    let isInFront: Bool
    @Environment(AppServices.self) private var services

    func body(content: Content) -> some View {
        let edits = services.edits
        content.alert(
            title, isPresented: Binding { isInFront && edits.question != nil } set: { _ in }, presenting: edits.question
        ) { question in
            // Every way out is one of these buttons.
            switch question {
            case .oneStar: Button("Rate One Star", role: .destructive) { Task { await edits.answer(true) } }
            case .keepsSong: Button("Favorite and Keep") { Task { await edits.answer(true) } }
            }
            Button("Cancel", role: .cancel) { Task { await edits.answer(false) } }
        } message: { question in
            switch question {
            case .oneStar(_, isCertain: true):
                Text("Your server deletes library songs you rate one star. This can delete the file for good.")
            case .oneStar:
                Text("Your server may delete songs you rate one star. The app could not check.")
            case .keepsSong:
                Text("This also keeps the song in your library for good.")
            }
        }
    }

    private var title: String {
        switch services.edits.question {
        case .oneStar(let song, _): "Rate “\(song.title)” One Star?"
        case .keepsSong(let song): "Favorite “\(song.title)”?"
        case nil: ""
        }
    }
}
