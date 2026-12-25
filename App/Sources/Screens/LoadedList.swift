import SwiftUI

enum ListState: Equatable {
    case syncing, empty, offline, ready

    static func of(isEmpty: Bool, hasSynced: Bool, status: SyncService.Status) -> ListState {
        guard isEmpty else { return .ready }
        guard !hasSynced else { return .empty }
        return switch status {
        case .idle, .syncing: .syncing
        case .offline, .failed: .offline
        }
    }
}

/// Loads something from the library, loads it again after every sync and change, and says why there is nothing.
struct Loaded<Value, Content: View>: View {
    let emptyText: LocalizedStringKey
    let emptyIcon: String
    let load: () async throws -> Value
    let isEmpty: (Value) -> Bool
    @ViewBuilder let content: (Value) -> Content

    @Environment(AppServices.self) private var services
    @State private var value: Value?
    @State private var error: String?

    var body: some View {
        ZStack {
            if let value, !isEmpty(value) {
                content(value)
            } else if let error {
                ContentUnavailableView("Could Not Read Your Library", systemImage: "exclamationmark.triangle",
                    description: Text(error))
            } else if value != nil {
                NothingHere(text: emptyText, icon: emptyIcon)
            }
        }
        .refreshable { await services.sync.syncNow() }
        .task(id: services.moment) {
            do {
                let new = try await load()
                guard !Task.isCancelled else { return }
                value = new
                error = nil
            } catch {
                self.error = plainText(error)
            }
        }
    }
}

/// Why a list is empty.
struct NothingHere: View {
    let text: LocalizedStringKey
    let icon: String
    @Environment(AppServices.self) private var services

    var body: some View {
        switch ListState.of(isEmpty: true, hasSynced: services.hasSynced, status: services.sync.status) {
        case .syncing:
            ContentUnavailableView {
                ProgressView()
            } description: {
                Text("Getting your library")
            }
        case .offline:
            ContentUnavailableView("Not on Your iPhone Yet", systemImage: "wifi.slash",
                description: Text("Your library appears here once the server can be reached."))
        case .empty, .ready:
            ContentUnavailableView(text, systemImage: icon)
        }
    }
}
