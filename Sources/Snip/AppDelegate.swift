import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let menuBar = MenuBarController()
    private let regionSelector = RegionSelector()
    private let scrollCapture = ScrollCaptureController()
    private var settingsWindow: SettingsWindowController?
    private var annotationWindow: AnnotationWindowController?
    private var busy = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        menuBar.onRegion = { [weak self] in self?.startRegionCapture() }
        menuBar.onScroll = { [weak self] in self?.startScrollCapture() }
        menuBar.onSettings = { [weak self] in self?.openSettings() }
        menuBar.install()

        HotkeyManager.shared.onRegion = { [weak self] in self?.startRegionCapture() }
        HotkeyManager.shared.onScroll = { [weak self] in self?.startScrollCapture() }
        HotkeyManager.shared.registerFromSettings()
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotkeyManager.shared.unregisterAll()
    }

    private func startRegionCapture() {
        guard !busy else { return }
        busy = true
        Task { [weak self] in
            guard let self else { return }
            guard await Permissions.ensureScreenRecording() else {
                self.busy = false
                return
            }
            self.regionSelector.begin { [weak self] rect in
                guard let self else { return }
                guard let rect else {
                    self.busy = false
                    return
                }
                Task { await self.captureAndAnnotate(rect: rect, mode: .region) }
            }
        }
    }

    private func startScrollCapture() {
        guard !busy else { return }
        busy = true
        Task { [weak self] in
            guard let self else { return }
            guard await Permissions.ensureScreenRecording() else {
                self.busy = false
                return
            }
            self.regionSelector.begin { [weak self] rect in
                guard let self else { return }
                guard let rect else {
                    self.busy = false
                    return
                }
                self.scrollCapture.begin(region: rect) { [weak self] image in
                    guard let self else { return }
                    self.busy = false
                    if let image {
                        self.openAnnotator(image, mode: .scroll)
                    }
                }
            }
        }
    }

    private func captureAndAnnotate(rect: CGRect, mode: CaptureMode) async {
        // Let the overlay disappear before capturing.
        try? await Task.sleep(nanoseconds: 80_000_000)
        do {
            let image = try await ScreenCapturer.capture(appKitRect: rect)
            openAnnotator(image, mode: mode)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Screenshot Failed"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        busy = false
    }

    private func openAnnotator(_ image: CGImage, mode: CaptureMode) {
        if mode.copiesToClipboard {
            Pasteboard.copy(image)
        }
        let controller = AnnotationWindowController(image: image)
        annotationWindow = controller
        controller.show()
    }

    private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController()
        }
        settingsWindow?.show()
        menuBar.refreshMenu()
    }
}

private enum CaptureMode {
    case region
    case scroll

    @MainActor
    var copiesToClipboard: Bool {
        switch self {
        case .region: AppSettings.shared.copyRegionToClipboard
        case .scroll: AppSettings.shared.copyScrollToClipboard
        }
    }
}
