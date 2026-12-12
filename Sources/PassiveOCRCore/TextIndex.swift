import Foundation

/// A caret position: `char` is a Character offset inside word number `word` (0...count).
struct TextPosition: Equatable, Comparable {
    var word: Int
    var char: Int
    static func < (a: TextPosition, b: TextPosition) -> Bool {
        a.word != b.word ? a.word < b.word : a.char < b.char
    }
}

struct TextSelection: Equatable {
    var anchor: TextPosition
    var focus: TextPosition
    var isCollapsed: Bool { anchor == focus }
    var start: TextPosition { min(anchor, focus) }
    var end: TextPosition { max(anchor, focus) }
}

enum SelectionGranularity { case word, sentence, line, paragraph }

struct IndexedWord: Equatable {
    var text: String
    var rect: CGRect
    var line: Int
    var paragraph: Int
    var count: Int { text.count }


    static func == (lhs: IndexedWord, rhs: IndexedWord) -> Bool {
        lhs.text == rhs.text &&
        (lhs.rect.origin.x == rhs.rect.origin.x && lhs.rect.origin.y == rhs.rect.origin.y && lhs.rect.size.width == rhs.rect.size.width && lhs.rect.size.height == rhs.rect.size.height) &&
        lhs.line == rhs.line &&
        lhs.paragraph == rhs.paragraph
    }
}

/// Immutable snapshot of everything currently recognized on one display, in reading order.
/// Provides hit-testing, caret positioning, and selection → text / highlight geometry.
struct TextIndex {
    private(set) var lines: [RecognizedLine] = []
    private(set) var words: [IndexedWord] = []
    /// For each line, the range of flat word indices it owns.
    private(set) var lineWordRanges: [Range<Int>] = []

    init(lines: [RecognizedLine] = []) {
        let ordered = TextIndex.readingOrder(lines.filter { !$0.words.isEmpty })
        self.lines = ordered
        var flat: [IndexedWord] = []
        var ranges: [Range<Int>] = []
        var paragraph = 0
        for (li, line) in ordered.enumerated() {
            if li > 0, !TextIndex.sameParagraph(ordered[li - 1], line) { paragraph += 1 }
            let start = flat.count
            for w in line.words where !w.text.isEmpty {
                flat.append(IndexedWord(text: w.text, rect: w.rect, line: li, paragraph: paragraph))
            }
            ranges.append(start..<flat.count)
        }
        self.words = flat
        self.lineWordRanges = ranges
    }

    var isEmpty: Bool { words.isEmpty }

    // MARK: Ordering

    static func readingOrder(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        let sorted = lines.sorted(by: { (a: RecognizedLine, b: RecognizedLine) in a.rect.origin.y + a.rect.size.height / 2 < b.rect.origin.y + b.rect.size.height / 2 })
        var rows: [[RecognizedLine]] = []
        var rowMid: CGFloat = 0
        var rowHeight: CGFloat = 0
        for l in sorted {
            if !rows.isEmpty, abs((l.rect.origin.y + l.rect.size.height / 2) - rowMid) <= 0.5 * min(rowHeight, l.rect.size.height) {
                rows[rows.count - 1].append(l)
            } else {
                rows.append([l])
                rowMid = l.rect.origin.y + l.rect.size.height / 2
                rowHeight = l.rect.size.height
            }
        }
        return rows.flatMap { row in row.sorted(by: { (a: RecognizedLine, b: RecognizedLine) in a.rect.origin.x < b.rect.origin.x }) }
    }

    static func sameParagraph(_ prev: RecognizedLine, _ cur: RecognizedLine) -> Bool {
        let h = max(prev.rect.size.height, cur.rect.size.height)
        let sameRow = abs((cur.rect.origin.y + cur.rect.size.height / 2) - (prev.rect.origin.y + prev.rect.size.height / 2)) < 0.5 * h
        let vgap = cur.rect.origin.y - (prev.rect.origin.y + prev.rect.size.height)
        let overlapX = min(prev.rect.origin.x + prev.rect.size.width, cur.rect.origin.x + cur.rect.size.width) - max(prev.rect.origin.x, cur.rect.origin.x)
        return !sameRow && vgap < 0.9 * h && overlapX > 0
    }

    // MARK: Merging

