import SwiftUI

/// The parts of the library, in the order of Soulbeet's Android app.
enum LibrarySection: String, CaseIterable {
    case playlists, songs, albums, artists, favorites, downloaded

    /// Where the phone remembers the one that was open.
    static let key = "librarySection"

    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .playlists: "music.note.list"
        case .songs: "music.note"
        case .albums: "square.stack"
        case .artists: "music.mic"
        case .favorites: "heart.fill"
        case .downloaded: "arrow.down.circle"
        }
    }
}

/// The list of a section, in Library and on its own page.
struct SectionList: View {
    let section: LibrarySection

    var body: some View {
        switch section {
        case .playlists: PlaylistsList()
        case .songs: SongsList()
        case .albums: AlbumsList()
        case .artists: ArtistsList()
        case .favorites: FavoritesList()
        case .downloaded: DownloadedList()
        }
    }
}

struct LibraryScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @AppStorage(LibrarySection.key) private var section = LibrarySection.playlists
    @State private var isSigningIn = false

    var body: some View {
        SectionList(section: section)
            .pinnedAtTop {
                VStack(spacing: 10) {
                    if StatusNotes.isNeeded(services) { StatusCard(isSigningIn: $isSigningIn) }
                    picker
                }
            }
            .pageTop("Library", .first)
            .signInAgain(isPresented: $isSigningIn, account: account)
    }

    private var picker: some View {
        Menu {
            Picker("Section", selection: $section) {
                ForEach(LibrarySection.allCases, id: \.self) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: section.icon).font(.system(size: 18)).foregroundStyle(Palette.green).frame(width: 22)
                Text(section.title).role(.title).foregroundStyle(Palette.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.textSecondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 56)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Section")
        .accessibilityValue(section.title)
        .accessibilityAddTraits(.isButton)
    }
}
