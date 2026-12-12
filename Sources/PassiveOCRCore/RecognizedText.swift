import Foundation

/// One word (or one ideographic character) with its on-screen rectangle.
struct RecognizedWord: Equatable {
    var text: String
    /// Display-local points, origin top-left.
    var rect: CGRect


    static func == (lhs: RecognizedWord, rhs: RecognizedWord) -> Bool {
        lhs.text == rhs.text && (lhs.rect.origin.x == rhs.rect.origin.x && lhs.rect.origin.y == rhs.rect.origin.y && lhs.rect.size.width == rhs.rect.size.width && lhs.rect.size.height == rhs.rect.size.height)
    }
}

/// One recognized line of text.
struct RecognizedLine: Equatable {
    var text: String
    var rect: CGRect
    var confidence: Float
    var words: [RecognizedWord]


    static func == (lhs: RecognizedLine, rhs: RecognizedLine) -> Bool {
        lhs.text == rhs.text &&
        (lhs.rect.origin.x == rhs.rect.origin.x && lhs.rect.origin.y == rhs.rect.origin.y && lhs.rect.size.width == rhs.rect.size.width && lhs.rect.size.height == rhs.rect.size.height) &&
        lhs.confidence == rhs.confidence &&
        lhs.words == rhs.words
    }
}

/// Counters shown in Settings → Diagnostics.
struct PipelineStats: Equatable {
    var frames = 0
    var changedFrames = 0
    var ocrRuns = 0
    var discardedRuns = 0
    var lastOCRMillis = 0.0
    var lastRegionCount = 0
    var wordsOnScreen = 0
}
