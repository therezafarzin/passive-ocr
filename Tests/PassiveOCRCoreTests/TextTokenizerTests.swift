import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class TextTokenizerTests: XCTestCase {
    func testSplitsOnWhitespaceKeepingPunctuation() {
        let text = "Hello,  world! (test)"
        let chars = Array(text)
        let words = TextTokenizer.words(in: text).map { String(chars[$0]) }
        XCTAssertEqual(words, ["Hello,", "world!", "(test)"])
    }

    func testEmptyAndWhitespaceOnly() {
        XCTAssertTrue(TextTokenizer.words(in: "").isEmpty)
        XCTAssertTrue(TextTokenizer.words(in: "   ").isEmpty)
    }

    func testIdeographicCharactersAreSeparateTokens() {
        let text = "你好 world世界"
        let chars = Array(text)
        let words = TextTokenizer.words(in: text).map { String(chars[$0]) }
        XCTAssertEqual(words, ["你", "好", "world", "世", "界"])
    }

    func testSentenceEnd() {
        XCTAssertTrue(TextTokenizer.endsSentence("done."))
        XCTAssertTrue(TextTokenizer.endsSentence("really?\""))
        XCTAssertTrue(TextTokenizer.endsSentence("終わり。"))
        XCTAssertFalse(TextTokenizer.endsSentence("Dr."))
        XCTAssertFalse(TextTokenizer.endsSentence("hello,"))
        XCTAssertFalse(TextTokenizer.endsSentence("e.g."))
    }
}
