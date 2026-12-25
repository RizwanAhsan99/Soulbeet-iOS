import SwiftUI

/// What this iPhone downloads, then what the server does, in the order of Soulbeet's website.
enum ActivitySection: String, MenuSection {
    case downloads, transfers, imports, upgrades, history

    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .downloads: "arrow.down.to.line"
        case .transfers: "arrow.down.circle"
        case .imports: "square.and.arrow.down"
        case .upgrades: "arrow.up.circle"
        case .history: "clock"
        }
    }
}

struct ActivityScreen: View {
    @State var section = ActivitySection.transfers
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Group {
            switch section {
            case .downloads: DownloadsList()
            case .transfers: TransferList()
            case .imports: ImportsList()
            case .upgrades: UpgradesList()
            case .history: HistoryList()
            }
        }
        .pinnedAtTop { SectionMenu(section: $section) }
        .pageTop("Activity", .first)
        .onChange(of: navigator.transfersAsked) { section = .transfers }
    }
}
