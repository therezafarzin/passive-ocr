import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class TextIndexTests: XCTestCase {
    private func twoLineIndex() -> TextIndex {
        TextIndex(lines: [makeLine("Hello world", x: 100, y: 100), makeLine("second line", x: 100, y: 125)])
    }

    func testReadingOrderSortsTopToBottomThenLeftToRight() {
        let index = TextIndex(lines: [
            makeLine("bottom", x: 100, y: 300),
            makeLine("right", x: 400, y: 100),
            makeLine("left", x: 100, y: 102),
        ])
        XCTAssertEqual(index.words.map(\.text), ["left", "right", "bottom"])
    }

    func testIsTextPointIncludesGapsBetweenWordsButNotEmptyScreen() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        XCTAssertTrue(index.isTextPoint(CGPoint(x: 155, y: 110)))     // the space between the words
        XCTAssertTrue(index.isTextPoint(CGPoint(x: 98, y: 110)))      // within slop of the left edge
        XCTAssertFalse(index.isTextPoint(CGPoint(x: 400, y: 110)))
        XCTAssertFalse(index.isTextPoint(CGPoint(x: 120, y: 200)))
        XCTAssertFalse(TextIndex().isTextPoint(CGPoint(x: 1, y: 1)))
    }

    func testPositionInsideWordUsesNearestCharacterBoundary() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        XCTAssertEqual(index.position(at: CGPoint(x: 124, y: 110)), TextPosition(word: 0, char: 2))
        XCTAssertEqual(index.position(at: CGPoint(x: 176, y: 110)), TextPosition(word: 1, char: 2))
    }

    func testPositionClampsOutsideTheLine() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        XCTAssertEqual(index.position(at: CGPoint(x: 10, y: 110)), TextPosition(word: 0, char: 0))
        XCTAssertEqual(index.position(at: CGPoint(x: 900, y: 110)), TextPosition(word: 1, char: 5))
        // Far below the text still resolves to the nearest line.
        XCTAssertEqual(index.position(at: CGPoint(x: 900, y: 700)), TextPosition(word: 1, char: 5))
        XCTAssertNil(TextIndex().position(at: .zero))
    }

    func testPositionInGapPicksCloserWord() {
        let index = TextIndex(lines: [makeLine("Hello   world", x: 100, y: 100)])   // gap spans x 150...180
        XCTAssertEqual(index.position(at: CGPoint(x: 155, y: 110)), TextPosition(word: 0, char: 5))
        XCTAssertEqual(index.position(at: CGPoint(x: 176, y: 110)), TextPosition(word: 1, char: 0))
    }

    func testPartialSelectionAcrossWords() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        let sel = TextSelection(anchor: TextPosition(word: 0, char: 2), focus: TextPosition(word: 1, char: 3))
        XCTAssertEqual(index.text(for: sel), "llo wor")
    }

    func testReversedSelectionGivesSameText() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        let sel = TextSelection(anchor: TextPosition(word: 1, char: 3), focus: TextPosition(word: 0, char: 2))
        XCTAssertEqual(index.text(for: sel), "llo wor")
    }

    func testCollapsedSelectionIsEmpty() {
        let index = TextIndex(lines: [makeLine("Hello world", x: 100, y: 100)])
        let p = TextPosition(word: 0, char: 2)
        XCTAssertEqual(index.text(for: TextSelection(anchor: p, focus: p)), "")
        XCTAssertTrue(index.highlightRects(for: TextSelection(anchor: p, focus: p)).isEmpty)
    }

    func testMultiLineSelectionJoinsWithNewlineOrSpace() {
        let index = twoLineIndex()
        let sel = TextSelection(anchor: TextPosition(word: 0, char: 0), focus: TextPosition(word: 3, char: 4))
        XCTAssertEqual(index.text(for: sel), "Hello world\nsecond line")
        XCTAssertEqual(index.text(for: sel, joinLinesWithSpace: true), "Hello world second line")
    }

    func testDifferentParagraphsAlwaysUseNewline() {
        let index = TextIndex(lines: [makeLine("first", x: 100, y: 100), makeLine("far away", x: 100, y: 400)])
        let sel = TextSelection(anchor: TextPosition(word: 0, char: 0), focus: TextPosition(word: 2, char: 4))
        XCTAssertEqual(index.text(for: sel, joinLinesWithSpace: true), "first\nfar away")
    }

    func testCJKSelectionHasNoSpaces() {
        let index = TextIndex(lines: [makeLine("你好世界", x: 100, y: 100)])
        let sel = TextSelection(anchor: TextPosition(word: 0, char: 0), focus: TextPosition(word: 3, char: 1))
        XCTAssertEqual(index.text(for: sel), "你好世界")
    }

    func testHighlightRectsOnePerLineWithPartialEdges() {
        let index = twoLineIndex()
        // "llo world" on line 1 (starts 2 chars into "Hello"), and "second li" on line 2.
        let sel = TextSelection(anchor: TextPosition(word: 0, char: 2), focus: TextPosition(word: 2, char: 6))
        let rects = index.highlightRects(for: sel)
        XCTAssertEqual(rects.count, 2)
        assertRect(rects[0], CGRect(x: 120, y: 100, width: 90, height: 20))   // x from 100+2*10 to 100+11*10
        assertRect(rects[1], CGRect(x: 100, y: 125, width: 60, height: 20))   // "second"
    }

    func testWordSelectionTrimsPunctuation() {
        let index = TextIndex(lines: [makeLine("Wait, there. Now", x: 100, y: 100)])
        let sel = index.selection(.word, aroundWord: 1)!
        XCTAssertEqual(index.text(for: sel), "there")
    }

    func testSentenceSelection() {
        let index = TextIndex(lines: [makeLine("Hi there. How are you? Fine", x: 100, y: 100)])
        let sel = index.selection(.sentence, aroundWord: 3)!
        XCTAssertEqual(index.text(for: sel), "How are you?")
    }

    func testLineAndParagraphSelection() {
        let index = TextIndex(lines: [
            makeLine("Alpha beta", x: 100, y: 100),
            makeLine("gamma delta", x: 100, y: 125),
            makeLine("separate block", x: 100, y: 500),
        ])
        XCTAssertEqual(index.text(for: index.selection(.line, aroundWord: 0)!), "Alpha beta")
        XCTAssertEqual(index.text(for: index.selection(.paragraph, aroundWord: 1)!), "Alpha beta\ngamma delta")
        XCTAssertEqual(index.text(for: index.selection(.paragraph, aroundWord: 4)!), "separate block")
    }

    func testReplacingRegionKeepsUnchangedLinesAndSwapsChangedOnes() {
        let a = makeLine("old subtitle", x: 100, y: 800)
        let b = makeLine("static title", x: 100, y: 50)
        let index = TextIndex(lines: [a, b])
        let c = makeLine("new subtitle", x: 100, y: 802)
        let updated = index.replacing(region: CGRect(x: 0, y: 700, width: 1000, height: 200), with: [c])
        XCTAssertEqual(updated.lines.map(\.text), ["static title", "new subtitle"])
    }

    func testReplacingRegionWithNothingClearsIt() {
        let index = TextIndex(lines: [makeLine("gone soon", x: 100, y: 800)])
        let updated = index.replacing(region: CGRect(x: 0, y: 700, width: 1000, height: 200), with: [])
        XCTAssertTrue(updated.isEmpty)
    }

    func testReplacingRegionKeepsLinesMostlyOutside() {
        // 5 of the line's 20pt height overlap the region (25%), below the 40% removal threshold.
        let edge = makeLine("edge line", x: 100, y: 685)
        let index = TextIndex(lines: [makeLine("clear", x: 100, y: 600), edge])
        let updated = index.replacing(region: CGRect(x: 0, y: 700, width: 1000, height: 100), with: [])
        XCTAssertEqual(updated.lines.map(\.text), ["clear", "edge line"])
    }
}
