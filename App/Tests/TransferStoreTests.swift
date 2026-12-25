import SoulbeetCore
import Testing

@testable import Soulbeet

@MainActor
struct TransferStoreTests {
    let core = FakeCore()

    private func open(_ snapshot: FfiTransferSnapshot) async -> TransferStore {
        core.answers.transfers = snapshot
        let store = TransferStore { [core] in core }
        await store.refresh()
        return store
    }

    @Test func showsWhatNeedsAttentionFirst() async {
        let store = await open(.fake(active: 5, attention: 2))
        #expect(store.badge == 2)
        store.received(.fake(active: 5))
        #expect(store.badge == 5)
        store.received(.fake())
        #expect(store.badge == 0)
    }

    @Test func stopsOnlyWhatCanBeStopped() async {
        let group = FfiTransferGroup.fake("g", items: [.fake("a"), .fake("b", .inLibrary, canCancel: false), .fake("c")])
        let store = await open(.fake([group]))
        core.answers.transfersAfterStop = .fake()
        await store.stop(group)
        #expect(core.journal.all == ["stop a c"])
        #expect(store.snapshot?.groups.isEmpty == true && store.failure == nil && !store.isBusy(group))
    }

    @Test func aDownloadThatJustFinishedLeavesNoError() async {
        let group = FfiTransferGroup.fake("g", items: [.fake("a")])
        let store = await open(.fake([group]))
        core.answers.stopError = .TransferRefused(reason: .movedOn, gone: false)
        let done = FfiTransferItem.fake("a", .inLibrary, canCancel: false)
        core.answers.transfersAfterStop = .fake([.fake("g", .completed, ending: .inLibrary, items: [done])])
        await store.stop(group)
        #expect(store.failure == nil)
        #expect(store.groups(in: .completed).map(\.groupId) == ["g"] && store.groups(in: .inProgress).isEmpty)
    }

    @Test func aStopThatFailedIsTold() async {
        let group = FfiTransferGroup.fake("g", items: [.fake("a")])
        let store = await open(.fake([group]))
        core.answers.stopError = .Http(detail: "https://secret")
        await store.stop(group)
        #expect(store.failure == "The connection to the server failed.")
        core.answers.stopError = nil
        await store.stop(group)
        #expect(store.failure == nil)
    }

    @Test func aNewLookForgetsAnOldFailure() async {
        let group = FfiTransferGroup.fake("g", items: [.fake("a")])
        let store = await open(.fake([group]))
        core.answers.stopError = .Http(detail: "")
        await store.stop(group)
        #expect(store.failure != nil)
        await store.refresh()
        #expect(store.failure == nil)
    }

    @Test func removesWhatTheCoreAllows() async {
        let group = FfiTransferGroup.fake("g", .failed, items: [.fake("a", .failed), .fake("b", .failed)], removable: ["b"])
        let store = await open(.fake([group]))
        await store.remove(group)
        #expect(core.journal.all == ["dismiss b"])
    }

    @Test func clearsHistoryOnly() async {
        let store = await open(.fake([.fake("g", items: [.fake("a")])], history: ["x", "y"]))
        await store.clearHistory()
        #expect(core.journal.all == ["clear x y"])
    }

    @Test func forgetsTheListOfAnotherAccount() async {
        let store = await open(.fake(active: 3))
        core.answers.holdsTransfers = true
        let late = Task { await store.refresh() }
        while core.journal.all.last != "transfers" { await Task.yield() }
        store.close()
        core.answers.holdsTransfers = false
        await late.value
        #expect(store.snapshot == nil && store.badge == 0)
    }

    /// The live connection can be faster than an answer that was asked for before.
    @Test func aNewerListIsNotReplacedByAnOlderOne() async {
        let store = await open(.fake(active: 1))
        core.answers.holdsTransfers = true
        let late = Task { await store.refresh() }
        while core.journal.all.last != "transfers" { await Task.yield() }
        store.received(.fake(active: 7))
        core.answers.holdsTransfers = false
        await late.value
        #expect(store.badge == 7)
    }

    @Test func tellsHowADownloadIsGoing() {
        #expect(transferText(.fake("g", notes: [.downloading(percent: 42), .failedSongs(songs: 1)])) == "Downloading 42% · 1 failed")
        #expect(transferText(.fake("g", notes: [.queued(atSource: true, position: 3)])) == "Queued #3 at source")
        #expect(transferText(.fake("g", notes: [.needAttention(songs: 1)])) == "1 needs attention")
        #expect(transferText(.fake("g", .failed, notes: [.problem(problem: .diskFull)])) == "The server is out of space")
        #expect(transferText(.fake("g", .completed, ending: .inLibrary)) == "In library")
        #expect(transferText(.fake("g", .needsSource)) == "Choose a source on the Soulbeet website.")
        #expect(transferText(.fake("g", .needsMatch)) == "Choose a match on the Soulbeet website.")
    }

    @Test func countsStopAtNine() {
        #expect(countText(0) == nil && countText(9) == "9" && countText(10) == "9+")
    }
}
