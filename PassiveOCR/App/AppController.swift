import AppKit
import Combine
import ScreenCaptureKit

/// Central state machine. The user picks ONE window in the system picker (like Screen Recording on the Mac); only that
/// window is captured and analyzed. The controller follows the window, restarts capture when it is resized, and
/// stops when it closes.
@MainActor
final class AppController: ObservableObject {
    static let shared = AppController()

    enum State: Equatable {
        case off, starting, active, needsPermission
        case error(String)
    }

    @Published private(set) var state: State = .off
    @Published private(set) var stats = PipelineStats()
    @Published private(set) var targetName: String?

    let preferences = Preferences.shared
    private lazy var overlays = OverlayManager(preferences: preferences)
    private lazy var mouseGate = MouseGate(overlays: overlays)
    private let coordinator = CaptureCoordinator()
    private let pickerBridge = PickerBridge()

    private var tracker: WindowTracker?
    private var target: CaptureTarget?
    private var currentSize: CGSize = .zero
    private var resizeWork: DispatchWorkItem?
    private var wantsActive = false
    private var suspendedForSystem = false
    private var cancellables = Set<AnyCancellable>()

    private init() {
        preferences.objectWillChange
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.preferencesChanged() }
            .store(in: &cancellables)

        pickerBridge.onPick = { [weak self] filter in self?.handlePicked(filter) }
        pickerBridge.onCancel = { [weak self] in self?.finishPicking() }
        pickerBridge.onFail = { [weak self] error in
            self?.finishPicking()
            self?.state = .error(error.localizedDescription)
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.suspendForSystem() }
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.suspendForSystem() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeFromSystem(after: 1.5) }
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeFromSystem(after: 0.5) }
        }
    }

    // MARK: Public API

    var isRunning: Bool { state == .active || state == .starting }

    var statusDescription: String {
        switch state {
        case .off: return "Not analyzing any window"
        case .starting: return "Starting…"
        case .active:
            let name = targetName ?? "window"
            if stats.lastOCRMillis > 0 { return "Analyzing “\(name)” – last OCR \(Int(stats.lastOCRMillis)) ms" }
            return "Analyzing “\(name)”"
        case .needsPermission: return "Screen capture was declined – allow it in System Settings"
        case .error(let message): return "Error: \(message)"
        }
    }

    func toggle() { isRunning ? stop() : chooseWindow() }

    /// Shows the system window picker (the same UI as Screen Recording).
    func chooseWindow() {
        guard state != .starting else { return }
        let picker = SCContentSharingPicker.shared
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = [.singleWindow]
        configuration.excludedBundleIDs = [Bundle.main.bundleIdentifier].compactMap { $0 }
        picker.defaultConfiguration = configuration
        picker.remove(pickerBridge)
        picker.add(pickerBridge)
        picker.isActive = true
        NSApp.activate(ignoringOtherApps: true)
        picker.present(using: .window)
    }

    func stop() {
        wantsActive = false
        target = nil
        targetName = nil
        state = .off
        stats = PipelineStats()
        Task { await teardown() }
    }

    /// Called on quit.
    func shutdown() {
        wantsActive = false
        mouseGate.stop()
        overlays.hide()
    }

    // MARK: Picker

    private func finishPicking() {
        let picker = SCContentSharingPicker.shared
        picker.isActive = false
        picker.remove(pickerBridge)
    }

    private func handlePicked(_ filter: SCContentFilter) {
        finishPicking()
        guard let window = filter.includedWindows.first else {
            state = .error("Please choose a single window.")
            return
        }
        let app = window.owningApplication?.applicationName ?? ""
        let title = window.title ?? ""
        let name = [app, title].filter { !$0.isEmpty }.joined(separator: " – ")
        let newTarget = CaptureTarget(filter: filter, windowID: window.windowID,
                                      title: name.isEmpty ? "Window" : name,
                                      scale: CGFloat(filter.pointPixelScale))
        Task { await begin(newTarget) }
    }

    // MARK: Session lifecycle

    private func startCoordinator(_ target: CaptureTarget) async throws {
        try await coordinator.start(target: target, windowSize: currentSize,
                                    settings: preferences.recognitionSettings, overlays: overlays) { [weak self] s in
            if self?.stats != s { self?.stats = s }
        }
    }

    private func begin(_ newTarget: CaptureTarget) async {
        await teardown()
        wantsActive = true
        suspendedForSystem = false
        state = .starting
        target = newTarget
        targetName = newTarget.title
        stats = PipelineStats()

        guard let info = WindowTracker.query(newTarget.windowID), info.bounds.width >= 16, info.bounds.height >= 16 else {
            wantsActive = false
            state = .error("Could not find the selected window.")
            return
        }
        currentSize = info.bounds.size
        overlays.show(targetWindowID: newTarget.windowID, quartzFrame: info.bounds)
        overlays.setVisible(info.onScreen)
        coordinator.onUnexpectedStop = { [weak self] error in self?.handleUnexpectedStop(error) }

        do {
            try await startCoordinator(newTarget)
        } catch {
            await teardown()
            wantsActive = false
            let code = (error as NSError).code
            state = code == -3801 ? .needsPermission : .error(error.localizedDescription)
            return
        }
        guard wantsActive else { await teardown(); return }

        let tracker = WindowTracker(windowID: newTarget.windowID)
        tracker.onChange = { [weak self] info in self?.windowChanged(info) }
        tracker.onGone = { [weak self] in self?.stop() }   // the window was closed
        tracker.start()
        self.tracker = tracker
        mouseGate.start()
        state = .active
    }

    private func teardown() async {
        resizeWork?.cancel()
        tracker?.stop()
        tracker = nil
        mouseGate.stop()
        overlays.hide()
        await coordinator.stop()
    }

    private func windowChanged(_ info: WindowTracker.Info) {
        guard state == .active else { return }
        overlays.move(quartzFrame: info.bounds)
        overlays.setVisible(info.onScreen)
        let resized = abs(info.bounds.width - currentSize.width) > 1.5 || abs(info.bounds.height - currentSize.height) > 1.5
        if resized {
            currentSize = info.bounds.size
            overlays.update(index: TextIndex())   // old coordinates no longer match
            scheduleRestart(after: 0.5)
        }
    }

    private func handleUnexpectedStop(_ error: Error) {
        guard wantsActive, state == .active else { return }
        scheduleRestart(after: 1.0)
    }

    private func scheduleRestart(after delay: TimeInterval) {
        resizeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.restartCapture() }
        }
        resizeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Same window, new stream (after a resize or an unexpected stop).
    private func restartCapture() {
        guard wantsActive, !suspendedForSystem, let target = target, currentSize.width >= 16, currentSize.height >= 16 else { return }
        Task {
            await coordinator.stop()
            do { try await startCoordinator(target) } catch { stop() }
        }
    }

    // MARK: System events

    private func suspendForSystem() {
        guard wantsActive, !suspendedForSystem else { return }
        suspendedForSystem = true
        state = .off
        Task { await teardown() }
    }

    private func resumeFromSystem(after delay: TimeInterval) {
        guard wantsActive, suspendedForSystem, let target = target else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self = self, self.wantsActive, self.suspendedForSystem else { return }
                self.suspendedForSystem = false
                Task { await self.begin(target) }
            }
        }
    }

    private func preferencesChanged() {
        overlays.applyPreferences()
        guard state == .active else { return }
        let settings = preferences.recognitionSettings
        Task { await coordinator.apply(settings: settings) }
    }
}
