import AppKit

// A regular app: opening it from the Applications folder shows its window and a Dock icon.
// A menu bar item is added on top (see StatusBarController) so the controls stay reachable when the window is closed.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
}
