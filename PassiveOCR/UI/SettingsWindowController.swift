import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show(controller: AppController) {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(prefs: controller.preferences, controller: controller))
            let w = NSWindow(contentViewController: hosting)
            w.title = "Passive OCR Preferences"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
