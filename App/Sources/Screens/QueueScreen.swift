import SwiftUI

struct QueueScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let player = services.shown
        let entries = player.queue.entries
        let first = (player.queue.currentIndex ?? -1) + 1
        NavigationStack {
            PlainList {
                if let current = player.queue.current {
                    Section { row(current) } header: { ListHeading("Playing") }
                }
                if first < entries.count {
                    Section {
                        ForEach(entries[first...]) { row($0) }
                            .onMove(
                                perform: player.canReorder
                                    ? { source, target in
                                        player.move(
                                            fromOffsets: IndexSet(source.map { $0 + first }), toOffset: target + first)
                                    } : nil
                            )
                            .onDelete { offsets in
                                for id in offsets.map({ entries[$0 + first].id }) { player.remove(id) }
                            }
                    } header: {
                        ListHeading("Next")
                    }
                }
            }
            .pageTop("Queue", .sheet) {
                EditButton()
                Button("Close", systemImage: "xmark") { dismiss() }
            }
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
