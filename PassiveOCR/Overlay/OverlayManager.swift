import AppKit

/// Owns the single overlay panel that follows the analyzed window, and implements copy / click-forwarding.
@MainActor
final class OverlayManager: OverlayViewDelegate {
    private(set) var panel: OverlayPanel?
    private(set) var targetWindowID: CGWindowID = 0
    private let preferences: Preferences

    init(preferences: Preferences) { self.preferences = preferences }

    private var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Window numbers of our own overlay (for exclusion lists).
    var windowNumbers: [CGWindowID] { panel.map { [CGWindowID($0.windowNumber)] } ?? [] }

    /// - Parameter quartzFrame: the target window's bounds in Quartz coordinates (top-left origin).
    func show(targetWindowID: CGWindowID, quartzFrame: CGRect) {
        self.targetWindowID = targetWindowID
        let frame = CoordinateMapper.quartzToAppKitRect(quartzFrame, primaryScreenHeight: primaryHeight)
        if panel == nil {
            let p = OverlayPanel(frame: frame)
            p.overlayView.delegate = self
            panel = p
        } else {
            panel?.setFrame(frame, display: false)
        }
        applyPreferences()
        panel?.orderFrontRegardless()
    }

    func move(quartzFrame: CGRect) {
        let frame = CoordinateMapper.quartzToAppKitRect(quartzFrame, primaryScreenHeight: primaryHeight)
        if panel?.frame != frame { panel?.setFrame(frame, display: false) }
    }

    func setVisible(_ visible: Bool) {
        if visible { panel?.orderFrontRegardless() } else { panel?.orderOut(nil) }
    }

    func hide() {
        panel?.overlayView.updateIndex(TextIndex())
        panel?.overlayView.clearSelection()
        panel?.ignoresMouseEvents = true
        panel?.orderOut(nil)
    }

    func update(index: TextIndex) { panel?.overlayView.updateIndex(index) }

    func clearSelections() { panel?.overlayView.clearSelection() }

    func applyPreferences() {
        panel?.overlayView.joinLinesWithSpace = preferences.joinLinesWithSpace
        panel?.overlayView.showOutlines = preferences.showOutlines
    }

    /// True when the analyzed window is the topmost window at this point, so an overlay click can never land on text that
    /// is actually hidden behind another window.
    func isTargetFrontmost(at appKitPoint: CGPoint) -> Bool {
        guard let panel = panel else { return false }
        let top = NSWindow.windowNumber(at: appKitPoint, belowWindowWithWindowNumber: panel.windowNumber)
        return top == Int(targetWindowID)
    }

    // MARK: OverlayViewDelegate

    func overlayView(_ view: OverlayView, didFinishSelection text: String, anchorRect: CGRect) {
        if preferences.autoCopy {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if preferences.showToast { view.showToast("Copied") }
        } else if preferences.showToast {
            view.showToast("Selected – right-click to copy")
        }
    }

    func overlayView(_ view: OverlayView, forwardClickAtDisplayPoint point: CGPoint) {
        guard preferences.forwardClicks, let panel = view.window as? OverlayPanel else { return }
        guard Permissions.postEventGranted else {
            Permissions.requestPostEvent()
            return
        }
        let global = CoordinateMapper.displayLocalToAppKitGlobal(point, screenFrame: panel.frame)
        let quartz = CoordinateMapper.appKitToQuartz(global, primaryScreenHeight: primaryHeight)

        // Let events fall through our window first, then replay the click so the app underneath receives it.
        panel.ignoresMouseEvents = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: quartz, mouseButton: .left)?
                .post(tap: .cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: quartz, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
        }
    }
}
