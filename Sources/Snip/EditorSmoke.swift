import AppKit

@MainActor
enum EditorSmoke {
    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let image = makeSampleImage()
        let controller = AnnotationWindowController(image: image)
        controller.show()
        app.run()
    }

    private static func makeSampleImage() -> CGImage {
        let width = 900
        let height = 520
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(CGColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.86, green: 0.22, blue: 0.22, alpha: 1))
        ctx.fill(CGRect(x: 0, y: height - 80, width: width, height: 80))
        ctx.setFillColor(CGColor(red: 0.18, green: 0.48, blue: 0.86, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: 80))

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let title = "TOP of screenshot"
        title.draw(at: CGPoint(x: 36, y: height - 54), withAttributes: [
            .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
            .foregroundColor: NSColor.white
        ])
        let bottom = "BOTTOM of screenshot"
        bottom.draw(at: CGPoint(x: 36, y: 28), withAttributes: [
            .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
            .foregroundColor: NSColor.white
        ])
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()!
    }
}
