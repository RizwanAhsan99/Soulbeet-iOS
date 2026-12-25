import SoulbeetCore

/// The core calls the original file "losslessFlac", whatever its type. Never ask for Opus: iOS may not play it.
func songFormat(for song: FfiTrack, isLimited: Bool) -> FfiAudioQualityProfile {
    guard playsDirectly(suffix: song.suffix) else { return mp3Fallback(isLimited: isLimited) }
    let isLarge = song.isLossless || (song.bitRate ?? 0) > 192
    return isLimited && isLarge ? mp3Fallback(isLimited: true) : .losslessFlac
}

func mp3Fallback(isLimited: Bool) -> FfiAudioQualityProfile {
    .customTranscode(format: "mp3", maxBitRate: isLimited ? 192 : 320)
}
