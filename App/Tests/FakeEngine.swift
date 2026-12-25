import AVFoundation

@testable import Soulbeet

/// Plays nothing. Tests say what happens.
@MainActor
final class FakeEngine: AudioEngine {
    var onEvent: ((EngineEvent) -> Void)?
    var position = 0.0
    var duration: Double?
    private(set) var isPlaying = false
    /// What was loaded, in order, such as "a/original".
    private(set) var loaded: [String] = []
    private(set) var starts: [Double] = []
    private(set) var seeks: [Double] = []
    private(set) var currentID: UUID?
    private(set) var next: (name: String, id: UUID)?
    /// Whether a song plays as soon as it is loaded.
    var playsAtOnce = true

    private func name(_ asset: AVURLAsset) -> String { asset.url.pathComponents.suffix(2).joined(separator: "/") }

    func load(_ asset: AVURLAsset, id: UUID, at seconds: Double) {
        loaded.append(name(asset))
        starts.append(seconds)
        currentID = id
        position = seconds
        next = nil
    }

    func setNext(_ asset: AVURLAsset?, id: UUID?) {
        next = if let asset, let id { (name(asset), id) } else { nil }
    }

    func skipToNext() {
        currentID = next?.id
        next = nil
        position = 0
    }

    func play() {
        isPlaying = true
        if playsAtOnce { onEvent?(.playing) }
    }

    func pause() { isPlaying = false }
    func seek(to seconds: Double) {
        seeks.append(seconds)
        position = seconds
    }
    func stop() {
        isPlaying = false
        currentID = nil
        next = nil
    }

    // MARK: What happens

    func fail() { if let currentID { onEvent?(.failed(currentID)) } }

    func move(to seconds: Double) {
        position = seconds
        onEvent?(.moved)
    }

    /// The song ends by itself.
    func finish() {
        guard let ended = currentID else { return }
        onEvent?(.finished(ended))
        guard let next else { return }
        skipToNext()
        onEvent?(.started(next.id))
        onEvent?(.playing)
    }
}
