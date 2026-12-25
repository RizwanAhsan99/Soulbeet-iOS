import Foundation
import Observation
import SoulbeetCore

/// Moves the iPhone's music to a Google Cast speaker and back.
@MainActor
@Observable
final class CastService {
    enum State: Equatable {
        case none
        case connecting(CastSpeaker)
        case on(CastSpeaker)
        /// The speaker does not answer. It may still play.
        case reconnecting(CastSpeaker)
    }

    private(set) var state = State.none
    /// Of the speaker, between 0 and 1.
    private(set) var volume: Double?
    let finder = CastFinder()

    /// The speaker with the music.
    var speaker: CastSpeaker? {
        switch state {
        case .on(let speaker), .reconnecting(let speaker): speaker
        case .none, .connecting: nil
        }
    }

    /// The one that has the music.
    @ObservationIgnored private var engine: CastEngine?
    /// The one that is asked.
    @ObservationIgnored private var asked: CastEngine?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var isOnScreen = true

    @ObservationIgnored private let player: PlayerService
    @ObservationIgnored private let connection: Connection
    @ObservationIgnored private let open: (CastSpeaker) -> any CastChannel
    @ObservationIgnored private let limits: (answer: Duration, again: Duration, pause: Duration)

    init(
        player: PlayerService, connection: Connection, open: @escaping (CastSpeaker) -> any CastChannel = { $0.open() },
        limits: (answer: Duration, again: Duration, pause: Duration) = (.seconds(10), .seconds(15), .seconds(1))
    ) {
        self.player = player
        self.connection = connection
        self.open = open
        self.limits = limits
        follow({ connection.settings.isOfflineOnly }) { [weak self] isOn in
            if isOn { self?.leave(paused: true) }
        }
    }

    // MARK: Moving

    func move(to speaker: CastSpeaker) {
        if case .connecting = state { return }
        guard self.speaker != speaker, !connection.settings.isOfflineOnly else { return }
        let before = state
        state = .connecting(speaker)
        waiting?.cancel()
        waiting = Task {
            guard await player.canLeave() else {
                state = before
                return player.tell("Your server does not let speakers play its music.")
            }
            guard !Task.isCancelled else { return }
            ask(speaker, before)
            do { try await Task.sleep(for: limits.answer) } catch { return }
            notReached(speaker, before)
        }
    }

    private func ask(_ speaker: CastSpeaker, _ before: State) {
        let new = CastEngine()
        asked = new
        new.onReady = { [weak self] in self?.reached(speaker) }
        new.onLost = { [weak self] _ in self?.notReached(speaker, before) }
        new.connect(open(speaker))
    }

    private func reached(_ speaker: CastSpeaker) {
        guard let new = asked else { return }
        waiting?.cancel()
        asked = nil
        let old = engine
        engine = new
        new.onReady = { [weak self] in self?.back(on: speaker) }
        new.onLost = { [weak self] in self?.lost(speaker, $0) }
        new.onVolume = { [weak self] in self?.volume = $0 }
        volume = new.volume
        state = .on(speaker)
        player.setEngine(new, isElsewhere: true)
        old?.quit()
    }

    private func notReached(_ speaker: CastSpeaker, _ before: State) {
        guard asked != nil else { return }
        waiting?.cancel()
        asked?.quit()
        asked = nil
        state = before
        player.tell("Couldn’t reach \(shortName(speaker.name)). Nothing was changed.")
    }

    /// The music goes on here, or stays paused.
    func moveBack() { leave(paused: false) }

    private func leave(paused: Bool) {
        waiting?.cancel()
        waiting = nil
        asked?.quit()
        asked = nil
        state = .none
        volume = nil
        guard let old = engine else { return }
        engine = nil
        if paused { player.pause() }
        player.playHere()
        old.quit()
    }

    /// Before the account is closed.
    func close() {
        leave(paused: true)
        finder.stop()
    }

    // MARK: Losing it

    private func lost(_ speaker: CastSpeaker, _ loss: CastEngine.Loss) {
        guard engine != nil else { return }
        let name = shortName(speaker.name)
        switch loss {
        case .connection:
            if case .reconnecting = state { return }
            state = .reconnecting(speaker)
            if isOnScreen { tryAgain(speaker) }
        case .takenOver:
            leave(paused: true)
            player.tell("\(name) is playing something else.")
        case .closed:
            leave(paused: true)
            player.tell("\(name) stopped playing.")
        }
    }

    private func tryAgain(_ speaker: CastSpeaker) {
        waiting?.cancel()
        let end = ContinuousClock.now + limits.again
        waiting = Task {
            while ContinuousClock.now < end {
                guard let engine else { return }
                engine.connect(open(speaker), joining: engine.session)
                do { try await Task.sleep(for: limits.pause * 5) } catch { return }
            }
            guard !Task.isCancelled else { return }
            leave(paused: true)
            player.tell("Lost the connection to \(shortName(speaker.name)). It may still be playing.")
        }
    }

    private func back(on speaker: CastSpeaker) {
        waiting?.cancel()
        state = .on(speaker)
    }

    /// iOS closes the line while the iPhone is locked. That is not the speaker's fault.
    func screenChanged(isOnScreen: Bool) {
        guard self.isOnScreen != isOnScreen else { return }
        self.isOnScreen = isOnScreen
        guard case .reconnecting(let speaker) = state else { return isOnScreen ? engine?.look() ?? () : () }
        if isOnScreen { tryAgain(speaker) } else { waiting?.cancel() }
    }

    func setVolume(_ level: Double) {
        volume = level
        engine?.setVolume(level)
    }
}
