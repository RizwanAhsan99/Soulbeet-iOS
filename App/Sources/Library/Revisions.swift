import SoulbeetCore

/// The server's counters for each area of the library. A higher number means something changed.
struct Revisions {
    private var epoch: String?
    private var numbers: [String: UInt64] = [:]
    private static let areas: Set = ["library", "playlists", "curation", "mixes", "discovery", "settings"]

    /// Whether anything changed since the last connection. The counters start again with the server.
    mutating func connected(epoch: String, _ revisions: FfiDomainRevisions) -> Bool {
        let new = [
            "library": revisions.library, "playlists": revisions.playlists, "curation": revisions.curation,
            "mixes": revisions.mixes, "discovery": revisions.discovery, "settings": revisions.settings,
        ]
        defer {
            self.epoch = epoch
            numbers = new
        }
        return epoch != self.epoch || new.contains { $0.value > numbers[$0.key] ?? 0 }
    }

    /// Whether this announcement is new and about the library.
    mutating func changed(area: String, number: UInt64) -> Bool {
        guard Self.areas.contains(area) else { return false }
        if let known = numbers[area], number <= known { return false }
        numbers[area] = number
        return true
    }
}
