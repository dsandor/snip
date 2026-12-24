import AppKit
import CoreGraphics

enum ScreenGeometry {
    /// Primary screen is the one whose AppKit origin is zero.
    static var primaryScreen: NSScreen {
        NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// AppKit global rect (bottom-left origin) to Quartz global rect (top-left origin).
    static func appKitToQuartz(_ rect: CGRect) -> CGRect {
        let height = primaryScreen.frame.height
        return CGRect(
            x: rect.origin.x,
            y: height - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    /// Quartz global rect to AppKit global rect.
    static func quartzToAppKit(_ rect: CGRect) -> CGRect {
        let height = primaryScreen.frame.height
        return CGRect(
            x: rect.origin.x,
            y: height - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    static func screen(containingAppKit rect: CGRect) -> NSScreen? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return NSScreen.screens.first { $0.frame.contains(center) }
            ?? NSScreen.screens.max { a, b in
                a.frame.intersection(rect).area < b.frame.intersection(rect).area
            }
    }

    static func normalized(_ rect: CGRect) -> CGRect {
        CGRect(
            x: min(rect.origin.x, rect.origin.x + rect.size.width),
            y: min(rect.origin.y, rect.origin.y + rect.size.height),
            width: abs(rect.size.width),
            height: abs(rect.size.height)
        )
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
