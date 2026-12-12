import AppKit
import CoreGraphics

/// Thin wrappers around the system permission APIs plus deep links into System Settings.
enum Permissions {
    /// Screen Recording (required for ScreenCaptureKit).
    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }
    @discardableResult static func requestScreenRecording() -> Bool { CGRequestScreenCaptureAccess() }

    /// Posting synthetic mouse events (only needed for the optional "forward plain clicks" feature).
    static var postEventGranted: Bool { CGPreflightPostEventAccess() }
    @discardableResult static func requestPostEvent() -> Bool { CGRequestPostEventAccess() }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }
    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }
    private static func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
