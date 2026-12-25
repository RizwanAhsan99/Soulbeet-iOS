import Foundation
import SoulbeetCore

/// Where the music is, in words.
struct MusicPlace: Equatable {
    /// The device that is controlled.
    struct There {
        var id = ""
        var name: String
        var isAway = false
    }

    enum Tone { case quiet, playing, warning }

    let line: String
    let detail: String
    var tone = Tone.quiet
    /// The device to draw, nil for this iPhone.
    var device: String?
    var isMoving = false
    /// For the player, when the music is not simply here.
    var alone: String?
}

func musicPlace(
    move: FfiDeviceMove?, there: MusicPlace.There?, ownName: String, hasMusic: Bool, isPlaying: Bool
) -> MusicPlace {
    if let move { return move.isMoving ? onTheWay(move) : notAnswered(move) }
    guard let there else {
        guard hasMusic else { return MusicPlace(line: "Nothing playing here", detail: ownName) }
        return MusicPlace(
            line: "\(isPlaying ? "Playing" : "Paused") on this iPhone", detail: ownName, tone: isPlaying ? .playing : .quiet)
    }
    let name = shortName(there.name)
    if there.isAway {
        let line = withDotsOnce("Reconnecting to \(name)…")
        return MusicPlace(line: line, detail: "Soulbeet keeps trying.", device: there.id, alone: line)
    }
    let line = "\(!hasMusic ? "Nothing playing" : isPlaying ? "Playing" : "Paused") on \(name)"
    return MusicPlace(
        line: line, detail: "You control it from here", tone: hasMusic && isPlaying ? .playing : .quiet, device: there.id,
        alone: line)
}

private func onTheWay(_ move: FfiDeviceMove) -> MusicPlace {
    let line = move.to.map { withDotsOnce("Moving to \(shortName($0.name))…") } ?? "Moving here…"
    let place = move.from.map { "on \(shortName($0.name))" } ?? "here"
    return MusicPlace(
        line: line, detail: move.playing ? "Paused \(place) for a moment" : "It stays paused", device: move.to?.deviceId,
        isMoving: true, alone: line)
}

private func notAnswered(_ move: FfiDeviceMove) -> MusicPlace {
    let line = "\(shortName((move.to ?? move.from)?.name ?? "")) did not answer"
    let time = playingTime(Int64(move.positionMs / 1000))
    let detail =
        if move.to == nil {
            "The music did not arrive"
        } else {
            "Paused on \(move.from.map { shortName($0.name) } ?? "this iPhone") at \(time)"
        }
    return MusicPlace(line: line, detail: detail, tone: .warning, alone: move.from == nil ? "\(line). Paused here." : line)
}

/// `song` is the title that is shown now.
func deviceLine(_ music: FfiMusicThere, song: String?) -> String {
    switch music {
    case .nothing: "Nothing playing"
    case .same(let isPlaying): "\(isPlaying ? "Playing" : "Paused") · \(song ?? "Its own queue")"
    case .own(let title, let isPlaying): "\(isPlaying ? "Playing" : "Paused") · \(title ?? "Its own queue")"
    }
}

/// What becomes of the music with each of the two answers. `gives` is the song that would be replaced.
func answerTexts(to device: FfiMoveEnd, isHere: Bool, gives: String?, from: FfiMoveEnd?, isPlaying: Bool) -> [String] {
    let place = isHere ? "here" : "there"
    let source = from.map { shortName($0.name) } ?? "this iPhone"
    let loses = gives.map { "Replaces “\($0)” and its queue." } ?? "Replaces the other queue."
    let stays =
        if isPlaying, from != nil {
            "\(source) keeps playing without you."
        } else if isHere {
            ""
        } else if isPlaying {
            "This iPhone pauses and controls \(shortName(device.name))."
        } else {
            "You control \(shortName(device.name)) from here."
        }
    let already = isHere ? "Already here, paused." : "Already there."
    return ["Moves \(place) from \(source). \(loses)", stays.isEmpty ? already : "\(already) \(stays)"]
}

/// Leaves room for what is said about the device. Its number is never cut.
func shortName(_ name: String, longest: Int = 24) -> String {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let number = name.range(of: #" \(\d+\)$"#, options: .regularExpression).map { String(name[$0]) } ?? ""
    let words = name.dropLast(number.count)
    let room = max(2, longest - number.count)
    guard words.count > room else { return name }
    return words.prefix(room - 1).trimmingCharacters(in: .whitespaces) + "…" + number
}

/// After a name that was cut.
private func withDotsOnce(_ text: String) -> String { text.replacing("……", with: "…") }

func deviceIcon(_ platform: FfiDevicePlatform?) -> String {
    switch platform {
    case nil: "iphone"
    case .web: "laptopcomputer"
    case .desktop: "desktopcomputer"
    case .android: "smartphone"
    case .androidAuto: "car"
    }
}

extension AppServices {
    /// Where the music on the screen is.
    var place: MusicPlace {
        musicPlace(
            move: mover.open,
            there: remote.device.map { .init(id: $0.deviceId, name: $0.name, isAway: remote.isAway) },
            ownName: devices.ownName, hasMusic: shown.queue.current != nil, isPlaying: shown.isActive)
    }

    /// Another device plays, and the iPhone does not control it.
    var playingElsewhere: FfiConnectDevice? {
        guard remote.device == nil, let id = devices.activeID else { return nil }
        return devices.devices.first { $0.deviceId == id && $0.snapshot?.isPlaying == true }
    }

    /// The number on the Activity tab: songs on their way to this iPhone, and what the server is busy with.
    var activityCount: Int { downloads.remaining + transfers.badge }

    /// Also without a song, so that Devices can be reached.
    var showsPlayer: Bool { shown.queue.current != nil || remote.device != nil || playingElsewhere != nil }

    /// The device where music plays that is not this iPhone.
    var otherDeviceName: String? {
        if let device = remote.device { return shortName(device.name) }
        return playingElsewhere.map { shortName(devices.name(of: $0.deviceId)) }
    }
}
