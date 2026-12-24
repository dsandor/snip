import AppKit

@MainActor
final class RegionSelector {
    private var windows: [OverlayWindow] = []
    private var completion: ((CGRect?) -> Void)?
    private var startPoint: CGPoint?
    private var currentRect: CGRect?
    private var keyMonitor: Any?

    private var cursorPushed = false

    func begin(completion: @escaping (CGRect?) -> Void) {
        cancel()
        self.completion = completion
        NSApp.activate()

        for screen in NSScreen.screens {
            let window = OverlayWindow(screen: screen, selector: self)
            windows.append(window)
            window.orderFrontRegardless()
        }
        if let keyWindow = windows.first {
            keyWindow.makeKey()
            keyWindow.makeFirstResponder(keyWindow.overlayView)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.finish(nil)
                return nil
            }
            return event
        }

        NSCursor.crosshair.push()
        cursorPushed = true
    }

    func cancel() {
        finish(nil)
    }

    fileprivate func mouseDown(at screenPoint: CGPoint) {
        startPoint = screenPoint
        currentRect = CGRect(origin: screenPoint, size: .zero)
        redraw()
    }

    fileprivate func mouseDragged(to screenPoint: CGPoint) {
        guard let startPoint else { return }
        currentRect = ScreenGeometry.normalized(CGRect(
            x: startPoint.x,
            y: startPoint.y,
            width: screenPoint.x - startPoint.x,
            height: screenPoint.y - startPoint.y
        ))
        redraw()
    }

    fileprivate func mouseUp(at screenPoint: CGPoint) {
        mouseDragged(to: screenPoint)
        guard let rect = currentRect, rect.width >= 8, rect.height >= 8 else {
            finish(nil)
            return
        }
        finish(rect)
    }

    fileprivate var selectionRect: CGRect? { currentRect }

    private func redraw() {
        for window in windows {
            window.overlayView.needsDisplay = true
        }
    }

    private func finish(_ rect: CGRect?) {
        if keyMonitor != nil {
            NSEvent.removeMonitor(keyMonitor!)
            keyMonitor = nil
        }
        if cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll()
        startPoint = nil
        currentRect = nil
        let callback = completion
        completion = nil
        callback?(rect)
    }
}

private final class OverlayWindow: NSPanel {
    let overlayView: OverlayView

    init(screen: NSScreen, selector: RegionSelector) {
        overlayView = OverlayView(selector: selector)
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        setFrame(screen.frame, display: true)
        isOpaque = false
        backgroundColor = .clear
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        ignoresMouseEvents = false
        hasShadow = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isFloatingPanel = true
        worksWhenModal = true
        contentView = overlayView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class OverlayView: NSView {
    weak var selector: RegionSelector?

    init(selector: RegionSelector) {
        self.selector = selector
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.28).setFill()
        bounds.fill()

        guard let window, let global = selector?.selectionRect else { return }
        let local = convertFromScreen(global, window: window)
        guard local.intersects(bounds) else { return }

        NSColor.clear.setFill()
        local.fill(using: .copy)

        NSColor.white.setStroke()
        let path = NSBezierPath(rect: local.insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = 1.5
        path.stroke()

        let label = "\(Int(global.width)) × \(Int(global.height))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = label.size(withAttributes: attrs)
        let labelOrigin = CGPoint(x: local.minX, y: min(bounds.maxY - size.height - 6, local.maxY + 6))
        let bg = CGRect(x: labelOrigin.x, y: labelOrigin.y, width: size.width + 10, height: size.height + 4)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        label.draw(at: CGPoint(x: bg.minX + 5, y: bg.minY + 2), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        selector?.mouseDown(at: NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        selector?.mouseDragged(to: NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        selector?.mouseUp(at: NSEvent.mouseLocation)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    private func convertFromScreen(_ rect: CGRect, window: NSWindow) -> CGRect {
        let origin = window.convertFromScreen(CGRect(origin: rect.origin, size: .zero)).origin
        let topRight = window.convertFromScreen(CGRect(origin: CGPoint(x: rect.maxX, y: rect.maxY), size: .zero)).origin
        return ScreenGeometry.normalized(CGRect(
            x: origin.x,
            y: origin.y,
            width: topRight.x - origin.x,
            height: topRight.y - origin.y
        ))
    }
}
