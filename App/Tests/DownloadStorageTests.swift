import Foundation
import Testing

@testable import Soulbeet

struct DownloadStorageTests {
    private let root: URL
    private let folder: URL
    private let storage: DownloadStorage

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "DownloadStorageTests-\(UUID().uuidString)")
        folder = root.appending(path: "Audio")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        storage = DownloadStorage(folder: folder)
    }

    @Test func findsTheSongAfterTheFolderMoves() throws {
        defer { cleanUp() }
        let address = try #require(try publishSample(bytes: 1_000))
        #expect(address.hasPrefix("content://soulbeet-ios/"))
        let new = root.appending(path: "Moved")
        try FileManager.default.moveItem(at: folder, to: new)

        let moved = DownloadStorage(folder: new)
        #expect(moved.sizes(uris: [address]) == [1_000])
        #expect(moved.fileURL(for: address)?.deletingLastPathComponent().path == new.path)
        #expect(storage.sizes(uris: [address]) == [-1])
    }

    @Test func givesEverySongItsOwnAddress() throws {
        defer { cleanUp() }
        let first = try #require(try publishSample(bytes: 10))
        let second = try #require(try publishSample(bytes: 10))
        #expect(first != second)
        #expect(storage.sizes(uris: [first, second]) == [10, 10])
    }

    @Test func keepsTheFormatInTheAddress() throws {
        defer { cleanUp() }
        #expect(try #require(try publishSample(bytes: 1, format: "m4a")).hasSuffix(".m4a"))
    }

    /// A song that arrives after signing out must not leave anything behind.
    @Test func refusesASongAfterTheLibraryWasDeleted() throws {
        let source = FileManager.default.temporaryDirectory.appending(path: "late-\(UUID().uuidString).part")
        try Data([1]).write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        cleanUp()
        let address = storage.publish(
            destination: "soulbeet-ios", sourcePath: source.path, artist: "", title: "", format: "mp3")
        #expect(address == nil && !FileManager.default.fileExists(atPath: root.path))
    }

    /// The next account's library is in a folder with the same name.
    @Test func refusesASongForTheLibraryBefore() throws {
        let source = FileManager.default.temporaryDirectory.appending(path: "late-\(UUID().uuidString).part")
        try Data([1]).write(to: source)
        defer {
            try? FileManager.default.removeItem(at: source)
            cleanUp()
        }
        cleanUp()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let address = storage.publish(
            destination: "soulbeet-ios", sourcePath: source.path, artist: "", title: "", format: "mp3")
        #expect(address == nil && !FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func leavesTheSourceInPlace() throws {
        defer { cleanUp() }
        _ = try #require(try publishSample(bytes: 5))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func reportsMissingFiles() {
        defer { cleanUp() }
        #expect(storage.sizes(uris: [missing]) == [-1])
    }

    @Test func removesSongs() throws {
        defer { cleanUp() }
        let address = try #require(try publishSample(bytes: 5))
        #expect(storage.remove(uri: address))
        #expect(storage.sizes(uris: [address]) == [-1])
    }

    @Test func removingAMissingFileSucceeds() {
        defer { cleanUp() }
        #expect(storage.remove(uri: missing))
    }

    @Test func leavesNothingBehindWhenCopyFails() throws {
        defer { cleanUp() }
        _ = try publishSample(bytes: 1)
        try FileManager.default.removeItem(at: source)
        let before = try files()
        #expect(publish(format: "flac") == nil)
        #expect(try files() == before)
    }

    /// The app was stopped in the middle of a copy.
    @Test func clearsUnfinishedCopiesAtTheStart() throws {
        defer { cleanUp() }
        let address = try #require(try publishSample(bytes: 5))
        try Data(count: 9).write(to: folder.appending(path: "\(UUID().uuidString).partial"))
        let restarted = DownloadStorage(folder: folder)
        #expect(try files().count == 1)
        #expect(restarted.sizes(uris: [address]) == [5])
    }

    @Test(arguments: ["", "../x", "a/b", "flac.x", "toolong", "mp3 ", "é"])
    func refusesStrangeFormats(format: String) throws {
        defer { cleanUp() }
        #expect(try publishSample(bytes: 1, format: format) == nil)
    }

    @Test(arguments: [
        "content://soulbeet-ios/../secret.mp3", "content://soulbeet-ios/a/b.mp3",
        "content://soulbeet-ios/%2e%2e%2fsecret.mp3", "content://soulbeet-ios/.hidden",
        "content://other/a.mp3", "file:///etc/hosts", "content://soulbeet-ios/", "content://soulbeet-ios/..",
    ])
    func refusesAddressesOutsideTheFolder(address: String) throws {
        defer { cleanUp() }
        let secret = root.appending(path: "secret.mp3")
        try Data(count: 3).write(to: secret)
        #expect(storage.fileURL(for: address) == nil)
        #expect(storage.sizes(uris: [address]) == [-2])
        #expect(storage.remove(uri: address) == false)
        #expect(FileManager.default.fileExists(atPath: secret.path))
    }

    private let missing = "content://soulbeet-ios/\(UUID().uuidString).flac"
    private var source: URL { root.appending(path: "source") }

    private func publishSample(bytes: Int, format: String = "flac") throws -> String? {
        try Data(count: bytes).write(to: source)
        return publish(format: format)
    }

    private func publish(format: String) -> String? {
        storage.publish(
            destination: "soulbeet-ios", sourcePath: source.path, artist: "A/B", title: "../C", format: format)
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: root) }
}
