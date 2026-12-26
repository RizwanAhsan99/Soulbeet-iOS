import SoulbeetCore
import SwiftUI

struct QueueScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var editMode = EditMode.inactive

    var body: some View {
        let player = services.shown
        let upcoming = player.upcoming
        let first = player.queue.entries.count - upcoming.count
        let earlier = player.earlier
        NavigationStack {
            PlainList {
                if let current = player.queue.current {
                    Section { row(current) } header: { ListHeading("Playing") }
                }
                if !upcoming.isEmpty {
                    Section {
                        ForEach(upcoming) { row($0) }
                            .onMove(
                                perform: player.canReorder
                                    ? { source, target in
                                        player.move(
                                            fromOffsets: IndexSet(source.map { $0 + first }), toOffset: target + first, claims: false)
                                    } : nil
                            )
                            .onDelete { offsets in
                                for id in offsets.map({ upcoming[$0].id }) { player.remove(id) }
                            }
                    } header: {
                        ListHeading(player.isOrderKnown ? "Next" : "Next, Shuffled")
                    } footer: {
                        if !player.isOrderKnown, let name = services.otherDeviceName {
                            ListNote("\(name) decides which of these comes next.")
                        }
                    }
                }
                if !earlier.isEmpty {
                    Section {
                        ForEach(earlier) { row($0) }
                            .onDelete { offsets in for id in offsets.map({ earlier[$0].id }) { player.remove(id) } }
                    } header: {
                        ListHeading("Earlier")
                    }
                }
            }
            .pageTop("Queue", .sheet) {
                EditSwitch(mode: $editMode)
                // Another device decides about its own queue.
                if player.canReorder, player.queue.current != nil {
                    ActionMenu("More", systemImage: "ellipsis") {
                        SaveQueueButton()
                        Button("Clear Next", systemImage: "text.badge.xmark") { services.player.clearNext() }.disabled(upcoming.isEmpty)
                    }
                }
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .environment(\.editMode, $editMode)
            .overlay(alignment: .bottom) { NoticeView() }
        }
        .playlistForms { _ in }
        .onChange(of: services.player.cleared) { _, count in
            guard let count else { return }
            AccessibilityNotification.Announcement(clearedText(count) + " Undo is possible for 5 seconds.").post()
        }
    }

    @ViewBuilder private func row(_ entry: PlayQueue.Entry) -> some View {
        if let song = services.shown.songs[entry.songID], !services.library.hidden.contains(song.id) {
            SongRow(song: song, isCurrent: entry.id == services.shown.queue.current?.id, hasMenu: false) {
                services.shown.jump(to: entry.id)
            }
        }
    }
}

private struct SaveQueueButton: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        // New songs may be dropped tomorrow.
        let songs = services.player.queuedSongs.filter { services.edits.pick(for: $0) == nil }
        if !songs.isEmpty {
            Button("Save as Playlist…", systemImage: "text.badge.plus") {
                let day = Date.now.formatted(.dateTime.day().month(.wide))
                services.playlists.form = .save(SongsToAdd(songs: songs, name: "Queue, \(day)"))
            }
        }
    }
}
