import Foundation
import Testing

@testable import Soulbeet

struct LyricsTests {
    private func lyrics(_ json: String) throws -> Lyrics? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return Lyrics(try decoder.decode([LyricsAnswer].self, from: Data(json.utf8)))
    }

    private func timed(offset: String = "null") throws -> Lyrics {
        try #require(
            try lyrics(
                #"[{"display_artist":null,"display_title":null,"lang":"eng","synced":true,"offset_ms":\#(offset),"#
                    + #""lines":[{"start_ms":20000,"text":"Two"},{"start_ms":10000,"text":" One "}]}]"#))
    }

    @Test func findsTheCurrentLine() throws {
        let lyrics = try timed()
        #expect(lyrics.isTimed && lyrics.lines.map(\.text) == ["One", "Two"])
        #expect([9.9, 10, 19.9, 20, 25].map { lyrics.current(at: $0) } == [nil, 0, 0, 1, 1])
    }

    @Test func addsTheOffset() throws {
        let lyrics = try timed(offset: "500")
        #expect([9.4, 9.5].map { lyrics.current(at: $0) } == [nil, 0])
        // A tap on the line has to reach it.
        #expect(lyrics.lines.first?.start == 9.5)
    }

    @Test func readsTimesInPlainText() throws {
        let lyrics = try #require(
            try lyrics(
                #"[{"synced":false,"lines":[{"text":"[ar:Air]"},{"text":"[00:10.5][01:00]Hello"},{"text":"[00:20.250]World"},{"text":"[00:30]"}]}]"#))
        #expect(lyrics.lines == [.init(start: 10.5, text: "Hello"), .init(start: 20.25, text: "World"), .init(start: 60, text: "Hello")])
    }

    @Test func prefersTimedLyrics() throws {
        let answers = """
            [{"synced":true,"lines":[]},{"synced":false,"lines":[{"text":"Plain"}]},
            {"synced":true,"lines":[{"start_ms":0,"text":"Timed"}]}]
            """
        #expect(try lyrics(answers)?.lines.map(\.text) == ["Timed"])
        #expect(try lyrics(#"[{"synced":true,"lines":[]},{"synced":false,"lines":[{"text":"Plain"}]}]"#)?.lines.map(\.text) == ["Plain"])
    }

    @Test func linesWithoutTimesHaveNoCurrentOne() throws {
        let lyrics = try #require(try lyrics(#"[{"synced":false,"lines":[{"text":"One"},{"text":" "},{"text":"[Chorus]"}]}]"#))
        #expect(!lyrics.isTimed && lyrics.current(at: 50) == nil && lyrics.lines.map(\.text) == ["One", "[Chorus]"])
    }

    @Test(arguments: ["[]", #"[{"synced":true,"lines":[]}]"#, #"[{"synced":false,"lines":[{"text":" "}]}]"#, #"[{"synced":false,"lines":[{"text":"[ti:X]"},{"text":"[00:10]"}]}]"#])
    func noLinesMeansNoLyrics(answer: String) throws {
        #expect(try lyrics(answer) == nil)
    }
}
