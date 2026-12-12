import AppKit
import ScreenCaptureKit

/// The one window the user picked in the system picker.
struct CaptureTarget {
    let filter: SCContentFilter
    let windowID: CGWindowID
    let title: String
    /// Backing pixels per point of the window's screen.
    let scale: CGFloat
}

/// Bridges the system content-sharing picker (the same UI as Screen Recording in QuickTime / Control Center) to closures.
final class PickerBridge: NSObject, SCContentSharingPickerObserver {
    var onPick: ((SCContentFilter) -> Void)?
    var onCancel: (() -> Void)?
    var onFail: ((Error) -> Void)?

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        DispatchQueue.main.async { self.onPick?(filter) }
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        DispatchQueue.main.async { self.onCancel?() }
    }
    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        DispatchQueue.main.async { self.onFail?(error) }
    }
}

/// Follows the target window: position, size, visibility, and whether it still exists.
/// Uses CGWindowList (bounds need no special permission). Polling at 5 Hz costs next to nothing.
@MainActor
final class WindowTracker {
    struct Info: Equatable {
        var bounds: CGRect      // Quartz global coordinates (top-left origin), points
        var onScreen: Bool
    }

    private let windowID: CGWindowID
    private var timer: Timer?
    private var last: Info?
    var onChange: ((Info) -> Void)?
    var onGone: (() -> Void)?

    init(windowID: CGWindowID) { self.windowID = windowID }

    nonisolated static func query(_ windowID: CGWindowID) -> Info? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]],
              let entry = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(windowID) }),
              let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
              let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { return nil }
        let onScreen = (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false
        return Info(bounds: rect, onScreen: onScreen)
    }

    func start() {
        last = WindowTracker.query(windowID)
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let info = WindowTracker.query(windowID) else { onGone?(); return }
        if info != last {
            last = info
            onChange?(info)
        }
    }
}
