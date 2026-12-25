import SoulbeetCore

/// The core calls the original file "losslessFlac", whatever its type. Never ask for Opus: iOS may not play it.
func songFormat(for song: FfiTrack, isLimited: Bool, mobile: MobileQuality) -> FfiAudioQualityProfile {
    guard playsDirectly(suffix: song.suffix) else { return mp3Fallback(isLimited: isLimited, mobile: mobile) }
    guard isLimited, let most = mobile.bitRate else { return .losslessFlac }
    let isLarge = song.isLossless || (song.bitRate ?? 0) > Int64(most)
    return isLarge ? mp3Fallback(isLimited: true, mobile: mobile) : .losslessFlac
}

func mp3Fallback(isLimited: Bool, mobile: MobileQuality) -> FfiAudioQualityProfile {
    .customTranscode(format: "mp3", maxBitRate: isLimited ? mobile.bitRate ?? 320 : 320)
}
