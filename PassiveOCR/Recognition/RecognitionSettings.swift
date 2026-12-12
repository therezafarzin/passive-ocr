import Foundation

/// Immutable snapshot of everything the OCR engine needs; safe to hand to background tasks.
struct RecognitionSettings: Equatable {
    var profile: PerformanceProfile
    var languages: [String]
    var autoDetect: Bool
    var minConfidence: Float
}
