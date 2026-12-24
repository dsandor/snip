import AppKit
import UniformTypeIdentifiers

@MainActor
final class AnnotationWindowController: NSWindowController, NSWindowDelegate {
    private let sourceImage: CGImage
    private let canvas: AnnotationCanvasView
    private let colorWell = NSColorWell()
    private var toolButtons: [AnnotationTool: ToolbarIconButton] = [:]
    private let zoomLabel = NSTextField(labelWithString: "100%")
    private var saved = false

    init(image: CGImage) {
        self.sourceImage = image
        let nsImage = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        canvas = AnnotationCanvasView(image: nsImage, pixelSize: CGSize(width: image.width, height: image.height))
        canvas.cgImage = image
        canvas.color = AppSettings.shared.annotationColor

        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let width = min(max(CGFloat(image.width) + 40, 720), screen.width * 0.9)
        let height = min(max(CGFloat(image.height) + 120, 480), screen.height * 0.9)
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Snip"
        window.titlebarAppearsTransparent = false
        window.center()
        window.minSize = NSSize(width: 680, height: 440)
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        canvas.tool = .rectangle
        canvas.onZoomChange = { [weak self] zoom in
            self?.zoomLabel.stringValue = "\(Int((zoom * 100).rounded()))%"
        }
        updateToolButtons()
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if saved || canvas.annotations.isEmpty {
            return true
        }
        let alert = NSAlert()
        alert.messageText = "Save this screenshot?"
        alert.informativeText = "You have unsaved annotations."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            save(toDefaultLocation: true)
            return saved
        }
        return response == .alertSecondButtonReturn
    }

    private func buildContent() -> NSView {
        let root = NSView(frame: window?.contentView?.bounds ?? .zero)
        root.autoresizingMask = [.width, .height]

        let toolbar = NSVisualEffectView()
        toolbar.material = .headerView
        toolbar.blendingMode = .withinWindow
        toolbar.state = .followsWindowActiveState
        toolbar.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false

        let tools = NSStackView()
        tools.orientation = .horizontal
        tools.spacing = 4
        tools.edgeInsets = NSEdgeInsets(top: 3, left: 3, bottom: 3, right: 3)
        tools.wantsLayer = true
        tools.layer?.cornerRadius = 8
        tools.layer?.backgroundColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.18).cgColor

        for tool in AnnotationTool.allCases {
            let button = ToolbarIconButton(symbolName: tool.symbolName, tooltip: tool.title)
            button.target = self
            button.action = #selector(selectTool(_:))
            button.tag = tool.rawValue
            toolButtons[tool] = button
            tools.addArrangedSubview(button)
        }
        row.addArrangedSubview(tools)

        colorWell.color = canvas.color
        colorWell.target = self
        colorWell.action = #selector(colorChanged)
        colorWell.translatesAutoresizingMaskIntoConstraints = false
        colorWell.widthAnchor.constraint(equalToConstant: 36).isActive = true
        colorWell.heightAnchor.constraint(equalToConstant: 28).isActive = true
        colorWell.toolTip = "Annotation color"
        row.addArrangedSubview(colorWell)

        let zoomOutButton = ToolbarIconButton(symbolName: "minus.magnifyingglass", tooltip: "Zoom out")
        zoomOutButton.target = self
        zoomOutButton.action = #selector(zoomOut)
        row.addArrangedSubview(zoomOutButton)

        zoomLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        zoomLabel.textColor = .secondaryLabelColor
        zoomLabel.alignment = .center
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        zoomLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true
        row.addArrangedSubview(zoomLabel)

        let zoomInButton = ToolbarIconButton(symbolName: "plus.magnifyingglass", tooltip: "Zoom in")
        zoomInButton.target = self
        zoomInButton.action = #selector(zoomIn)
        row.addArrangedSubview(zoomInButton)

        let zoomFitButton = ToolbarTextButton(title: "Fit", tooltip: "Fit screenshot in the window")
        zoomFitButton.target = self
        zoomFitButton.action = #selector(zoomFit)
        row.addArrangedSubview(zoomFitButton)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(spacer)

        let undoButton = ToolbarIconButton(symbolName: "arrow.uturn.backward", tooltip: "Undo")
        undoButton.target = self
        undoButton.action = #selector(undo)
        undoButton.keyEquivalent = "z"
        undoButton.keyEquivalentModifierMask = [.command]
        row.addArrangedSubview(undoButton)

        let copyButton = ToolbarTextButton(title: "Copy", tooltip: "Copy to clipboard")
        copyButton.target = self
        copyButton.action = #selector(copyImage)
        row.addArrangedSubview(copyButton)

        let saveAsButton = ToolbarTextButton(title: "Save As…", tooltip: "Save to a chosen location")
        saveAsButton.target = self
        saveAsButton.action = #selector(saveAs)
        row.addArrangedSubview(saveAsButton)

        let saveButton = ToolbarTextButton(title: "Save", tooltip: "Save to the Snip folder", prominent: true)
        saveButton.target = self
        saveButton.action = #selector(saveDefault)
        saveButton.keyEquivalent = "s"
        saveButton.keyEquivalentModifierMask = [.command]
        row.addArrangedSubview(saveButton)

        toolbar.addSubview(row)
        canvas.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(toolbar)
        root.addSubview(canvas)

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: root.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 52),
            row.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor),
            row.topAnchor.constraint(equalTo: toolbar.topAnchor),
            row.bottomAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        return root
    }

    @objc private func selectTool(_ sender: NSButton) {
        if let tool = AnnotationTool(rawValue: sender.tag) {
            canvas.tool = tool
            updateToolButtons()
        }
    }

    @objc private func colorChanged() {
        canvas.color = colorWell.color
        AppSettings.shared.annotationColor = colorWell.color
    }

    @objc private func undo() {
        canvas.undo()
    }

    @objc private func zoomIn() {
        canvas.zoomIn()
    }

    @objc private func zoomOut() {
        canvas.zoomOut()
    }

    @objc private func zoomFit() {
        canvas.zoomToFit()
    }

    @objc private func copyImage() {
        guard let rendered = renderedImage() else { return }
        writeToPasteboard(rendered)
    }

    @objc private func saveAs() {
        save(toDefaultLocation: false)
    }

    @objc private func saveDefault() {
        save(toDefaultLocation: true)
    }

    private func updateToolButtons() {
        for (tool, button) in toolButtons {
            button.isSelectedTool = tool == canvas.tool
        }
    }

    private func renderedImage() -> CGImage? {
        AnnotationRenderer.render(image: sourceImage, annotations: canvas.annotations)
    }

    private func save(toDefaultLocation: Bool) {
        guard let rendered = renderedImage() else { return }
        do {
            let url: URL
            if toDefaultLocation {
                try AppSettings.shared.ensureSaveDirectory()
                url = AppSettings.shared.saveDirectory.appendingPathComponent(Self.defaultFilename())
            } else {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.png]
                panel.nameFieldStringValue = Self.defaultFilename()
                panel.directoryURL = AppSettings.shared.saveDirectory
                guard panel.runModal() == .OK, let chosen = panel.url else { return }
                url = chosen
            }
            try writePNG(rendered, to: url)
            if AppSettings.shared.copyToClipboard {
                writeToPasteboard(rendered)
            }
            saved = true
            window?.title = "Snip — Saved"
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Snip", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode PNG."])
        }
        try data.write(to: url)
    }

    private func writeToPasteboard(_ image: CGImage) {
        Pasteboard.copy(image)
    }

    private static func defaultFilename() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "Snip-\(formatter.string(from: Date())).png"
    }
}

