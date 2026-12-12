import AppKit

/// Transparent, borderless, non-activating panel that sits exactly on top of the analyzed window.
/// It ignores mouse events by default (full click-through); `MouseGate` flips that only while the pointer is over recognized text.
final class OverlayPanel: NSPanel {
    let overlayView: OverlayView

    /// - Parameter frame: AppKit global coordinates (bottom-left origin).
    init(frame: NSRect) {
        self.overlayView = OverlayView(frame: NSRect(origin: .zero, size: frame.size))
        super.init(contentRect: frame,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        overlayView.autoresizingMask = [.width, .height]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        sharingType = .none
        contentView = overlayView
        setFrame(frame, display: false)
    }

    // Never take keyboard focus from the app underneath (video players rely on it for space/arrow keys).
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
