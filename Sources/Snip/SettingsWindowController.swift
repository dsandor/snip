import AppKit

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let regionRecorder = HotkeyRecorderButton()
    private let scrollRecorder = HotkeyRecorderButton()
    private let folderLabel = NSTextField(labelWithString: "")
    private let regionClipboardCheckbox = NSButton(checkboxWithTitle: "Copy region capture to clipboard", target: nil, action: nil)
    private let scrollClipboardCheckbox = NSButton(checkboxWithTitle: "Copy scrolling capture to clipboard", target: nil, action: nil)
    private let clipboardCheckbox = NSButton(checkboxWithTitle: "Copy screenshot to clipboard when saving", target: nil, action: nil)

    init() {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 460, height: 318),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Snip Settings"
        window.center()
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        reload()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        reload()
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        reload()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func buildContent() -> NSView {
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 460, height: 318))

        let regionTitle = label("Region capture shortcut")
        let scrollTitle = label("Scrolling capture shortcut")
        let folderTitle = label("Save folder")

        regionRecorder.onChange = { hotkey in
            AppSettings.shared.regionHotkey = hotkey
            HotkeyManager.shared.registerFromSettings()
        }
        scrollRecorder.onChange = { hotkey in
            AppSettings.shared.scrollHotkey = hotkey
            HotkeyManager.shared.registerFromSettings()
        }

        folderLabel.lineBreakMode = .byTruncatingMiddle
        folderLabel.textColor = .secondaryLabelColor

        let choose = NSButton(title: "Choose…", target: self, action: #selector(chooseFolder))
        choose.bezelStyle = .rounded

        regionClipboardCheckbox.target = self
        regionClipboardCheckbox.action = #selector(toggleRegionClipboard)
        scrollClipboardCheckbox.target = self
        scrollClipboardCheckbox.action = #selector(toggleScrollClipboard)
        clipboardCheckbox.target = self
        clipboardCheckbox.action = #selector(toggleClipboard)

        let hint = NSTextField(wrappingLabelWithString: "Click a shortcut field, then press a new key combination. Escape cancels recording.")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 11)

        let views: [NSView] = [
            regionTitle, regionRecorder, regionClipboardCheckbox,
            scrollTitle, scrollRecorder, scrollClipboardCheckbox,
            folderTitle, folderLabel, choose, clipboardCheckbox, hint
        ]
        for view in views {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }

        NSLayoutConstraint.activate([
            regionTitle.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            regionTitle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            regionRecorder.centerYAnchor.constraint(equalTo: regionTitle.centerYAnchor),
            regionRecorder.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            regionRecorder.widthAnchor.constraint(equalToConstant: 140),

            regionClipboardCheckbox.topAnchor.constraint(equalTo: regionTitle.bottomAnchor, constant: 10),
            regionClipboardCheckbox.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),

            scrollTitle.topAnchor.constraint(equalTo: regionClipboardCheckbox.bottomAnchor, constant: 18),
            scrollTitle.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),
            scrollRecorder.centerYAnchor.constraint(equalTo: scrollTitle.centerYAnchor),
            scrollRecorder.trailingAnchor.constraint(equalTo: regionRecorder.trailingAnchor),
            scrollRecorder.widthAnchor.constraint(equalToConstant: 140),

            scrollClipboardCheckbox.topAnchor.constraint(equalTo: scrollTitle.bottomAnchor, constant: 10),
            scrollClipboardCheckbox.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),

            folderTitle.topAnchor.constraint(equalTo: scrollClipboardCheckbox.bottomAnchor, constant: 22),
            folderTitle.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),
            choose.centerYAnchor.constraint(equalTo: folderTitle.centerYAnchor),
            choose.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            folderLabel.topAnchor.constraint(equalTo: folderTitle.bottomAnchor, constant: 6),
            folderLabel.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),
            folderLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),

            clipboardCheckbox.topAnchor.constraint(equalTo: folderLabel.bottomAnchor, constant: 18),
            clipboardCheckbox.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),

            hint.topAnchor.constraint(equalTo: clipboardCheckbox.bottomAnchor, constant: 16),
            hint.leadingAnchor.constraint(equalTo: regionTitle.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20)
        ])
        return root
    }

    private func reload() {
        regionRecorder.hotkey = AppSettings.shared.regionHotkey
        scrollRecorder.hotkey = AppSettings.shared.scrollHotkey
        folderLabel.stringValue = AppSettings.shared.saveDirectory.path
        regionClipboardCheckbox.state = AppSettings.shared.copyRegionToClipboard ? .on : .off
        scrollClipboardCheckbox.state = AppSettings.shared.copyScrollToClipboard ? .on : .off
        clipboardCheckbox.state = AppSettings.shared.copyToClipboard ? .on : .off
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = AppSettings.shared.saveDirectory
        if panel.runModal() == .OK, let url = panel.url {
            AppSettings.shared.saveDirectory = url
            folderLabel.stringValue = url.path
        }
    }

    @objc private func toggleRegionClipboard() {
        AppSettings.shared.copyRegionToClipboard = regionClipboardCheckbox.state == .on
    }

    @objc private func toggleScrollClipboard() {
        AppSettings.shared.copyScrollToClipboard = scrollClipboardCheckbox.state == .on
    }

    @objc private func toggleClipboard() {
        AppSettings.shared.copyToClipboard = clipboardCheckbox.state == .on
    }

    private func label(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: 13, weight: .medium)
        return field
    }
}

@MainActor
final class HotkeyRecorderButton: NSButton {
    var hotkey: Hotkey = .regionDefault {
        didSet { title = recording ? "Press keys…" : hotkey.displayString }
    }
    var onChange: ((Hotkey) -> Void)?

    private var recording = false
    private var monitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(toggleRecording)
        title = hotkey.displayString
    }

    required init?(coder: NSCoder) { nil }

    @objc private func toggleRecording() {
        if recording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        recording = true
        title = "Press keys…"
        window?.makeFirstResponder(self)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.stopRecording()
                return nil
            }
            if let hotkey = Hotkey.from(event: event) {
                self.hotkey = hotkey
                self.onChange?(hotkey)
                self.stopRecording()
                return nil
            }
            return nil
        }
    }

    private func stopRecording() {
        recording = false
        title = hotkey.displayString
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
