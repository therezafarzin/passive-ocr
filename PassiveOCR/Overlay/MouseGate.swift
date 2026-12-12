import AppKit

/// Decides, on every pointer move, whether an overlay should capture the mouse.
///
/// macOS cannot forward an event from a window to the one beneath it, so the overlay must be either fully
/// click-through (`ignoresMouseEvents = true`) or fully interactive. We watch the pointer with event monitors
/// (global monitors need no Accessibility permission for mouse events) and flip the flag *before* the click happens:
///  * pointer over recognized text of the analyzed window (and that window is on top there) → interactive, so dragging selects text immediately (no activation step);
///  * anywhere else → click-through, so buttons, menus, links and video controls keep working;
///  * ⌥ held → always click-through;
///  * a mouse button already down (e.g. a slider drag that started elsewhere) → never switch mid-gesture.
@MainActor
final class MouseGate {
    private unowned let overlays: OverlayManager
    private var monitors: [Any] = []

    init(overlays: OverlayManager) { self.overlays = overlays }

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp, .flagsChanged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.evaluate() }
            return event
        }) { monitors.append(local) }
        // A click anywhere outside the overlay dismisses the current selection.
        if let down = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.overlays.clearSelections() }
        }) { monitors.append(down) }
        evaluate()
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        overlays.panel?.ignoresMouseEvents = true
    }

    func evaluate() {
        guard NSEvent.pressedMouseButtons == 0, let panel = overlays.panel else { return }
        let location = NSEvent.mouseLocation
        var interactive = false
        if !NSEvent.modifierFlags.contains(.option), panel.isVisible, panel.frame.contains(location) {
            let local = CoordinateMapper.appKitGlobalToDisplayLocal(location, screenFrame: panel.frame)
            // Only over recognized text, and only where the analyzed window is really on top.
            interactive = panel.overlayView.isInteractivePoint(local) && overlays.isTargetFrontmost(at: location)
        }
        if panel.ignoresMouseEvents == interactive { panel.ignoresMouseEvents = !interactive }
    }
}
