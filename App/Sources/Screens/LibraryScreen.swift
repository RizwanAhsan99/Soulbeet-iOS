import SwiftUI

struct LibraryScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @State private var isSigningIn = false
    @State private var isShowingSettings = false

    private var hasEnded: Bool { if case .ended = services.session.state { true } else { false } }

    var body: some View {
        List {
            if hasEnded {
                Section {
                    Label("Your session has ended. Your library stays on this iPhone.", systemImage: "person.badge.key")
                    Button("Sign In Again") { isSigningIn = true }
                }
            } else if let note {
                Section { Label(note.text, systemImage: note.icon).foregroundStyle(.secondary) }
            }
            Section {
                NavigationLink(value: Route.albums) { Label("Albums", systemImage: "square.stack") }
                NavigationLink(value: Route.artists) { Label("Artists", systemImage: "music.mic") }
                NavigationLink(value: Route.songs) { Label("Songs", systemImage: "music.note") }
                NavigationLink(value: Route.playlists) { Label("Playlists", systemImage: "music.note.list") }
                NavigationLink(value: Route.favorites) { Label("Favorites", systemImage: "heart") }
                NavigationLink(value: Route.downloaded) { Label("Downloaded", systemImage: "arrow.down.circle") }
            } footer: {
                if let last = services.sync.lastSync {
                    Text("Last synced at \(last, format: .dateTime.hour().minute())")
                } else if services.sync.status == .syncing {
                    Text("Getting your library")
                }
            }
        }
        .navigationTitle("Library")
        .toolbar {
            Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
        }
        .refreshable { await services.sync.syncNow() }
        .sheet(isPresented: $isShowingSettings) { SettingsScreen(account: account) }
        .sheet(isPresented: $isSigningIn) { SignInAgainSheet(model: services.signIn, account: account) }
        .onChange(of: hasEnded) { if !hasEnded { isSigningIn = false } }
    }

    private var note: (text: String, icon: String)? {
        if services.connection.settings.isOfflineOnly { return ("Offline Only is on. Downloaded music plays.", "wifi.slash") }
        if services.isOffline { return ("Offline. Downloaded music still plays.", "wifi.slash") }
        if case .failed(let text) = services.sync.status { return (text, "exclamationmark.triangle") }
        return nil
    }
}
