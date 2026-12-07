import Foundation
import Testing
@testable import Fiber

struct LyricsStoreTests {
    @Test func savedLyricsComeBackWithWordTiming() {
        let id = MediaID(service: .local, raw: "store-test-\(UUID().uuidString).mp3")
        let line = LyricLine(id: 0, text: "hello world", start: 1, end: 3,
                             words: [LyricWord(text: "hello", start: 1, end: 2), LyricWord(text: "world", start: 2, end: 3)])
        let lyrics = Lyrics(lines: [line], timing: .word, source: "test")
        #expect(!LyricsStore.contains(id))
        LyricsStore.save(lyrics, for: id)
        #expect(LyricsStore.contains(id))
        #expect(LyricsStore.load(id) == lyrics)
    }

    @Test func missingLyricsLoadAsNil() {
        #expect(LyricsStore.load(MediaID(service: .local, raw: "never-saved-\(UUID().uuidString)")) == nil)
    }
}
