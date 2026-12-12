import Foundation

/// Very tall regions are recognized in overlapping horizontal bands: Vision finds small text far more reliably
/// in moderately sized images than in one huge one.
enum RegionSplitter {
    static func bands(for region: CGRect, maxHeight: CGFloat = 700, overlap: CGFloat = 40) -> [CGRect] {
        guard region.size.height > maxHeight * 1.25 else { return [region] }
        let step = maxHeight - overlap
        var result: [CGRect] = []
        var y = region.origin.y
        while y < region.origin.y + region.size.height - 1 {
            let h = min(maxHeight, region.origin.y + region.size.height - y)
            result.append(CGRect(origin: CGPoint(x: region.origin.x, y: y), size: CGSize(width: region.size.width, height: h)))
            if y + h >= region.origin.y + region.size.height { break }
            y += step
        }
        return result
    }
}

/// Removes duplicate lines produced where two bands overlap (keeps the more confident one).
enum LineMerger {
    static func dedupe(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        var kept: [RecognizedLine] = []
        for line in lines.sorted(by: { $0.confidence > $1.confidence }) {
            let area = line.rect.size.width * line.rect.size.height
            var duplicate = false
            for other in kept {
                let left = max(other.rect.origin.x, line.rect.origin.x)
                let top = max(other.rect.origin.y, line.rect.origin.y)
                let right = min(other.rect.origin.x + other.rect.size.width,
                                line.rect.origin.x + line.rect.size.width)
                let bottom = min(other.rect.origin.y + other.rect.size.height,
                                 line.rect.origin.y + line.rect.size.height)
                let intersectionWidth = max(0, right - left)
                let intersectionHeight = max(0, bottom - top)
                let intersectionArea = intersectionWidth * intersectionHeight
                let otherArea = other.rect.size.width * other.rect.size.height
                let smaller = min(area, otherArea)
                if smaller > 0 && intersectionArea / smaller > 0.6 {
                    duplicate = true
                    break
                }
            }
            if !duplicate { kept.append(line) }
        }
        return kept
    }
}
