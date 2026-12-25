import Foundation
import SoulbeetCore

/// The player on the screen: the iPhone's own, or that of the device it controls.
@MainActor
protocol ShownPlayer: AnyObject {
    var queue: PlayQueue { get }
    var songs: [String: FfiTrack] { get }
    var state: PlayerService.State { get }
    var source: PlaylistSource? { get }
    var position: Double { get }
    var exactPosition: Double { get }
    var duration: Double { get }
    var canReorder: Bool { get }
    /// Another device can play songs that this library does not have. Nobody can rate them here.
    func isInLibrary(_ songID: String) -> Bool

    func togglePlay()
    func next()
    func previous()
    func jump(to id: UUID)
    func seek(to seconds: Double)
    func remove(_ id: UUID)
    func playNext(_ songs: [FfiTrack])
    func addToQueue(_ songs: [FfiTrack])
    func move(fromOffsets source: IndexSet, toOffset target: Int)
    func setShuffled(_ on: Bool)
    func setRepeatMode(_ mode: PlayQueue.RepeatMode)
}

extension ShownPlayer {
    var currentSong: FfiTrack? { queue.current.flatMap { songs[$0.songID] } }
    var isActive: Bool { state == .playing || state == .loading }
}

extension PlayerService: ShownPlayer {
    var canReorder: Bool { true }
    func isInLibrary(_ songID: String) -> Bool { true }
}

func notReachedText(_ name: String) -> String { "Couldn’t reach \(name). Nothing was changed." }
