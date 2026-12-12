import AppKit

@MainActor
protocol OverlayViewDelegate: AnyObject {
    func overlayView(_ view: OverlayView, didFinishSelection text: String, anchorRect: CGRect)
    func overlayView(_ view: OverlayView, forwardClickAtDisplayPoint point: CGPoint)
}

/// Draws nothing except selection highlights (and optional debug outlines); owns the selection state machine.
/// Coordinates: the view is flipped and fills its screen, so view coordinates == display-local points.
final class OverlayView: NSView {
    weak var delegate: OverlayViewDelegate?
    var joinLinesWithSpace = false
    var showOutlines = false { didSet { needsDisplay = true } }

    private(set) var index = TextIndex()
    private var pendingIndex: TextIndex?
    private var selection: TextSelection?
    private var isDragging = false
    private var didDrag = false
    private var mouseDownPoint: CGPoint = .zero
    private var toastText: String?
    private var toastRect: CGRect = .zero
    private var toastTimer: Timer?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Data

    func updateIndex(_ new: TextIndex) {
        if isDragging { pendingIndex = new; return }   // never change geometry under the user's cursor
        apply(new)
    }

    private func apply(_ new: TextIndex) {
        if let sel = selection {
            let before = index.text(for: sel, joinLinesWithSpace: joinLinesWithSpace)
            let after = new.text(for: sel, joinLinesWithSpace: joinLinesWithSpace)
            if before != after { selection = nil }   // the text under the selection changed
        }
        index = new
        needsDisplay = true
    }

    func isInteractivePoint(_ p: CGPoint) -> Bool { index.isTextPoint(p) }

    func clearSelection() {
        guard selection != nil else { return }
        selection = nil
        needsDisplay = true
    }

    var hasSelection: Bool { selection.map { !$0.isCollapsed } ?? false }

    // MARK: Cursor

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.cursorUpdate, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func cursorUpdate(with event: NSEvent) { NSCursor.iBeam.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.iBeam.set() }

    // MARK: Mouse

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        mouseDownPoint = p
        didDrag = false
        guard let pos = index.position(at: p) else { return }
        isDragging = true
        switch event.clickCount {
        case 1: selection = TextSelection(anchor: pos, focus: pos)
        case 2: selection = index.selection(.word, aroundWord: pos.word)
        case 3: selection = index.selection(.sentence, aroundWord: pos.word)
        default: selection = index.selection(.paragraph, aroundWord: pos.word)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, event.clickCount == 1 else { return }
        let p = point(event)
        if hypot(p.x - mouseDownPoint.x, p.y - mouseDownPoint.y) > 3 { didDrag = true }
        if didDrag, let pos = index.position(at: p), var sel = selection {
            sel.focus = pos
            selection = sel
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        let p = point(event)
        defer {
            isDragging = false
            if let pendingIndex = pendingIndex { self.pendingIndex = nil; apply(pendingIndex) }
        }
        guard isDragging else { return }
        if event.clickCount == 1 && !didDrag {
            // A plain click: nothing to select. Optionally replay it to the app underneath.
            selection = nil
            needsDisplay = true
            delegate?.overlayView(self, forwardClickAtDisplayPoint: p)
            return
        }
        finishSelection()
    }

    private func finishSelection() {
        guard let sel = selection, !sel.isCollapsed else { return }
        let text = index.text(for: sel, joinLinesWithSpace: joinLinesWithSpace)
        guard !text.isEmpty, let rect = index.boundingRect(for: sel) else { return }
        delegate?.overlayView(self, didFinishSelection: text, anchorRect: rect)
    }

    // MARK: Context menu

    override func rightMouseDown(with event: NSEvent) {
        let p = point(event)
        if !hasSelection, let pos = index.position(at: p) {
            selection = index.selection(.word, aroundWord: pos.word)
            needsDisplay = true
        }
        guard hasSelection else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: "Copy", action: #selector(copySelection), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Look Up", action: #selector(lookUpSelection), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Search with Google", action: #selector(searchSelection), keyEquivalent: "").target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    private var selectedString: String {
        guard let sel = selection else { return "" }
        return index.text(for: sel, joinLinesWithSpace: joinLinesWithSpace)
    }

    @objc private func copySelection() {
        let text = selectedString
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast("Copied")
    }

    @objc private func lookUpSelection() {
        let text = selectedString
        guard !text.isEmpty, let sel = selection, let rect = index.boundingRect(for: sel) else { return }
        showDefinition(for: NSAttributedString(string: text), at: CGPoint(x: rect.minX, y: rect.maxY))
    }

    @objc private func searchSelection() {
        let text = selectedString
        guard let q = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.google.com/search?q=\(q)") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Toast

    func showToast(_ text: String) {
        guard let sel = selection, let rect = index.boundingRect(for: sel) else { return }
        toastText = text
        toastRect = rect
        needsDisplay = true
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.toastText = nil
                self?.needsDisplay = true
            }
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        if showOutlines {
            NSColor.systemGreen.withAlphaComponent(0.7).setStroke()
            for w in index.words {
                let path = NSBezierPath(rect: w.rect)
                path.lineWidth = 1
                path.stroke()
            }
        }
        if let sel = selection, !sel.isCollapsed {
            NSColor.controlAccentColor.withAlphaComponent(0.38).setFill()
            for r in index.highlightRects(for: sel) {
                NSBezierPath(roundedRect: r.insetBy(dx: -1, dy: -1), xRadius: 2, yRadius: 2).fill()
            }
        }
        if let text = toastText { drawToast(text) }
    }

    private func drawToast(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let pill = NSRect(x: toastRect.midX - (size.width + 20) / 2,
                          y: max(4, toastRect.minY - size.height - 14),
                          width: size.width + 20, height: size.height + 8)
        NSColor.black.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        (text as NSString).draw(at: NSPoint(x: pill.minX + 10, y: pill.minY + 4), withAttributes: attrs)
    }
}
