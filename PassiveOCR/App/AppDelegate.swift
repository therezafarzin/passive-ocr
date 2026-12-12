import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        statusBar = StatusBarController(controller: AppController.shared)
        // Opening the app from Finder / Applications / Launchpad shows its window (the menu bar item is an addition, not a replacement).
        HomeWindowController.shared.show(controller: AppController.shared)
    }

    /// Clicking the Dock icon (or opening the app again) brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        HomeWindowController.shared.show(controller: AppController.shared)
        return true
    }

    /// Closing the window keeps the app (and an active analysis) running in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.shutdown()
    }

    // MARK: Main menu

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Passive OCR", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let prefs = appMenu.addItem(withTitle: "Preferences…", action: #selector(openPreferences), keyEquivalent: ",")
        prefs.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Passive OCR", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Passive OCR", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let captureItem = NSMenuItem()
        main.addItem(captureItem)
        let captureMenu = NSMenu(title: "Capture")
        let choose = captureMenu.addItem(withTitle: "Choose Window to Analyze…", action: #selector(chooseWindow), keyEquivalent: "o")
        choose.target = self
        let stop = captureMenu.addItem(withTitle: "Stop Analyzing", action: #selector(stopAnalyzing), keyEquivalent: ".")
        stop.target = self
        captureItem.submenu = captureMenu

        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let home = windowMenu.addItem(withTitle: "Passive OCR", action: #selector(showHome), keyEquivalent: "0")
        home.target = self
        windowItem.submenu = windowMenu

        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }

    @objc private func openPreferences() { SettingsWindowController.shared.show(controller: AppController.shared) }
    @objc private func chooseWindow() { AppController.shared.chooseWindow() }
    @objc private func stopAnalyzing() { AppController.shared.stop() }
    @objc private func showHome() { HomeWindowController.shared.show(controller: AppController.shared) }
}
