import SoulbeetCore
import Testing

@testable import Soulbeet

struct RevisionsTests {
    private func numbers(_ all: UInt64, curation: UInt64? = nil, notifications: UInt64? = nil) -> FfiDomainRevisions {
        FfiDomainRevisions(
            library: all, playlists: all, curation: curation ?? all, mixes: all, discovery: all, settings: all,
            notifications: notifications ?? all)
    }

    @Test func syncsAfterAConnectionOnlyWhenSomethingChanged() {
        var known = Revisions()
        let answers = [
            known.connected(epoch: "a", numbers(5)),
            known.connected(epoch: "a", numbers(5)),
            known.connected(epoch: "a", numbers(5, curation: 6)),
            known.connected(epoch: "a", numbers(5, curation: 6)),
            known.connected(epoch: "a", numbers(5, curation: 6, notifications: 9)),
        ]
        #expect(answers == [true, false, true, false, false])
    }

    /// A server that started again counts from the beginning.
    @Test func syncsAfterTheServerStartedAgain() {
        var known = Revisions()
        let answers = [
            known.connected(epoch: "a", numbers(5)),
            known.connected(epoch: "b", numbers(1)),
            known.connected(epoch: "b", numbers(1)),
            known.changed(area: "curation", number: 2),
        ]
        #expect(answers == [true, true, false, true])
    }

    @Test(arguments: ["library", "playlists", "curation", "mixes", "discovery", "settings"])
    func syncsForEveryNewChangeOnce(area: String) {
        var known = Revisions()
        _ = known.connected(epoch: "a", numbers(5))
        let answers = [5, 7, 7, 6, 8].map { known.changed(area: area, number: $0) }
        #expect(answers == [false, true, false, false, true])
    }

    @Test func ignoresAreasOutsideTheLibrary() {
        var known = Revisions()
        let answers = ["notifications", "new"].map { known.changed(area: $0, number: 99) }
        #expect(answers == [false, false])
    }
}
