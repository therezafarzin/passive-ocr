import Foundation

/// Drops obvious OCR noise before it reaches the selectable layer.
enum OCRFilter {
    static func keep(text: String, rect: CGRect, confidence: Float, minConfidence: Float) -> Bool {
        guard confidence >= minConfidence else { return false }
        guard rect.size.width >= 5, rect.size.height >= 5 else { return false }
        return text.contains { $0.isLetter || $0.isNumber }
    }
}