@MainActor
final class ToolbarIconButton: NSButton {
    var isSelectedTool = false {
        didSet { needsDisplay = true }
    }

    private var hovering = false

    init(symbolName: String, tooltip: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 32, height: 28))
        bezelStyle = .regularSquare
        isBordered = false
        imagePosition = .imageOnly
        image = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)
        image?.isTemplate = true
        self.toolTip = tooltip
        setButtonType(.momentaryChange)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 32).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        if isSelectedTool {
            NSColor.controlAccentColor.withAlphaComponent(0.22).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        } else if hovering {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        }

        let tint = isSelectedTool ? NSColor.controlAccentColor : NSColor.labelColor
        contentTintColor = tint
        super.draw(dirtyRect)
    }
}

@MainActor
final class ToolbarTextButton: NSButton {
    private let prominent: Bool
    private var hovering = false

    init(title: String, tooltip: String, prominent: Bool = false) {
        self.prominent = prominent
        super.init(frame: .zero)
        self.title = title
        self.toolTip = tooltip
        bezelStyle = .regularSquare
        isBordered = false
        font = .systemFont(ofSize: 12, weight: prominent ? .semibold : .medium)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 28).isActive = true
        wantsLayer = true
        setContentHuggingPriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + 18, height: 28)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        if prominent {
            let color = hovering ? NSColor.controlAccentColor.blended(withFraction: 0.12, of: .white) ?? .controlAccentColor : .controlAccentColor
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
            attributedTitle = NSAttributedString(string: title, attributes: [
                .font: font ?? NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white
            ])
        } else {
            NSColor.labelColor.withAlphaComponent(hovering ? 0.12 : 0.07).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
            attributedTitle = NSAttributedString(string: title, attributes: [
                .font: font ?? NSFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ])
        }
        super.draw(dirtyRect)
    }
}
