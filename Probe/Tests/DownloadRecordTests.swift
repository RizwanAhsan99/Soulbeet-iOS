import Foundation
import SoulbeetCore
import Testing

@testable import SoulbeetProbe

struct DownloadRecordTests {
    private let record = DownloadRecord(home: "/old", sizes: ["a": 10, "b": 20])

    @Test func passesWhenEverySongIsStillWhole() {
        #expect(record.lost(from: [song("a", 10), song("b", 20), song("new", 5)]) == 0)
    }

    @Test func countsMissingAndShortenedSongs() {
        #expect(record.lost(from: []) == 2)
        #expect(record.lost(from: [song("a", 10), song("b", 19)]) == 1)
    }

    @Test func survivesARestart() throws {
        let defaults = try #require(UserDefaults(suiteName: "DownloadRecordTests-\(UUID().uuidString)"))
        #expect(DownloadRecord.load(from: defaults) == nil)
        record.save(to: defaults)
        #expect(DownloadRecord.load(from: defaults) == record)
    }

    private func song(_ id: String, _ size: UInt64) -> FfiDownloadOutcome {
        FfiDownloadOutcome(
            trackId: id, localPath: "content://soulbeet-ios/x.flac", format: "flac", bitRate: nil, sizeBytes: size,
            pinned: true, pinSource: nil, downloadedAt: 0, lastAccessedAt: 0)
    }
}
