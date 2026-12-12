import XCTest
import Foundation
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

/// Builds a recognized line whose words are laid out at a fixed character width (like a monospaced font).
func makeLine(_ text: String, x: CGFloat, y: CGFloat, charWidth: CGFloat = 10, height: CGFloat = 20,
              confidence: Float = 0.9) -> RecognizedLine {
    var words: [RecognizedWord] = []
    let chars = Array(text)
    for span in TextTokenizer.words(in: text) {
        let word = String(chars[span.lowerBound..<span.upperBound])
        words.append(RecognizedWord(text: word,
                                    rect: CGRect(x: x + CGFloat(span.lowerBound) * charWidth, y: y,
                                                 width: CGFloat(span.count) * charWidth, height: height)))
    }
    return RecognizedLine(text: text,
                          rect: CGRect(x: x, y: y, width: CGFloat(chars.count) * charWidth, height: height),
                          confidence: confidence, words: words)
}

func assertRect(_ a: CGRect, _ b: CGRect, accuracy: CGFloat = 0.001, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.minX, b.minX, accuracy: accuracy, "x", file: file, line: line)
    XCTAssertEqual(a.minY, b.minY, accuracy: accuracy, "y", file: file, line: line)
    XCTAssertEqual(a.width, b.width, accuracy: accuracy, "width", file: file, line: line)
    XCTAssertEqual(a.height, b.height, accuracy: accuracy, "height", file: file, line: line)
}
