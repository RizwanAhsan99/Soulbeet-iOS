import SoulbeetCore
import SwiftUI

/// What the server downloads into the library, in Activity and over Home.
struct TransferList: View {
    @Environment(AppServices.self) private var services
    @State private var asksAbout: FfiTransferGroup?

    private static let sections: [(FfiTransferSection, String)] = [
        (.needsSource, "Needs a source"), (.needsMatch, "Needs a match"), (.needsAttention, "Needs attention"),
        (.failed, "Failed"), (.inProgress, "In progress"), (.completed, "Completed"),
    ]

    var body: some View {
        let transfers = services.transfers
        let isOff = services.connection.settings.isOfflineOnly
        let isLive = transfers.snapshot?.freshness == .live
        Group {
            if let snapshot = transfers.snapshot, !snapshot.groups.isEmpty {
                PlainList {
                    if let note = isOff ? "Offline Only is on, so this list may be old." : isLive ? nil : waitingText {
                        ListNote(note).listRowSeparator(.hidden)
                    }
                    if let failure = transfers.failure {
                        Text(failure).foregroundStyle(Palette.red).listRowSeparator(.hidden)
                    }
                    ForEach(Self.sections, id: \.1) { section, title in
                        let groups = transfers.groups(in: section)
                        if !groups.isEmpty {
                            Section {
                                ForEach(groups, id: \.groupId) { row($0, canStop: isLive && !isOff) }
                            } header: {
                                header(title, clears: section == .completed && !snapshot.history.isEmpty)
                            }
                        }
                    }
                }
            } else if isOff {
                Message(title: "Offline Only Is On", icon: "wifi.slash", text: "Turn it off in Settings to see transfers.")
            } else if isLive {
                Message(
                    title: "No Active Transfers", icon: "arrow.down.circle",
                    text: "Downloads you start on the Soulbeet website appear here with live progress.")
            } else if case .unanswered? = transfers.snapshot?.freshness {
                Message(title: "Not Connected", icon: "wifi.exclamationmark", text: waitingText)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Checking transfers")
            }
        }
        .refreshable { await transfers.refresh() }
        .task { await transfers.refresh() }
        .confirmationDialog(
            "Stop \(asksAbout.map { stoppable($0).count } ?? 0) downloads?",
            isPresented: Binding { asksAbout != nil } set: { if !$0 { asksAbout = nil } },
            titleVisibility: .visible, presenting: asksAbout
        ) { group in
            Button("Stop Downloads", role: .destructive) { Task { await transfers.stop(group) } }
        } message: {
            Text("Songs of “\($0.title)” that are finished stay.")
        }
    }

    private var waitingText: String { "Waiting for the latest transfer list." }

    private func header(_ title: String, clears: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                ListHeading(title)
                Spacer(minLength: 8)
                if clears { clearButton }
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                ListHeading(title)
                if clears { clearButton }
            }
        }
    }

    private var clearButton: some View {
        Button("Clear History") { Task { await services.transfers.clearHistory() } }
            .role(.small, weight: .semibold).foregroundStyle(Palette.green).textCase(nil).lineLimit(1)
            .frame(minHeight: 44)
            .accessibilityHint("The music stays in your library.")
    }

    private func row(_ group: FfiTransferGroup, canStop: Bool) -> some View {
        let stops = canStop && !stoppable(group).isEmpty
        let removes = !stops && !group.removable.isEmpty
        return TransferRow(group: group, isBusy: services.transfers.isBusy(group)) {
            if stops {
                Button("Stop", systemImage: "stop.fill") { stop(group) }
            } else if removes {
                Button("Remove from List", systemImage: "xmark") { remove(group) }
            }
        }
        .swipeActions {
            if stops {
                Button("Stop", role: .destructive) { stop(group) }.tint(Palette.red)
            } else if removes {
                Button("Remove") { remove(group) }.tint(Palette.surfaceHighest)
            }
        }
    }

    private func stop(_ group: FfiTransferGroup) {
        if stoppable(group).count > 1 { asksAbout = group } else { Task { await services.transfers.stop(group) } }
    }

    private func remove(_ group: FfiTransferGroup) { Task { await services.transfers.remove(group) } }
}

private struct TransferRow<Action: View>: View {
    let group: FfiTransferGroup
    let isBusy: Bool
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(group.title).role(.body, weight: .semibold).foregroundStyle(Palette.text).lineLimit(2)
                Text(group.isAlbum && !group.items.isEmpty ? "\(group.artist) · \(songCount(group.items.count))" : group.artist)
                    .role(.small).foregroundStyle(Palette.textSecondary).lineLimit(2)
                Text(transferText(group)).role(.small).foregroundStyle(color)
                if group.section == .inProgress, (1..<100).contains(group.percent) {
                    ProgressView(value: Double(group.percent), total: 100).tint(Palette.green).padding(.top, 4)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if isBusy {
                ProgressView().frame(width: 44, height: 44)
            } else {
                action.labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
        }
        .padding(.vertical, 4)
    }

    private var color: Color {
        switch group.section {
        case .failed: Palette.red
        case .needsSource, .needsMatch, .needsAttention: Palette.gold
        case .completed: Palette.textSecondary
        case .inProgress: Palette.green
        }
    }
}

/// Over Home.
struct TransfersSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TransferList().pageTop("Transfers", .sheet) { Button("Close", systemImage: "xmark") { dismiss() } }
        }
    }
}
