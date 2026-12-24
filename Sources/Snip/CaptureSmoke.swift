import AppKit
import CoreGraphics
import Foundation

enum CaptureSmoke {
    static func run() -> Bool {
        final class Result: @unchecked Sendable {
            var image: CGImage?
            var error: String?
        }

        let result = Result()
        let semaphore = DispatchSemaphore(value: 0)
        let screen = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.screens[0]
        let rect = CGRect(x: screen.frame.midX - 80, y: screen.frame.midY - 50, width: 160, height: 100)

        Task.detached {
            do {
                result.image = try await ScreenCapturer.capture(appKitRect: rect)
            } catch {
                result.error = error.localizedDescription
            }
            semaphore.signal()
        }

        let timeout = Date().addingTimeInterval(8)
        while semaphore.wait(timeout: .now()) == .timedOut {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
            if Date() > timeout {
                fputs("capture-smoke: timed out\n", stderr)
                return false
            }
        }

        if let error = result.error {
            fputs("capture-smoke: \(error)\n", stderr)
            return false
        }
        guard let captured = result.image else {
            fputs("capture-smoke: no image\n", stderr)
            return false
        }
        guard captured.width >= 160, captured.height >= 100 else {
            fputs("capture-smoke: unexpected size \(captured.width)x\(captured.height)\n", stderr)
            return false
        }

        let url = URL(fileURLWithPath: "/tmp/snip-capture-smoke.png")
        let rep = NSBitmapImageRep(cgImage: captured)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            fputs("capture-smoke: png encode failed\n", stderr)
            return false
        }
        do {
            try data.write(to: url)
        } catch {
            fputs("capture-smoke: write failed \(error)\n", stderr)
            return false
        }
        print("capture-smoke passed \(captured.width)x\(captured.height) -> \(url.path)")
        return true
    }
}
