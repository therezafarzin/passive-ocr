import Foundation
import Combine

/// User-facing settings, persisted in UserDefaults.
@MainActor
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private enum Key {
        static let profile = "profileID", languages = "languages", autoDetect = "autoDetectLanguage"
        static let minConfidence = "minConfidence", autoCopy = "autoCopy", showToast = "showToast"
        static let joinLines = "joinLinesWithSpace", forwardClicks = "forwardClicks"
        static let showOutlines = "showOutlines"
    }

    @Published var profileID: String { didSet { UserDefaults.standard.set(profileID, forKey: Key.profile) } }
    @Published var languages: [String] { didSet { UserDefaults.standard.set(languages, forKey: Key.languages) } }
    @Published var autoDetectLanguage: Bool { didSet { UserDefaults.standard.set(autoDetectLanguage, forKey: Key.autoDetect) } }
    @Published var minConfidence: Float { didSet { UserDefaults.standard.set(minConfidence, forKey: Key.minConfidence) } }
    @Published var autoCopy: Bool { didSet { UserDefaults.standard.set(autoCopy, forKey: Key.autoCopy) } }
    @Published var showToast: Bool { didSet { UserDefaults.standard.set(showToast, forKey: Key.showToast) } }
    @Published var joinLinesWithSpace: Bool { didSet { UserDefaults.standard.set(joinLinesWithSpace, forKey: Key.joinLines) } }
    @Published var forwardClicks: Bool { didSet { UserDefaults.standard.set(forwardClicks, forKey: Key.forwardClicks) } }
    @Published var showOutlines: Bool { didSet { UserDefaults.standard.set(showOutlines, forKey: Key.showOutlines) } }

    private init() {
        let d = UserDefaults.standard
        func bool(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
        profileID = d.string(forKey: Key.profile) ?? PerformanceProfile.balanced.id
        languages = d.stringArray(forKey: Key.languages) ?? ["en-US"]
        autoDetectLanguage = bool(Key.autoDetect, true)
        minConfidence = d.object(forKey: Key.minConfidence) as? Float ?? 0.25
        autoCopy = bool(Key.autoCopy, true)
        showToast = bool(Key.showToast, true)
        joinLinesWithSpace = bool(Key.joinLines, false)
        forwardClicks = bool(Key.forwardClicks, false)
        showOutlines = bool(Key.showOutlines, false)
    }

    var profile: PerformanceProfile { PerformanceProfile.profile(id: profileID) }

    var recognitionSettings: RecognitionSettings {
        RecognitionSettings(profile: profile, languages: languages, autoDetect: autoDetectLanguage, minConfidence: minConfidence)
    }
}
