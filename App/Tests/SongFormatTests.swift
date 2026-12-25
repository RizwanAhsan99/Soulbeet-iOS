import SoulbeetCore
import Testing

@testable import Soulbeet

private let mp3High = FfiAudioQualityProfile.customTranscode(format: "mp3", maxBitRate: 320)
private let mp3Low = FfiAudioQualityProfile.customTranscode(format: "mp3", maxBitRate: 192)

struct SongFormatTests {
    @Test(arguments: [
        (FfiTrack.fake("flac", suffix: "flac", bitRate: 900, isLossless: true), FfiAudioQualityProfile.losslessFlac, mp3Low),
        (.fake("320", bitRate: 320), .losslessFlac, mp3Low),
        (.fake("192", bitRate: 192), .losslessFlac, .losslessFlac),
        (.fake("aac", suffix: "m4a", bitRate: nil), .losslessFlac, .losslessFlac),
        (.fake("alac", suffix: "m4a", bitRate: nil, isLossless: true), .losslessFlac, mp3Low),
        (.fake("wav", suffix: "WAV", bitRate: 1411), .losslessFlac, mp3Low),
        (.fake("opus", suffix: "opus", bitRate: 128), mp3High, mp3Low),
        (.fake("ogg", suffix: "ogg", bitRate: 500), mp3High, mp3Low),
        (.fake("unknown", suffix: nil, bitRate: nil), mp3High, mp3Low),
    ])
    func choosesAFormat(song: FfiTrack, wifi: FfiAudioQualityProfile, mobile: FfiAudioQualityProfile) {
        #expect(songFormat(for: song, isLimited: false) == wifi)
        #expect(songFormat(for: song, isLimited: true) == mobile)
    }

    @Test func fallsBackToMP3() {
        #expect(mp3Fallback(isLimited: false) == mp3High && mp3Fallback(isLimited: true) == mp3Low)
    }
}
