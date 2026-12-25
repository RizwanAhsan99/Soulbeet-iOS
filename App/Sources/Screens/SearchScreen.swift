import SoulbeetCore
import SwiftUI

/// Searches the copy on this phone, so it works without a connection.
struct SearchScreen: View {
    @Environment(AppServices.self) private var services
    @State private var text = ""
    @FocusState private var isTyping: Bool
    @State private var found: FfiSearchResults?

    private struct Request: Equatable {
        let text: String
        let moment: AppServices.Moment
        let isOfflineOnly: Bool
    }

    var body: some View {
        // The core leaves out the rest then.
        let isOfflineOnly = services.connection.settings.isOfflineOnly
        ZStack {
            if let found, !found.isEmpty {
                PlainList {
                    if isOfflineOnly {
                        Label("Offline Only is on. These are your downloads.", systemImage: "wifi.slash")
                            .role(.small).foregroundStyle(Palette.textSecondary)
                    }
                    section("Songs", found.localTracks) { SongRows(songs: found.localTracks) }
                    section("Albums", found.localAlbums) {
                        ForEach(found.localAlbums, id: \.id) { album in
                            NavigationLink(value: Route.album(id: album.id)) {
                                NamedRow(
                                    cover: album.coverArtId, icon: "square.stack", name: album.name, detail: album.artistName)
                            }
                        }
                    }
                    section("Artists", found.localArtists) {
                        ForEach(found.localArtists, id: \.id) { ArtistRow(artist: $0) }
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            } else if let found {
                if isOfflineOnly {
                    Message(title: "Not in Your Downloads", icon: "wifi.slash", text: offlineText)
                } else {
                    Message(
                        title: "No Results for “\(found.query)”", icon: "magnifyingglass",
                        text: "Check the spelling or try something else.")
                }
            } else {
                Message(
                    title: "Search Your Library", icon: "magnifyingglass",
                    text: isOfflineOnly ? offlineText : "Finds songs, albums and artists, also offline.")
            }
        }
        .pinnedAtTop { field }
        .pageTop("Search", .first)
        .task(id: Request(text: text, moment: services.moment, isOfflineOnly: services.connection.settings.isOfflineOnly)) {
            await search()
        }
    }

    private var offlineText: String { "Offline Only is on, so search finds only downloaded music." }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17)).foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
            TextField("Search", text: $text, prompt: Text("Songs, albums and artists").foregroundStyle(Palette.textMuted))
                .role(.body).foregroundStyle(Palette.text)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isTyping)
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Palette.textSecondary)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.leading, 14).padding(.trailing, text.isEmpty ? 14 : 2)
        .frame(minHeight: 48)
        .card()
        .contentShape(.rect)
        .onTapGesture { isTyping = true }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [some Any], @ViewBuilder rows: () -> some View) -> some View
    {
        if !items.isEmpty { Section { rows() } header: { ListHeading(title) } }
    }

    private func search() async {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return found = nil }
        do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
        let new = try? await services.library.search(text)
        if !Task.isCancelled { found = new }
    }
}
