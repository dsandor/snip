import AppKit

@MainActor
final class AnnotationCanvasView: NSView {
    var image: NSImage
    var cgImage: CGImage?
    var imagePixelSize: CGSize
    var tool: AnnotationTool = .rectangle
    var color: NSColor = .systemRed
    var lineWidth: CGFloat = 3
    var annotations: [Annotation] = []
    var onChange: (() -> Void)?

    private var draft: Annotation?
    private var imageDrawRect: CGRect = .zero
    private(set) var zoom: CGFloat = 1
    private var pan: CGPoint = .zero
    var onZoomChange: ((CGFloat) -> Void)?

    init(image: NSImage, pixelSize: CGSize) {
        self.image = image
        self.imagePixelSize = pixelSize
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()

        imageDrawRect = fittedImageRect()
        drawScreenshot(in: imageDrawRect)

        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: imageDrawRect.minX, yBy: imageDrawRect.minY)
        let scaleX = imageDrawRect.width / max(imagePixelSize.width, 1)
        let scaleY = imageDrawRect.height / max(imagePixelSize.height, 1)
        transform.scaleX(by: scaleX, yBy: scaleY)
        transform.concat()

        for annotation in annotations {
            annotation.drawPreview(in: self)
        }
        draft?.drawPreview(in: self)
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let point = imagePoint(from: event) else { return }
        draft = Annotation(tool: tool, start: point, end: point, color: color, lineWidth: lineWidthInImageSpace())
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var draft, let point = imagePoint(from: event) else { return }
        draft.end = point
        self.draft = draft
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard var draft else { return }
        if let point = imagePoint(from: event) {
            draft.end = point
        }
        let dx = abs(draft.end.x - draft.start.x)
        let dy = abs(draft.end.y - draft.start.y)
        if dx >= 3 || dy >= 3 {
            annotations.append(draft)
            onChange?()
        }
        self.draft = nil
        needsDisplay = true
    }

    func undo() {
        guard !annotations.isEmpty else { return }
        annotations.removeLast()
        onChange?()
        needsDisplay = true
    }

    func setZoom(_ value: CGFloat) {
        let clamped = min(8, max(0.25, value))
        guard abs(clamped - zoom) > 0.001 else { return }
        zoom = clamped
        if zoom <= 1.001 {
            pan = .zero
        } else {
            clampPan()
        }
        onZoomChange?(zoom)
        needsDisplay = true
    }

    func zoomIn() { setZoom(zoom * 1.25) }
    func zoomOut() { setZoom(zoom / 1.25) }
    func zoomToFit() { setZoom(1) }

    override func magnify(with event: NSEvent) {
        setZoom(zoom * (1 + event.magnification))
    }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY
            setZoom(zoom * (1 + delta * 0.01))
            return
        }
        if zoom > 1.001 {
            pan.x += event.scrollingDeltaX
            pan.y += event.scrollingDeltaY
            clampPan()
            needsDisplay = true
            return
        }
        super.scrollWheel(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers {
            case "=", "+":
                zoomIn()
                return
            case "-":
                zoomOut()
                return
            case "0":
                zoomToFit()
                return
            default:
                break
            }
        }
        super.keyDown(with: event)
    }

    /// The canvas is flipped so annotation coordinates match image pixels.
    /// CGImage drawing still uses a bottom-left origin, so compensate here.
    private func drawScreenshot(in rect: CGRect) {
        guard let cgImage = cgImage ?? image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let ctx = NSGraphicsContext.current?.cgContext else {
            image.draw(in: rect, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
            return
        }
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    private func fittedImageRect() -> CGRect {
        let inset = bounds.insetBy(dx: 16, dy: 16)
        let imageSize = imagePixelSize
        guard imageSize.width > 0, imageSize.height > 0, inset.width > 0, inset.height > 0 else {
            return inset
        }
        let fit = min(inset.width / imageSize.width, inset.height / imageSize.height)
        let scale = fit * zoom
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: inset.midX - size.width / 2 + pan.x,
            y: inset.midY - size.height / 2 + pan.y,
            width: size.width,
            height: size.height
        )
    }

    private func clampPan() {
        let inset = bounds.insetBy(dx: 16, dy: 16)
        let fit = min(inset.width / max(imagePixelSize.width, 1), inset.height / max(imagePixelSize.height, 1))
        let size = CGSize(width: imagePixelSize.width * fit * zoom, height: imagePixelSize.height * fit * zoom)
        let maxX = max(0, (size.width - inset.width) / 2 + 24)
        let maxY = max(0, (size.height - inset.height) / 2 + 24)
        pan.x = min(maxX, max(-maxX, pan.x))
        pan.y = min(maxY, max(-maxY, pan.y))
    }

    private func imagePoint(from event: NSEvent) -> CGPoint? {
        let viewPoint = convert(event.locationInWindow, from: nil)
        let rect = fittedImageRect()
        guard rect.contains(viewPoint) else { return nil }
        let x = (viewPoint.x - rect.minX) / rect.width * imagePixelSize.width
        let y = (viewPoint.y - rect.minY) / rect.height * imagePixelSize.height
        return CGPoint(x: x, y: y)
    }

    private func lineWidthInImageSpace() -> CGFloat {
        let rect = fittedImageRect()
        let scale = rect.width / max(imagePixelSize.width, 1)
        return max(2, lineWidth / max(scale, 0.01))
    }
}