    /// Replaces everything inside `region` with `newLines`, keeping results for untouched areas (result reuse).
    func replacing(region: CGRect, with newLines: [RecognizedLine]) -> TextIndex {
        let kept = lines.filter { line in
            let left = max(line.rect.origin.x, region.origin.x)
            let top = max(line.rect.origin.y, region.origin.y)
            let right = min(line.rect.origin.x + line.rect.size.width, region.origin.x + region.size.width)
            let bottom = min(line.rect.origin.y + line.rect.size.height, region.origin.y + region.size.height)
            let iw = max(0, right - left)
            let ih = max(0, bottom - top)
            let lineArea = line.rect.size.width * line.rect.size.height
            guard lineArea > 0 else { return true }
            return (iw * ih) / lineArea < 0.4
        }
        return TextIndex(lines: kept + newLines)
    }

    // MARK: Hit-testing

    /// Used by the mouse gate: should the overlay capture the mouse here? Uses whole-line rects so gaps between words count.
    func isTextPoint(_ p: CGPoint, slop: CGFloat = 3) -> Bool {
        for (i, line) in lines.enumerated() where !lineWordRanges[i].isEmpty {
            let r = line.rect
            if p.x >= r.origin.x - slop && p.x <= r.origin.x + r.size.width + slop &&
               p.y >= r.origin.y - slop && p.y <= r.origin.y + r.size.height + slop { return true }
        }
        return false
    }

    /// Nearest caret position for a drag point; works even when the pointer is outside any text (clamps to nearest line).
    func position(at p: CGPoint) -> TextPosition? {
        var bestLine: Int? = nil
        var bestDistance = CGFloat.infinity
        for (li, line) in lines.enumerated() where !lineWordRanges[li].isEmpty {
            let r = line.rect
            let dy = p.y < r.origin.y ? r.origin.y - p.y : (p.y > r.origin.y + r.size.height ? p.y - (r.origin.y + r.size.height) : 0)
            let dx = p.x < r.origin.x ? r.origin.x - p.x : (p.x > r.origin.x + r.size.width ? p.x - (r.origin.x + r.size.width) : 0)
            let d = dy * 3 + dx
            if d < bestDistance { bestDistance = d; bestLine = li }
        }
        guard let li = bestLine else { return nil }
        let range = lineWordRanges[li]
        let first = words[range.lowerBound]
        if p.x <= first.rect.origin.x { return TextPosition(word: range.lowerBound, char: 0) }
        let last = words[range.upperBound - 1]
        if p.x >= (last.rect.origin.x + last.rect.size.width) { return TextPosition(word: range.upperBound - 1, char: last.count) }
        for i in range {
            let w = words[i]
            if p.x >= w.rect.origin.x && p.x <= (w.rect.origin.x + w.rect.size.width) {
                return TextPosition(word: i, char: TextIndex.charOffset(in: w, atX: p.x))
            }
            if i + 1 < range.upperBound {
                let next = words[i + 1]
                if p.x > (w.rect.origin.x + w.rect.size.width) && p.x < next.rect.origin.x {
                    return (p.x - (w.rect.origin.x + w.rect.size.width)) < (next.rect.origin.x - p.x)
                        ? TextPosition(word: i, char: w.count)
                        : TextPosition(word: i + 1, char: 0)
                }
            }
        }
        return TextPosition(word: range.upperBound - 1, char: last.count)
    }

    /// Character boundary nearest to x. Glyph widths are interpolated linearly across the word box.
    static func charOffset(in word: IndexedWord, atX x: CGFloat) -> Int {
        guard word.rect.size.width > 0, word.count > 0 else { return 0 }
        let t = (x - word.rect.origin.x) / word.rect.size.width
        return min(word.count, max(0, Int((t * CGFloat(word.count)).rounded())))
    }

    static func x(in word: IndexedWord, atChar c: Int) -> CGFloat {
        guard word.count > 0 else { return word.rect.origin.x }
        return word.rect.origin.x + word.rect.size.width * CGFloat(c) / CGFloat(word.count)
    }

    // MARK: Selection → output

    func text(for selection: TextSelection, joinLinesWithSpace: Bool = false) -> String {
        guard !words.isEmpty, !selection.isCollapsed else { return "" }
        let s = selection.start, e = selection.end
        guard s.word >= 0, e.word < words.count, s.word <= e.word else { return "" }
        var out = ""
        var prev: IndexedWord? = nil
        for i in s.word...e.word {
            let w = words[i]
            let chars = Array(w.text)
            let from = (i == s.word) ? min(max(s.char, 0), chars.count) : 0
            let to = (i == e.word) ? min(max(e.char, 0), chars.count) : chars.count
            guard from < to else { continue }
            if let p = prev { out += TextIndex.separator(prev: p, cur: w, joinLinesWithSpace: joinLinesWithSpace) }
            out += String(chars[from..<to])
            prev = w
        }
        return out
    }

