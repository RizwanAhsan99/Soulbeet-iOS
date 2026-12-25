import SoulbeetCore
import SwiftUI

/// Only counts, until milestone 3 brings the real library.
struct LibraryScreen: View {
    let session: SessionService
    let sync: SyncService
    let signIn: SignInModel
    let account: Account

    @State private var stats: FfiLibraryStats?
    @State private var isSigningIn = false
    @State private var isLeaving = false
    @State private var loss: Loss?
    @State private var isAskingToLeave = false
    @State private var error: String?

    private var hasEnded: Bool { if case .ended = session.state { true } else { false } }

    var body: some View {
        NavigationStack {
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
                    if let stats, stats.readWhole {
                        count("Songs", stats.trackCount)
                        count("Albums", stats.albumCount)
                        count("Artists", stats.artistCount)
                        count("Playlists", stats.playlistCount)
                        count("Favorites", stats.starredTrackCount)
                    } else if sync.status == .syncing {
                        HStack {
                            Text("Getting your library")
                            Spacer()
                            ProgressView()
                        }
                    } else {
                        Text("Your library is not on this iPhone yet.")
                    }
                } footer: {
                    if let last = sync.lastSync {
                        Text("Last synced at \(last, format: .dateTime.hour().minute())")
                    }
                }
                Section("Account") {
                    LabeledContent("User", value: account.username)
                    LabeledContent("Server", value: account.server.host() ?? "")
                    Button("Sign Out", role: .destructive) { Task { await askToLeave() } }
                        .disabled(isLeaving)
                }
            }
            .navigationTitle("Library")
            .refreshable { await sync.syncNow() }
        }
        .task(id: sync.lastSync) { await loadStats() }
        .sheet(isPresented: $isSigningIn) { SignInAgainSheet(model: signIn, account: account) }
        .onChange(of: hasEnded) { if !hasEnded { isSigningIn = false } }
        .alert("Sign Out?", isPresented: $isAskingToLeave) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) { Task { await leave() } }
        } message: {
            Text(lossText(loss))
        }
        .alert("Could Not Sign Out", isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) {
        } message: {
            Text(error ?? "")
        }
    }

    private var note: (text: String, icon: String)? {
        switch sync.status {
        case .offline: ("Offline. This is what is on your iPhone.", "wifi.slash")
        case .failed(let text): (text, "exclamationmark.triangle")
        case .idle, .syncing: nil
        }
    }

    private func count(_ title: LocalizedStringKey, _ number: UInt64) -> some View {
        LabeledContent(title, value: number, format: .number)
    }

    private func loadStats() async {
        if let new = try? await session.core?.libraryStats() { stats = new }
    }

    private func askToLeave() async {
        isLeaving = true
        defer { isLeaving = false }
        loss = await session.whatWouldBeLost()
        if loss?.isNothing == true { await leave() } else { isAskingToLeave = true }
    }

    private func leave() async {
        do { try await session.signOut() } catch { self.error = plainText(error) }
    }
}
