import SwiftUI

struct LibraryScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isSigningIn = false

    var body: some View {
        List {
            if StatusNotes.isNeeded(services) { Section { StatusNotes(isSigningIn: $isSigningIn) } }
            Section {
                Group {
                    NavigationLink(value: Route.albums) { Label("Albums", systemImage: "square.stack") }
                    NavigationLink(value: Route.artists) { Label("Artists", systemImage: "music.mic") }
                    NavigationLink(value: Route.songs) { Label("Songs", systemImage: "music.note") }
                    NavigationLink(value: Route.playlists) { Label("Playlists", systemImage: "music.note.list") }
                    NavigationLink(value: Route.favorites) { Label("Favorites", systemImage: "heart") }
                    NavigationLink(value: Route.downloaded) { Label("Downloaded", systemImage: "arrow.down.circle") }
                }
                .labelStyle(PageLabel(hasIcon: !textSize.isAccessibilitySize))
            } footer: {
                if let last = services.sync.lastSync {
                    Text("Last synced at \(last, format: .dateTime.hour().minute())")
                } else if services.sync.status == .syncing {
                    Text("Getting your library")
                }
            }
        }
        .pageTop("Library", .first)
        .refreshable { await services.sync.syncNow() }
        .signInAgain(isPresented: $isSigningIn, account: account)
    }
}

/// Large text needs the whole width.
private struct PageLabel: LabelStyle {
    let hasIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        if hasIcon { Label(configuration) } else { configuration.title }
    }
}
