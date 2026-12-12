import Foundation

/// Dependency-free word splitting (NaturalLanguage is unavailable on Linux and overkill for selection).
/// Offsets are `Character` offsets, which match `String.index(_:offsetBy:)`.
enum TextTokenizer {
    /// Whitespace separates words; ideographic characters (CJK, kana) are one token each because those scripts have no spaces.
    static func words(in text: String) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start: Int? = nil
        var i = 0
        for ch in text {
            if ch.isWhitespace {
                if let s = start { result.append(s..<i); start = nil }
            } else if isIdeographic(ch) {
                if let s = start { result.append(s..<i); start = nil }
                result.append(i..<(i + 1))
            } else if start == nil {
                start = i
            }
            i += 1
        }
        if let s = start { result.append(s..<i) }
        return result
    }

    static func isIdeographic(_ ch: Character) -> Bool {
        guard let v = ch.unicodeScalars.first?.value else { return false }
        switch v {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF66...0xFF9F, 0x20000...0x2A6DF:
            return true
        default:
            return false
        }
    }

    private static let abbreviations: Set<String> = [
        "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.", "vs.", "etc.", "e.g.", "i.e.", "no.", "fig.", "approx.",
    ]
    private static let closers: Set<Character> = ["\"", "'", ")", "]", "”", "’", "»", "」", "』", "）"]
    private static let terminators: Set<Character> = [".", "!", "?", "…", "。", "！", "？"]

    /// True when `word` plausibly ends a sentence.
    static func endsSentence(_ word: String) -> Bool {
        if abbreviations.contains(word.lowercased()) { return false }
        var trimmed = Substring(word)
        while let last = trimmed.last, closers.contains(last) { trimmed = trimmed.dropLast() }
        guard let last = trimmed.last else { return false }
        return terminators.contains(last)
    }
}
