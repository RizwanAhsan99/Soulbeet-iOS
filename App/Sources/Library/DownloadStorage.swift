import Foundation
import SoulbeetCore

/// Keeps downloads under addresses that hold only a file name, never the folder.
/// iOS can move the app's folder when the app is installed again, so a full path would break.
///
/// The core calls this from its own threads. Nothing here may call the core.
final class DownloadStorage: SharedAudioStorage {
    private static let name = "soulbeet-ios"
    private static let prefix = "content://\(name)/"
    private static let unfinished = "partial"
    private let folder: URL
    /// The folder of this library, not only its name.
    private let library: Int?

    init(folder: URL) {
        self.folder = folder
        library = Self.number(of: folder.deletingLastPathComponent())
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == Self.unfinished {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// The song's place right now, or nil when the address is not one of ours.
    func fileURL(for address: String) -> URL? {
        guard address.hasPrefix(Self.prefix) else { return nil }
        let file = address.dropFirst(Self.prefix.count)
        let parts = file.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) != nil, Self.isFormat(parts[1]) else { return nil }
        return folder.appending(path: String(file), directoryHint: .notDirectory)
    }

    func destination() -> String? { Self.name }

    func publish(destination: String, sourcePath: String, artist: String, title: String, format: String) -> String? {
        guard destination == Self.name, Self.isFormat(format) else { return nil }
        let id = UUID().uuidString
        let copy = folder.appending(path: "\(id).\(Self.unfinished)", directoryHint: .notDirectory)
        let address = "\(Self.prefix)\(id).\(format)"
        guard let final = fileURL(for: address) else { return nil }
        do {
            // A song can arrive after its library was deleted, or after the next account's took its place.
            guard library != nil, Self.number(of: folder.deletingLastPathComponent()) == library else { return nil }
            if !FileManager.default.fileExists(atPath: folder.path) {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            }
            try FileManager.default.copyItem(at: URL(filePath: sourcePath), to: copy)
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: copy.path)
            try FileManager.default.moveItem(at: copy, to: final)
            return address
        } catch {
            try? FileManager.default.removeItem(at: copy)
            return nil
        }
    }

    func sizes(uris: [String]) -> [Int64] {
        uris.map { address in
            guard let file = fileURL(for: address) else { return -2 }
            do {
                let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber
                return size?.int64Value ?? -2
            } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
                return -1
            } catch {
                return -2
            }
        }
    }

    func remove(uri: String) -> Bool {
        guard let file = fileURL(for: uri) else { return false }
        do {
            try FileManager.default.removeItem(at: file)
            return true
        } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
            return true
        } catch {
            return false
        }
    }

    private static func number(of folder: URL) -> Int? {
        try? FileManager.default.attributesOfItem(atPath: folder.path)[.systemFileNumber] as? Int
    }

    private static func isFormat(_ text: some StringProtocol) -> Bool {
        (1...5).contains(text.utf8.count) && text.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
        }
    }
}
