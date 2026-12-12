import Foundation

struct PerformanceProfile: Equatable, Codable {
    var id: String
    var name: String
    var detail: String
    /// Upper bound of frames delivered by ScreenCaptureKit (it also delivers nothing while the screen is static).
    var captureFPS: Int
    /// How long a changed region must stay unchanged before it is recognized.
    var stableDelay: TimeInterval
    /// Minimum time between two OCR scheduling rounds.
    var minInterval: TimeInterval
    /// Vision accurate (with language correction) vs fast.
    var accurate: Bool

    static let batterySaver = PerformanceProfile(id: "battery", name: "Battery Saver",
        detail: "Lowest CPU use. Text becomes selectable about a second after the screen settles.",
        captureFPS: 4, stableDelay: 0.9, minInterval: 1.5, accurate: false)
    static let balanced = PerformanceProfile(id: "balanced", name: "Balanced",
        detail: "Good accuracy with modest CPU use. Recommended.",
        captureFPS: 8, stableDelay: 0.4, minInterval: 0.6, accurate: true)
    static let responsive = PerformanceProfile(id: "responsive", name: "Responsive",
        detail: "Fastest reaction after you pause a video. Uses more CPU.",
        captureFPS: 15, stableDelay: 0.2, minInterval: 0.25, accurate: true)

    static let all: [PerformanceProfile] = [.batterySaver, .balanced, .responsive]

    static func profile(id: String) -> PerformanceProfile {
        all.first { $0.id == id } ?? .balanced
    }
}
