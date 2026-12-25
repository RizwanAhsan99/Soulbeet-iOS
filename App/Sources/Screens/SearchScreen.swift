import SoulbeetCore
import SwiftUI

/// Searches the copy on this phone, so it works without a connection.
struct SearchScreen: View {
    @Environment(AppServices.self) private var services
    @State private var text = ""
    @State private var found: FfiSearchResults?

    private struct Request: Equatable {
        let text: String
        let moment: AppServices.Moment
    }

    var body: some View {
        List {
            if let found {
                section("Songs", found.localTracks) { SongRows(songs: found.localTracks) }
                section("Albums", found.localAlbums) {
                    ForEach(found.localAlbums, id: \.id) { album in
                        NavigationLink(value: Route.album(id: album.id)) {
                            HStack(spacing: 12) {
                                CoverView(id: album.coverArtId, side: 44, icon: "square.stack")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.name)
                                    Text(album.artistName).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                section("Artists", found.localArtists) {
                    ForEach(found.localArtists, id: \.id) { ArtistRow(artist: $0) }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if let found, found.localTracks.isEmpty, found.localAlbums.isEmpty, found.localArtists.isEmpty {
                ContentUnavailableView.search(text: found.query)
            } else if found == nil {
                ContentUnavailableView("Search Your Library", systemImage: "magnifyingglass",
                    description: Text("Finds songs, albums and artists, also offline."))
            }
        }
        .navigationTitle("Search")
        .searchable(text: $text, prompt: "Songs, albums and artists")
        .autocorrectionDisabled()
        .task(id: Request(text: text, moment: services.moment)) { await search() }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ items: [some Any], @ViewBuilder rows: () -> some View) -> some View
    {
        if !items.isEmpty { Section(title) { rows() } }
    }

    private func search() async {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return found = nil }
        do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
        let new = try? await services.library.search(text)
        if !Task.isCancelled { found = new }
    }
}