    private static func separator(prev: IndexedWord, cur: IndexedWord, joinLinesWithSpace: Bool) -> String {
        if prev.line == cur.line {
            if let a = prev.text.last, let b = cur.text.first, TextTokenizer.isIdeographic(a), TextTokenizer.isIdeographic(b) {
                return ""
            }
            return " "
        }
        if prev.paragraph != cur.paragraph { return "\n" }
        if let a = prev.text.last, let b = cur.text.first, TextTokenizer.isIdeographic(a), TextTokenizer.isIdeographic(b) {
            return ""
        }
        return joinLinesWithSpace ? " " : "\n"
    }

    /// One rectangle per selected line (gaps between words are filled so the highlight is continuous).
    func highlightRects(for selection: TextSelection) -> [CGRect] {
        guard !words.isEmpty, !selection.isCollapsed else { return [] }
        let s = selection.start, e = selection.end
        guard s.word >= 0, e.word < words.count, s.word <= e.word else { return [] }
        var perLine: [Int: CGRect] = [:]
        var order: [Int] = []
        for i in s.word...e.word {
            let w = words[i]
            let from = (i == s.word) ? min(max(s.char, 0), w.count) : 0
            let to = (i == e.word) ? min(max(e.char, 0), w.count) : w.count
            guard from < to else { continue }
            let x0 = from == 0 ? w.rect.origin.x : TextIndex.x(in: w, atChar: from)
            let x1 = to == w.count ? (w.rect.origin.x + w.rect.size.width) : TextIndex.x(in: w, atChar: to)
            let seg = CGRect(origin: CGPoint(x: x0, y: w.rect.origin.y), size: CGSize(width: max(0, x1 - x0), height: w.rect.size.height))
            if let existing = perLine[w.line] { perLine[w.line] = TextIndex.boundingUnion(existing, seg) }
            else { perLine[w.line] = seg; order.append(w.line) }
        }
        return order.compactMap { perLine[$0] }
    }

    private static func boundingUnion(_ a: CGRect, _ b: CGRect) -> CGRect {
        let left = min(a.origin.x, b.origin.x)
        let top = min(a.origin.y, b.origin.y)
        let right = max(a.origin.x + a.size.width, b.origin.x + b.size.width)
        let bottom = max(a.origin.y + a.size.height, b.origin.y + b.size.height)
        return CGRect(origin: CGPoint(x: left, y: top),
                      size: CGSize(width: right - left, height: bottom - top))
    }

    func boundingRect(for selection: TextSelection) -> CGRect? {
        let rects = highlightRects(for: selection)
        guard var r = rects.first else { return nil }
        for x in rects.dropFirst() { r = TextIndex.boundingUnion(r, x) }
        return r
    }

    // MARK: Multi-click selection

    func selection(_ granularity: SelectionGranularity, aroundWord i: Int) -> TextSelection? {
        guard i >= 0, i < words.count else { return nil }
        let w = words[i]
        switch granularity {
        case .word:
            let chars = Array(w.text)
            let isCore: (Character) -> Bool = { $0.isLetter || $0.isNumber }
            guard let f = chars.firstIndex(where: isCore), let l = chars.lastIndex(where: isCore) else {
                return TextSelection(anchor: TextPosition(word: i, char: 0), focus: TextPosition(word: i, char: w.count))
            }
            return TextSelection(anchor: TextPosition(word: i, char: f), focus: TextPosition(word: i, char: l + 1))
        case .line:
            let r = lineWordRanges[w.line]
            return span(r.lowerBound, r.upperBound - 1)
        case .paragraph:
            var lo = i, hi = i
            while lo > 0, words[lo - 1].paragraph == w.paragraph { lo -= 1 }
            while hi + 1 < words.count, words[hi + 1].paragraph == w.paragraph { hi += 1 }
            return span(lo, hi)
        case .sentence:
            var lo = i, hi = i
            while lo > 0, words[lo - 1].paragraph == w.paragraph, !TextTokenizer.endsSentence(words[lo - 1].text) { lo -= 1 }
            while hi + 1 < words.count, words[hi + 1].paragraph == w.paragraph, !TextTokenizer.endsSentence(words[hi].text) { hi += 1 }
            return span(lo, hi)
        }
    }

    private func span(_ lo: Int, _ hi: Int) -> TextSelection {
        TextSelection(anchor: TextPosition(word: lo, char: 0), focus: TextPosition(word: hi, char: words[hi].count))
    }
}
