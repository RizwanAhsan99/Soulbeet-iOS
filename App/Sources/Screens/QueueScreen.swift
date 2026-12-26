import SwiftUI

struct QueueScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var editMode = EditMode.inactive

    var body: some View {
        let player = services.shown
        let upcoming = player.upcoming
        let first = player.queue.entries.count - upcoming.count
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
                                            fromOffsets: IndexSet(source.map { $0 + first }), toOffset: target + first)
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
            }
            .pageTop("Queue", .sheet) {
                EditSwitch(mode: $editMode)
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .environment(\.editMode, $editMode)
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
