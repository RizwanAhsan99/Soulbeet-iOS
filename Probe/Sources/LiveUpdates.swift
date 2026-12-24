import Foundation
import SoulbeetCore

struct Heart: Equatable, Sendable {
    let songID: String
    let isOn: Bool
}

/// What the server says while the app is connected.
enum LiveUpdate: Equatable, Sendable {
    case connected
    case changed(area: String, number: UInt64, heart: Heart?)
    case missed(UInt64)

    var heart: Heart? {
        if case .changed(_, _, let heart) = self { heart } else { nil }
    }

    var text: String {
        switch self {
        case .connected: "Live updates connected."
        case .changed(let area, let number, let heart):
            "Live update: \(area) \(number)\(heart.map { $0.isOn ? ", heart added" : ", heart removed" } ?? "")."
        case .missed(let count): "Live updates: \(count) missed."
        }
    }
}

func wantsLiveUpdates(onScreen: Bool, playing: Bool) -> Bool { onScreen || playing }

/// The core calls this on its own threads. Updates reach the main actor in the order they came.
final class LiveUpdateListener: TransferEventListener {
    private let deliver: @MainActor @Sendable (LiveUpdate) -> Void

    init(deliver: @escaping @MainActor @Sendable (LiveUpdate) -> Void) {
        self.deliver = deliver
    }

    func onRevisionsSync(serverEpoch: String, revisions: FfiDomainRevisions) { send(.connected) }

    func onDomainChanged(domain: String, rev: UInt64, curationPatch: FfiCurationPatch?, resourceId: String?) {
        let heart = curationPatch.flatMap { patch in patch.starred.map { Heart(songID: patch.songId, isOn: $0) } }
        send(.changed(area: domain, number: rev, heart: heart))
    }

    func onEventsLagged(skipped: UInt64) { send(.missed(skipped)) }

    func onTransfersChanged(snapshot: FfiTransferSnapshot) {}
    func onTransferImported(item: String, title: String, batchId: String?) {}
    func onAcquireAndPlay(event: FfiAcquireAndPlayEvent) {}
    func onAutoDownload(event: FfiAutoDownloadEvent) {}
    func onNotificationReceived(notification: FfiUserNotification, rev: UInt64) {}

    private func send(_ update: LiveUpdate) {
        DispatchQueue.main.async { [deliver] in deliver(update) }
    }
}
