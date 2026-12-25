import SwiftUI

struct QueueScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let player = services.player
        let entries = player.queue.entries
        let first = (player.queue.currentIndex ?? -1) + 1
        NavigationStack {
            List {
                if let current = player.queue.current {
                    Section("Playing") { row(current) }
                }
                if first < entries.count {
                    Section("Next") {
                        ForEach(entries[first...]) { row($0) }
                            .onMove { source, target in
                                player.move(
                                    fromOffsets: IndexSet(source.map { $0 + first }), toOffset: target + first)
                            }
                            .onDelete { offsets in
                                for id in offsets.map({ entries[$0 + first].id }) { player.remove(id) }
                            }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
            }
        }
    }

    @ViewBuilder private func row(_ entry: PlayQueue.Entry) -> some View {
        if let song = services.player.songs[entry.songID], !services.library.hidden.contains(song.id) {
            SongRow(song: song, isCurrent: entry.id == services.player.queue.current?.id, hasMenu: false) {
                services.player.jump(to: entry.id)
            }
        }
    }
}
