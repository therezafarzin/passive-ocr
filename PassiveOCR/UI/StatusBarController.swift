import AppKit
import Combine

/// Menu bar item: status, on/off, languages, performance, permissions, preferences, quit.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let controller: AppController
    private var cancellables = Set<AnyCancellable>()

    init(controller: AppController) {
        self.controller = controller
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refreshIcon()
        controller.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshIcon() }
            .store(in: &cancellables)
    }

    /// The icon turns red and the tooltip says so whenever screen capture / OCR monitoring is running.
    private func refreshIcon() {
        guard let button = item.button else { return }
        let active = controller.isRunning
        let image = NSImage(systemSymbolName: "text.viewfinder",
                            accessibilityDescription: active ? "Passive OCR is analyzing a window" : "Passive OCR is idle")
        image?.isTemplate = true
        button.image = image
        button.contentTintColor = active ? .systemRed : nil
        button.toolTip = active ? "Passive OCR is active – the chosen window is being captured and recognized locally"
                                : "Passive OCR is idle"
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: controller.statusDescription, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let choose = NSMenuItem(title: controller.isRunning ? "Choose Another Window…" : "Choose Window to Analyze…",
                                action: #selector(chooseWindow), keyEquivalent: "")
        choose.target = self
        menu.addItem(choose)
        let stop = NSMenuItem(title: "Stop Analyzing", action: #selector(stopAnalyzing), keyEquivalent: "")
        stop.target = self
        stop.isEnabled = controller.isRunning
        menu.addItem(stop)
        let show = NSMenuItem(title: "Show Passive OCR Window", action: #selector(showHome), keyEquivalent: "")
        show.target = self
        menu.addItem(show)

        let prefs = controller.preferences
        // Languages
        let languageItem = NSMenuItem(title: "Languages", action: nil, keyEquivalent: "")
        let languageMenu = NSMenu()
        let auto = NSMenuItem(title: "Detect Automatically", action: #selector(toggleAutoDetect), keyEquivalent: "")
        auto.target = self
        auto.state = prefs.autoDetectLanguage ? .on : .off
        languageMenu.addItem(auto)
        languageMenu.addItem(.separator())
        for code in OCREngine.supportedLanguages() {
            let name = Locale.current.localizedString(forIdentifier: code) ?? code
            let entry = NSMenuItem(title: name, action: #selector(toggleLanguage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = code
            entry.state = prefs.languages.contains(code) ? .on : .off
            languageMenu.addItem(entry)
        }
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)

        // Performance
        let perfItem = NSMenuItem(title: "Performance", action: nil, keyEquivalent: "")
        let perfMenu = NSMenu()
        for profile in PerformanceProfile.all {
            let entry = NSMenuItem(title: profile.name, action: #selector(selectProfile(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = profile.id
            entry.state = prefs.profileID == profile.id ? .on : .off
            entry.toolTip = profile.detail
            perfMenu.addItem(entry)
        }
        perfItem.submenu = perfMenu
        menu.addItem(perfItem)

        // Permissions
        let permItem = NSMenuItem(title: "Permissions", action: nil, keyEquivalent: "")
        let permMenu = NSMenu()
        let info = NSMenuItem(title: "Window access is granted per window in the picker", action: nil, keyEquivalent: "")
        info.isEnabled = false
        permMenu.addItem(info)
        permMenu.addItem(.separator())
        let post = NSMenuItem(title: "Click forwarding: \(Permissions.postEventGranted ? "Allowed" : "Not allowed (optional)")",
                              action: nil, keyEquivalent: "")
        post.isEnabled = false
        permMenu.addItem(post)
        let openAX = NSMenuItem(title: "Open Accessibility Settings…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        openAX.target = self
        permMenu.addItem(openAX)
        permItem.submenu = permMenu
        menu.addItem(permItem)

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Preferences…", action: #selector(openPreferences), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let quit = NSMenuItem(title: "Quit Passive OCR", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    // MARK: Actions

    @objc private func chooseWindow() { controller.chooseWindow() }
    @objc private func stopAnalyzing() { controller.stop() }
    @objc private func showHome() { HomeWindowController.shared.show(controller: controller) }

    @objc private func toggleAutoDetect() { controller.preferences.autoDetectLanguage.toggle() }

    @objc private func toggleLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        var languages = controller.preferences.languages
        if let i = languages.firstIndex(of: code) { languages.remove(at: i) } else { languages.append(code) }
        if languages.isEmpty { languages = ["en-US"] }
        controller.preferences.languages = languages
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        controller.preferences.profileID = id
    }

    @objc private func openAccessibilitySettings() { Permissions.openAccessibilitySettings() }
    @objc private func openPreferences() { SettingsWindowController.shared.show(controller: controller) }
    @objc private func quit() { NSApp.terminate(nil) }
}
