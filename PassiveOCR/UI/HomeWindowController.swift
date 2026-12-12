import AppKit
import SwiftUI

@MainActor
final class HomeWindowController {
    static let shared = HomeWindowController()
    private var window: NSWindow?

    func show(controller: AppController) {
        if window == nil {
            let hosting = NSHostingController(rootView: HomeView(controller: controller))
            let w = NSWindow(contentViewController: hosting)
            w.title = "Passive OCR"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            w.setFrameAutosaveName("PassiveOCRHome")
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
