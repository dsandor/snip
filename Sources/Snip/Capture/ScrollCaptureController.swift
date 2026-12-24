import AppKit

@MainActor
final class ScrollCaptureController {
    private var region: CGRect = .zero
    private var frames: [CGImage] = []
    private var timer: Timer?
    private var capturing = false
    private var borderWindow: NSWindow?
    private var hud: ScrollHUDWindow?
    private var completion: ((CGImage?) -> Void)?
    private var keyMonitor: Any?
    private let maxFrames = 80

    func begin(region: CGRect, completion: @escaping (CGImage?) -> Void) {
        stop(result: nil, invokeCompletion: false)
        self.region = region
        self.completion = completion
        frames.removeAll()
        showChrome()
        captureFrame()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.captureFrame()
            }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.stop(result: nil, invokeCompletion: true)
                return nil
            }
            if event.keyCode == 36 { // Return
                self?.finish()
                return nil
            }
            return event
        }
    }

    private func captureFrame() {
        guard !capturing, frames.count < maxFrames else { return }
        capturing = true
        let region = self.region
        Task {
            do {
                let image = try await ScreenCapturer.capture(appKitRect: region)
                await MainActor.run {
                    self.appendIfNew(image)
                    self.capturing = false
                }
            } catch {
                await MainActor.run {
                    self.capturing = false
                    NSLog("Snip scroll capture failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func appendIfNew(_ image: CGImage) {
        if let last = frames.last,
           let a = ImageStitcher.bitmap(from: last),
           let b = ImageStitcher.bitmap(from: image),
           ImageStitcher.imagesAreSimilar(a, b) {
            hud?.update(frameCount: frames.count)
            return
        }
        frames.append(image)
        hud?.update(frameCount: frames.count)
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        hud?.setBusy(true)
        let frames = self.frames
        Task.detached(priority: .userInitiated) {
            let stitched = ImageStitcher.stitch(frames)
            await MainActor.run {
                self.stop(result: stitched, invokeCompletion: true)
            }
        }
    }

    private func stop(result: CGImage?, invokeCompletion: Bool) {
        timer?.invalidate()
        timer = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        borderWindow?.orderOut(nil)
        borderWindow = nil
        hud?.orderOut(nil)
        hud = nil
        capturing = false
        let callback = completion
        completion = nil
        if invokeCompletion {
            callback?(result)
        }
    }

    private func showChrome() {
        let border = NSWindow(
            contentRect: region.insetBy(dx: -3, dy: -3),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        border.isOpaque = false
        border.backgroundColor = .clear
        border.level = .statusBar
        border.ignoresMouseEvents = true
        border.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        border.hasShadow = false
        let view = BorderView(frame: NSRect(origin: .zero, size: border.frame.size))
        border.contentView = view
        border.orderFrontRegardless()
        borderWindow = border

        let hudSize = CGSize(width: 340, height: 86)
        var hudOrigin = CGPoint(x: region.midX - hudSize.width / 2, y: region.minY - hudSize.height - 12)
        if let screen = ScreenGeometry.screen(containingAppKit: region) {
            if hudOrigin.y < screen.visibleFrame.minY + 8 {
                hudOrigin.y = region.maxY + 12
            }
            hudOrigin.x = min(max(hudOrigin.x, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - hudSize.width - 8)
        }
        let hud = ScrollHUDWindow(contentRect: CGRect(origin: hudOrigin, size: hudSize))
        hud.onDone = { [weak self] in self?.finish() }
        hud.onCancel = { [weak self] in self?.stop(result: nil, invokeCompletion: true) }
        hud.orderFrontRegardless()
        hud.makeKey()
        self.hud = hud
        NSApp.activate()
    }
}

private final class BorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemBlue.setStroke()
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
        path.lineWidth = 3
        path.stroke()
    }
}

private final class ScrollHUDWindow: NSPanel {
    var onDone: (() -> Void)?
    var onCancel: (() -> Void)?
    private let statusLabel = NSTextField(labelWithString: "Scroll the content, then click Done")
    private let countLabel = NSTextField(labelWithString: "Frames: 1")
    private let doneButton = NSButton(title: "Done", target: nil, action: nil)
    private let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)

    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false

        let container = NSView(frame: CGRect(origin: .zero, size: contentRect.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.96).cgColor
        container.layer?.cornerRadius = 10

        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        countLabel.font = .systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor

        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\r"
        doneButton.target = self
        doneButton.action = #selector(doneClicked)
        cancelButton.bezelStyle = .rounded
        cancelButton.target = self
        cancelButton.action = #selector(cancelClicked)

        statusLabel.frame = CGRect(x: 14, y: 54, width: 312, height: 20)
        countLabel.frame = CGRect(x: 14, y: 34, width: 312, height: 16)
        cancelButton.frame = CGRect(x: 150, y: 8, width: 84, height: 24)
        doneButton.frame = CGRect(x: 242, y: 8, width: 84, height: 24)

        container.addSubview(statusLabel)
        container.addSubview(countLabel)
        container.addSubview(cancelButton)
        container.addSubview(doneButton)
        contentView = container
    }

    func update(frameCount: Int) {
        countLabel.stringValue = "Frames: \(frameCount)  ·  Return to finish, Esc to cancel"
    }

    func setBusy(_ busy: Bool) {
        doneButton.isEnabled = !busy
        statusLabel.stringValue = busy ? "Stitching screenshot…" : "Scroll the content, then click Done"
    }

    @objc private func doneClicked() { onDone?() }
    @objc private func cancelClicked() { onCancel?() }

    override var canBecomeKey: Bool { true }
}
