import AppKit
import Foundation

if CommandLine.arguments.contains("--self-test") {
    let ok = MainActor.assumeIsolated { SelfTest.run() }
    exit(ok ? 0 : 1)
}

if CommandLine.arguments.contains("--capture-smoke") {
    let ok = CaptureSmoke.run()
    exit(ok ? 0 : 1)
}

if CommandLine.arguments.contains("--editor-smoke") {
    MainActor.assumeIsolated {
        EditorSmoke.run()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
