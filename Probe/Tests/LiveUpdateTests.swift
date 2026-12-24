import Foundation
import SoulbeetCore
import Testing
@testable import SoulbeetProbe

@MainActor
struct LiveUpdateTests {
    private final class Inbox {
        var updates: [LiveUpdate] = []
    }

    private func received(_ count: Int, from send: @escaping @Sendable (LiveUpdateListener) -> Void) async throws -> [LiveUpdate] {
        let inbox = Inbox()
        let listener = LiveUpdateListener { [weak inbox] in inbox?.updates.append($0) }
        DispatchQueue.global().async { send(listener) }
        for _ in 0..<200 where inbox.updates.count < count { try await Task.sleep(for: .milliseconds(10)) }
        return inbox.updates
    }

    @Test func deliversAHeartFromAnotherThread() async throws {
        let updates = try await received(1) {
            $0.onDomainChanged(domain: "curation", rev: 7, curationPatch: patch(starred: true), resourceId: "a")
        }
        #expect(updates == [.changed(area: "curation", number: 7, heart: Heart(songID: "a", isOn: true))])
    }

    @Test func keepsTheOrderOfHearts() async throws {
        let updates = try await received(100) { listener in
            for number in 0..<100 {
                listener.onDomainChanged(
                    domain: "curation", rev: UInt64(number), curationPatch: patch(starred: number % 2 == 0), resourceId: nil)
            }
        }
        #expect(updates.compactMap(\.heart?.isOn) == (0..<100).map { $0 % 2 == 0 })
    }

    @Test func aRatingIsNotAHeart() async throws {
        let updates = try await received(1) {
            $0.onDomainChanged(domain: "curation", rev: 8, curationPatch: patch(starred: nil), resourceId: "a")
        }
        #expect(updates == [.changed(area: "curation", number: 8, heart: nil)])
    }

    @Test func reportsConnectionAndMissedUpdates() async throws {
        let updates = try await received(2) {
            $0.onRevisionsSync(
                serverEpoch: "secret-epoch",
                revisions: FfiDomainRevisions(
                    library: 1, playlists: 2, curation: 3, mixes: 4, discovery: 5, settings: 6, notifications: 7))
            $0.onEventsLagged(skipped: 12)
        }
        #expect(updates == [.connected, .missed(12)])
    }

    @Test func theLogNamesNoSong() {
        let text = LiveUpdate.changed(area: "curation", number: 7, heart: Heart(songID: "song-id", isOn: false)).text
        #expect(text == "Live update: curation 7, heart removed.")
    }

    @Test(arguments: [(true, false, true), (true, true, true), (false, true, true), (false, false, false)])
    func staysConnectedOnScreenOrWhilePlaying(onScreen: Bool, playing: Bool, expected: Bool) {
        #expect(wantsLiveUpdates(onScreen: onScreen, playing: playing) == expected)
    }
}

private func patch(starred: Bool?) -> FfiCurationPatch {
    FfiCurationPatch(songId: "a", starred: starred, rating: starred == nil ? 4 : nil, dropped: nil, kept: nil)
}
