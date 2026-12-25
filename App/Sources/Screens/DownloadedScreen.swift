import SoulbeetCore
import SwiftUI

struct DownloadedScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var kept = LibraryStore.Kept()
    @State private var limitError: String?

    private struct Request: Equatable {
        let targets: Set<FfiPinTarget>
        let moment: AppServices.Moment
    }

    var body: some View {
        let downloads = services.downloads
        List {
            Section {
                storage
            } footer: {
                Text("Downloads continue while Soulbeet is open or playing music.")
            }
            if let pause = downloads.pause { Section { pauseRows(pause) } }
            if downloads.collections.isEmpty {
                Text("Albums, playlists and songs you download appear here.").foregroundStyle(.secondary)
            }
            if !kept.albums.isEmpty {
                Section("Albums") {
                    ForEach(kept.albums, id: \.id) { album in
                        row(
                            .album(id: album.id), album.name, cover: album.coverArtId, icon: "square.stack",
                            route: .album(id: album.id))
                    }
                }
            }
            if !kept.playlists.isEmpty {
                Section("Playlists") {
                    ForEach(kept.playlists, id: \.id) { playlist in
                        row(
                            .playlist(id: playlist.id), playlist.name, cover: playlist.coverArtId, icon: "music.note.list",
                            route: .playlist(id: playlist.id, name: playlist.name))
                    }
                }
            }
            if !kept.songs.isEmpty {
                Section("Songs") {
                    ForEach(Array(kept.songs.enumerated()), id: \.element.id) { index, song in
                        HStack(spacing: 4) {
                            SongRow(song: song) { services.play(kept.songs, at: index) }
                            if downloads.collections[.track(id: song.id)] != .complete {
                                DownloadButton(target: .track(id: song.id), name: song.title).buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Downloaded")
        .refreshable { await services.sync.syncNow() }
        .task(id: Request(targets: Set(downloads.collections.keys), moment: services.moment)) {
            if let new = try? await services.library.downloaded(), !Task.isCancelled { kept = new }
        }
        .alert("Limit Not Changed", isPresented: Binding { limitError != nil } set: { if !$0 { limitError = nil } }) {
        } message: {
            Text(limitError ?? "")
        }
    }

    @ViewBuilder private var storage: some View {
        if let stats = services.downloads.stats {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(sizeText(stats.totalAudioBytes)) of \(sizeText(stats.maxAudioBytes)) used")
                ProgressView(value: min(1, Double(stats.totalAudioBytes) / Double(max(stats.maxAudioBytes, 1))))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            Picker("Storage Limit", selection: Binding { stats.maxAudioBytes } set: { setLimit($0) }) {
                ForEach(DownloadService.limits, id: \.self) { Text(sizeText($0)).tag($0) }
            }
        }
    }

    @ViewBuilder private func pauseRows(_ pause: DownloadService.Pause) -> some View {
        switch pause {
        case .offline:
            Label("Downloads continue when your server can be reached.", systemImage: "wifi.slash")
        case .needsWiFi:
            Label("Downloads wait for Wi-Fi.", systemImage: "wifi")
            Button("Use Mobile Data") { services.downloads.usesMobileData = true }
        case .limitReached:
            Label("The storage limit is reached. Raise it, or remove a download.", systemImage: "externaldrive.badge.xmark")
        case .phoneFull:
            Label("Your iPhone is almost full. Free up some space, then try again.", systemImage: "iphone.slash")
            Button("Try Again") { Task { await services.downloads.refresh() } }
        }
    }

    private func row(_ target: FfiPinTarget, _ name: String, cover: String?, icon: String, route: Route) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: route) {
                HStack(spacing: 12) {
                    if !textSize.isAccessibilitySize { CoverView(id: cover, side: 44, icon: icon) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                        if let progress = services.downloads.collections[target] {
                            Text(progressText(progress)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            DownloadButton(target: target, name: name).buttonStyle(.borderless)
        }
    }

    private func setLimit(_ bytes: UInt64) {
        Task {
            do {
                try await services.downloads.setLimit(bytes)
            } catch FfiError.AudioStorageFull {
                let needed = services.downloads.stats?.pinnedAudioBytes ?? 0
                limitError = "Your downloads need \(sizeText(needed)). Remove some first."
            } catch {
                limitError = plainText(error)
            }
        }
    }
}
