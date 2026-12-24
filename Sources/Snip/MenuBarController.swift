import AppKit

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    var onRegion: (() -> Void)?
    var onScroll: (() -> Void)?
    var onSettings: (() -> Void)?

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Snip")
            button.image?.isTemplate = true
            button.toolTip = "Snip"
        }
        let menu = buildMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func refreshMenu() {
        let menu = buildMenu()
        menu.delegate = self
        statusItem?.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let fresh = buildMenu()
        while let item = fresh.items.first {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let region = NSMenuItem(
            title: "Capture Region    \(AppSettings.shared.regionHotkey.displayString)",
            action: #selector(captureRegion),
            keyEquivalent: ""
        )
        region.target = self
        menu.addItem(region)

        let scroll = NSMenuItem(
            title: "Capture Scrolling Region    \(AppSettings.shared.scrollHotkey.displayString)",
            action: #selector(captureScroll),
            keyEquivalent: ""
        )
        scroll.target = self
        menu.addItem(scroll)

        menu.addItem(.separator())

        let regionClipboard = NSMenuItem(
            title: "Copy Region Capture to Clipboard",
            action: #selector(toggleRegionClipboard),
            keyEquivalent: ""
        )
        regionClipboard.target = self
        regionClipboard.state = AppSettings.shared.copyRegionToClipboard ? .on : .off
        menu.addItem(regionClipboard)

        let scrollClipboard = NSMenuItem(
            title: "Copy Scrolling Capture to Clipboard",
            action: #selector(toggleScrollClipboard),
            keyEquivalent: ""
        )
        scrollClipboard.target = self
        scrollClipboard.state = AppSettings.shared.copyScrollToClipboard ? .on : .off
        menu.addItem(scrollClipboard)

        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Snip", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    @objc private func captureRegion() { onRegion?() }
    @objc private func captureScroll() { onScroll?() }
    @objc private func toggleRegionClipboard() {
        AppSettings.shared.copyRegionToClipboard.toggle()
        refreshMenu()
    }
    @objc private func toggleScrollClipboard() {
        AppSettings.shared.copyScrollToClipboard.toggle()
        refreshMenu()
    }
    @objc private func openSettings() { onSettings?() }
    @objc private func quit() { NSApp.terminate(nil) }
}
