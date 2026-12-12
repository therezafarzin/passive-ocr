import Foundation
import Vision
import CoreGraphics

/// Runs Vision text recognition on a cropped image and converts the result into display-local word rectangles.
enum OCREngine {
    private static let cachedLanguages: [String] = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    }()

    static func supportedLanguages() -> [String] { cachedLanguages }

    /// - Parameters:
    ///   - image: the cropped frame.
    ///   - region: the display-local point rectangle that `image` covers (top-left origin).
    static func recognize(image: CGImage, region: CGRect, settings: RecognitionSettings) throws -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = settings.profile.accurate ? .accurate : .fast
        request.usesLanguageCorrection = settings.profile.accurate
        if !settings.languages.isEmpty { request.recognitionLanguages = settings.languages }
        if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = settings.autoDetect }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        var lines: [RecognizedLine] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let text = candidate.string
            let lineRect = CoordinateMapper.visionToDisplayLocal(observation.boundingBox, region: region)
            guard OCRFilter.keep(text: text, rect: lineRect, confidence: candidate.confidence, minConfidence: settings.minConfidence) else { continue }

            var words: [RecognizedWord] = []
            let total = max(1, text.count)
            for span in TextTokenizer.words(in: text) {
                let lower = text.index(text.startIndex, offsetBy: span.lowerBound)
                let upper = text.index(text.startIndex, offsetBy: span.upperBound)
                var rect: CGRect
                if let box = try? candidate.boundingBox(for: lower..<upper) {
                    rect = CoordinateMapper.visionToDisplayLocal(box.boundingBox, region: region)
                } else {
                    // Fallback: split the line box proportionally by character count.
                    let x0 = lineRect.minX + lineRect.width * CGFloat(span.lowerBound) / CGFloat(total)
                    let x1 = lineRect.minX + lineRect.width * CGFloat(span.upperBound) / CGFloat(total)
                    rect = CGRect(x: x0, y: lineRect.minY, width: x1 - x0, height: lineRect.height)
                }
                // Use the line's vertical extent so highlights have a uniform height.
                rect.origin.y = lineRect.minY
                rect.size.height = lineRect.height
                words.append(RecognizedWord(text: String(text[lower..<upper]), rect: rect))
            }
            guard !words.isEmpty else { continue }
            lines.append(RecognizedLine(text: text, rect: lineRect, confidence: candidate.confidence, words: words))
        }
        return lines
    }
}
