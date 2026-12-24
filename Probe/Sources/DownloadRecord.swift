import Foundation
import SoulbeetCore

/// What was downloaded and where the app lived then, to find out at a later start what survived.
struct DownloadRecord: Codable, Equatable {
    var home: String
    var sizes: [String: UInt64]

    /// The core lists only songs whose file is there with its full size.
    func lost(from offline: [FfiDownloadOutcome]) -> Int {
        let found = Dictionary(offline.map { ($0.trackId, $0.sizeBytes) }, uniquingKeysWith: { first, _ in first })
        return sizes.count { found[$0.key] != $0.value }
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: "downloadRecord")
    }

    static func load(from defaults: UserDefaults = .standard) -> DownloadRecord? {
        defaults.data(forKey: "downloadRecord").flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }
}
