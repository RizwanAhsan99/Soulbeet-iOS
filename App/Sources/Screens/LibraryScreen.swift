import SwiftUI

struct LibraryScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @State private var isSigningIn = false
    @State private var isShowingAccount = false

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
            Button("Account", systemImage: "person.crop.circle") { isShowingAccount = true }
        }
        .refreshable { await services.sync.syncNow() }
        .sheet(isPresented: $isShowingAccount) { AccountScreen(account: account) }
        .sheet(isPresented: $isSigningIn) { SignInAgainSheet(model: services.signIn, account: account) }
        .onChange(of: hasEnded) { if !hasEnded { isSigningIn = false } }
    }

    private var note: (text: String, icon: String)? {
        switch services.sync.status {
        case .offline: ("Offline. This is what is on your iPhone.", "wifi.slash")
        case .failed(let text): (text, "exclamationmark.triangle")
        case .idle, .syncing: nil
        }
    }
}
