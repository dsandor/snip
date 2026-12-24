import AppKit
import CoreGraphics
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case noDisplay
    case emptyRegion
    case captureFailed

    var errorDescription: String? {
        switch self {
        case .noDisplay: return "No display found for the selected region."
        case .emptyRegion: return "The selected region is empty."
        case .captureFailed: return "Failed to capture the screen."
        }
    }
}

enum ScreenCapturer {
    /// Capture an AppKit global rectangle (bottom-left origin) as a CGImage.
    static func capture(appKitRect: CGRect) async throws -> CGImage {
        let rect = ScreenGeometry.normalized(appKitRect).integral
        guard rect.width >= 1, rect.height >= 1 else { throw CaptureError.emptyRegion }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let quartzRect = ScreenGeometry.appKitToQuartz(rect)

        guard let display = content.displays.first(where: { $0.frame.intersects(quartzRect) })
                ?? content.displays.first else {
            throw CaptureError.noDisplay
        }

        let displayFrame = display.frame
        var local = quartzRect.intersection(displayFrame)
        guard local.width >= 1, local.height >= 1 else { throw CaptureError.emptyRegion }
        local.origin.x -= displayFrame.origin.x
        local.origin.y -= displayFrame.origin.y

        let ourPID = pid_t(ProcessInfo.processInfo.processIdentifier)
        let excluded = content.windows.filter { $0.owningApplication?.processID == ourPID }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)

        let scale = scaleFactor(for: display)
        let config = SCStreamConfiguration()
        config.sourceRect = local
        config.width = max(1, Int((local.width * scale).rounded()))
        config.height = max(1, Int((local.height * scale).rounded()))
        config.showsCursor = false
        config.scalesToFit = false
        config.captureResolution = .best
        config.pixelFormat = kCVPixelFormatType_32BGRA

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    private static func scaleFactor(for display: SCDisplay) -> CGFloat {
        let appKitFrame = ScreenGeometry.quartzToAppKit(display.frame)
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(appKitFrame) }) {
            return screen.backingScaleFactor
        }
        return NSScreen.main?.backingScaleFactor ?? 2
    }
}
