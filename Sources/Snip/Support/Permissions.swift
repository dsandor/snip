import AppKit
import CoreGraphics
import ScreenCaptureKit

@MainActor
enum Permissions {
    /// Probe ScreenCaptureKit directly. Preflight is unreliable for local builds
    /// and can report denied after Settings already shows the grant as on.
    static func canCaptureScreen() async -> Bool {
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    static func requestScreenRecording() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func ensureScreenRecording() async -> Bool {
        if await canCaptureScreen() {
            return true
        }
        _ = requestScreenRecording()
        if await canCaptureScreen() {
            return true
        }
        presentScreenRecordingAlert()
        return false
    }

    static func presentScreenRecordingAlert() {
        let alert = NSAlert()
        alert.messageText = "Screen Recording Permission Needed"
        alert.informativeText = "Snip needs Screen Recording access to capture screenshots. Enable Snip in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen Snip."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
