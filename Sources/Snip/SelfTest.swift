import AppKit
import CoreGraphics
import Foundation

enum SelfTest {
    @MainActor
    static func run() -> Bool {
        guard testStitcher() else {
            fputs("self-test failed: stitcher\n", stderr)
            return false
        }
        guard testAnnotationRender() else {
            fputs("self-test failed: annotation render\n", stderr)
            return false
        }
        guard testCanvasOrientation() else {
            fputs("self-test failed: canvas orientation\n", stderr)
            return false
        }
        guard testPasteboardCopy() else {
            fputs("self-test failed: pasteboard copy\n", stderr)
            return false
        }
        guard testSettingsClipboardToggles() else {
            fputs("self-test failed: settings clipboard toggles\n", stderr)
            return false
        }
        print("self-test passed")
        return true
    }

    private static func testStitcher() -> Bool {
        guard let frame1 = makeScrollFrame(offset: 0),
              let frame2 = makeScrollFrame(offset: 40),
              let frame3 = makeScrollFrame(offset: 80),
              let up2 = makeScrollFrame(offset: 40),
              let up1 = makeScrollFrame(offset: 0) else {
            return false
        }
        guard let stitched = ImageStitcher.stitch([frame1, frame2, frame3]) else {
            return false
        }
        // Original viewport is 120px tall, scrolled 80px total, so stitched height should be ~200.
        let expected = 200
        let delta = abs(stitched.height - expected)
        if delta > 4 {
            fputs("stitched height \(stitched.height), expected ~\(expected)\n", stderr)
            return false
        }
        if stitched.width != frame1.width {
            fputs("stitched width mismatch\n", stderr)
            return false
        }
        guard let top = ImageStitcher.bitmap(from: frame1),
              let bottom = ImageStitcher.bitmap(from: frame3),
              let joined = ImageStitcher.bitmap(from: stitched) else {
            return false
        }
        if joined.data[0] != top.data[0] || joined.data[1] != top.data[1] {
            fputs("stitched top pixel mismatch\n", stderr)
            return false
        }
        let joinedLast = (joined.height - 1) * joined.bytesPerRow
        let bottomLast = (bottom.height - 1) * bottom.bytesPerRow
        if joined.data[joinedLast] != bottom.data[bottomLast] {
            fputs("stitched bottom pixel mismatch\n", stderr)
            return false
        }
        guard let up = ImageStitcher.stitch([frame3, up2, up1]) else {
            fputs("upward stitch failed\n", stderr)
            return false
        }
        if abs(up.height - 200) > 4 {
            fputs("upward stitched height \(up.height), expected ~200\n", stderr)
            return false
        }
        guard testStickyChromeStitch() else {
            fputs("self-test failed: sticky chrome stitch\n", stderr)
            return false
        }
        return true
    }

    private static func testStickyChromeStitch() -> Bool {
        guard let frame1 = makeChromeFrame(offset: 0),
              let frame2 = makeChromeFrame(offset: 36),
              let frame3 = makeChromeFrame(offset: 72) else {
            return false
        }
        guard let stitched = ImageStitcher.stitch([frame1, frame2, frame3]) else {
            return false
        }
        // Viewport 160, header 16, footer 20, content scroll 72. Height should stay near 160+72.
        if abs(stitched.height - 232) > 8 {
            fputs("chrome stitched height \(stitched.height), expected ~232\n", stderr)
            return false
        }
        guard let bitmap = ImageStitcher.bitmap(from: stitched) else { return false }
        // Footer color should appear only at the bottom, not in the middle.
        let mid = sample(bitmap, x: 8, y: bitmap.height / 2)
        let bottom = sample(bitmap, x: 8, y: bitmap.height - 4)
        if mid.g > 180 {
            fputs("footer leaked into the middle of the stitch\n", stderr)
            return false
        }
        if bottom.g < 180 {
            fputs("stitched image missing footer\n", stderr)
            return false
        }
        guard testDarkChatStitch() else {
            fputs("self-test failed: dark chat stitch\n", stderr)
            return false
        }
        guard testEndOfScrollDoesNotDuplicateLastLine() else {
            fputs("self-test failed: duplicated last line\n", stderr)
            return false
        }
        return true
    }

    private static func testEndOfScrollDoesNotDuplicateLastLine() -> Bool {
        // Scroll a 400px page through a 160px viewport, then hold at the end.
        // The hold frame changes a mid-viewport marker so it is not dropped as a duplicate,
        // while the last line stays put. That late sticky footer must not be appended again.
        let offsets = [0, 40, 80, 120, 160, 200, 240]
        var frames: [CGImage] = []
        for offset in offsets {
            guard let frame = makeEndingChatFrame(offset: offset, nonce: 0) else { return false }
            frames.append(frame)
        }
        guard let hold = makeEndingChatFrame(offset: 240, nonce: 1) else { return false }
        frames.append(hold)

        guard let first = ImageStitcher.bitmap(from: frames[0]),
              let held = ImageStitcher.bitmap(from: hold) else {
            return false
        }
        if ImageStitcher.imagesAreSimilar(first, held) {
            fputs("end-of-scroll hold frame was too similar to the first frame\n", stderr)
            return false
        }
        guard let previous = ImageStitcher.bitmap(from: frames[frames.count - 2]) else { return false }
        if ImageStitcher.imagesAreSimilar(previous, held) {
            fputs("end-of-scroll hold frame would be dropped as a duplicate\n", stderr)
            return false
        }

        guard let stitched = ImageStitcher.stitch(frames),
              let bitmap = ImageStitcher.bitmap(from: stitched) else {
            return false
        }
        if abs(stitched.height - 400) > 8 {
            fputs("end-of-scroll stitched height \(stitched.height), expected ~400\n", stderr)
            return false
        }
        var greenRows = 0
        for y in 0..<bitmap.height {
            let sample = sample(bitmap, x: 20, y: y)
            if sample.g > 180 && sample.r < 80 {
                greenRows += 1
            }
        }
        if greenRows < 8 || greenRows > 16 {
            fputs("last line green rows \(greenRows), expected one band\n", stderr)
            return false
        }
        return true
    }

    private static func testDarkChatStitch() -> Bool {
        guard let frame1 = makeDarkChatFrame(offset: 0),
              let frame2 = makeDarkChatFrame(offset: 48),
              let frame3 = makeDarkChatFrame(offset: 96) else {
            return false
        }
        guard let stitched = ImageStitcher.stitch([frame1, frame2, frame3]) else {
            return false
        }
        if abs(stitched.height - 256) > 8 {
            fputs("dark chat stitched height \(stitched.height), expected ~256\n", stderr)
            return false
        }
        return true
    }

    @MainActor
    private static func testCanvasOrientation() -> Bool {
        // Top half red, bottom half blue. A correct preview keeps red at the top.
        let width = 40
        let height = 40
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if y < height / 2 {
                    data[i] = 220
                    data[i + 3] = 255
                } else {
                    data[i + 2] = 220
                    data[i + 3] = 255
                }
            }
        }
        guard let cgImage = image(width: width, height: height, data: data) else { return false }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        let canvas = AnnotationCanvasView(image: nsImage, pixelSize: CGSize(width: width, height: height))
        canvas.cgImage = cgImage
        canvas.frame = NSRect(x: 0, y: 0, width: 72, height: 72)
        guard let rep = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds) else { return false }
        canvas.cacheDisplay(in: canvas.bounds, to: rep)
        guard let preview = rep.cgImage else { return false }
        let url = URL(fileURLWithPath: "/tmp/snip-canvas-orientation.png")
        if let png = NSBitmapImageRep(cgImage: preview).representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }

        guard let bitmap = ImageStitcher.bitmap(from: preview) else { return false }
        let top = sample(bitmap, x: bitmap.width / 2, y: bitmap.height / 3)
        let bottom = sample(bitmap, x: bitmap.width / 2, y: (bitmap.height * 2) / 3)
        if top.r < 120 || top.b > 80 {
            fputs("canvas top sample \(top) expected red\n", stderr)
            return false
        }
        if bottom.b < 120 || bottom.r > 80 {
            fputs("canvas bottom sample \(bottom) expected blue\n", stderr)
            return false
        }
        return true
    }

    private static func sample(_ bitmap: ImageStitcher.Bitmap, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        let i = y * bitmap.bytesPerRow + x * 4
        return (Int(bitmap.data[i]), Int(bitmap.data[i + 1]), Int(bitmap.data[i + 2]))
    }

    @MainActor
    private static func testSettingsClipboardToggles() -> Bool {
        let settings = SettingsWindowController()
        settings.show()
        guard let window = settings.window, let view = window.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = URL(fileURLWithPath: "/tmp/snip-settings-smoke.png")
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
        window.orderOut(nil)

        let labels = view.subviews.compactMap { ($0 as? NSButton)?.title }
        let needed = [
            "Copy region capture to clipboard",
            "Copy scrolling capture to clipboard",
            "Copy screenshot to clipboard when saving"
        ]
        for title in needed where !labels.contains(title) {
            fputs("settings missing checkbox \(title)\n", stderr)
            return false
        }
        return true
    }

    @MainActor
    private static func testPasteboardCopy() -> Bool {
        let pasteboard = NSPasteboard.general
        let savedItems: [NSPasteboardItem] = (pasteboard.pasteboardItems ?? []).compactMap { item in
            let copy = NSPasteboardItem()
            var wrote = false
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                    wrote = true
                }
            }
            return wrote ? copy : nil
        }
        defer {
            pasteboard.clearContents()
            if !savedItems.isEmpty {
                pasteboard.writeObjects(savedItems)
            }
        }

        guard let image = makeSolid(width: 24, height: 16, color: (30, 140, 220)) else { return false }
        Pasteboard.copy(image)
        guard pasteboard.data(forType: .png) != nil || pasteboard.data(forType: .tiff) != nil else {
            fputs("pasteboard did not receive the screenshot\n", stderr)
            return false
        }
        guard let objects = pasteboard.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
              let restored = objects.first,
              restored.size.width >= 24,
              restored.size.height >= 16 else {
            fputs("pasteboard image could not be read back\n", stderr)
            return false
        }
        return true
    }

    private static func testAnnotationRender() -> Bool {
        guard let base = makeSolid(width: 80, height: 60, color: (20, 20, 20)) else { return false }
        let annotations = [
            Annotation(tool: .rectangle, start: CGPoint(x: 8, y: 8), end: CGPoint(x: 40, y: 30), color: .red, lineWidth: 2),
            Annotation(tool: .ellipse, start: CGPoint(x: 20, y: 20), end: CGPoint(x: 50, y: 50), color: .green, lineWidth: 2),
            Annotation(tool: .arrow, start: CGPoint(x: 10, y: 50), end: CGPoint(x: 70, y: 10), color: .blue, lineWidth: 2),
            Annotation(tool: .highlight, start: CGPoint(x: 4, y: 4), end: CGPoint(x: 30, y: 16), color: .yellow, lineWidth: 2)
        ]
        guard let rendered = AnnotationRenderer.render(image: base, annotations: annotations) else {
            return false
        }
        let url = URL(fileURLWithPath: "/tmp/snip-annotate-smoke.png")
        let rep = NSBitmapImageRep(cgImage: rendered)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        try? data.write(to: url)
        return rendered.width == 80 && rendered.height == 60
    }

    /// Scrolling page with a unique green last line. Offset 240 puts that line at the bottom.
    private static func makeEndingChatFrame(offset: Int, nonce: Int = 0) -> CGImage? {
        let width = 180
        let height = 160
        let pageHeight = 400
        let lastLineTop = 384
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let pageY = min(pageHeight - 1, y + offset)
            for x in 0..<width {
                let i = (y * width + x) * 4
                if pageY >= lastLineTop && pageY < lastLineTop + 12 {
                    data[i] = 20
                    data[i + 1] = 210
                    data[i + 2] = 40
                    data[i + 3] = 255
                } else {
                    data[i] = UInt8((pageY * 9) % 251)
                    data[i + 1] = UInt8((x * 5) % 255)
                    data[i + 2] = UInt8((pageY * 11 + x) % 255)
                    data[i + 3] = 255
                }
                // Mid-viewport marker so a hold frame is kept, without moving the last line.
                if nonce > 0 && y >= 70 && y < 86 && x >= 40 && x < 140 {
                    data[i] = 240
                    data[i + 1] = 40
                    data[i + 2] = 40
                    data[i + 3] = 255
                }
            }
        }
        return image(width: width, height: height, data: data)
    }

    /// Dark chat viewport with repeating message bands and a sticky composer.
    private static func makeDarkChatFrame(offset: Int) -> CGImage? {
        let width = 180
        let height = 160
        let footer = 18
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if y >= height - footer {
                    data[i] = 48
                    data[i + 1] = 48
                    data[i + 2] = 52
                    data[i + 3] = 255
                } else {
                    let pageY = y + offset
                    let inText = (pageY % 28) < 10 && x > 16 && x < 150
                    let shade: UInt8 = inText ? UInt8(170 + (pageY % 40)) : 22
                    data[i] = shade
                    data[i + 1] = shade
                    data[i + 2] = inText ? UInt8(180 + (pageY % 30)) : 24
                    data[i + 3] = 255
                }
            }
        }
        return image(width: width, height: height, data: data)
    }

    /// Chat-like frame with a sticky header, scrolling body, and sticky footer.
    private static func makeChromeFrame(offset: Int) -> CGImage? {
        let width = 160
        let height = 160
        let header = 16
        let footer = 20
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if y < header {
                    data[i] = 40
                    data[i + 1] = 40
                    data[i + 2] = 200
                    data[i + 3] = 255
                } else if y >= height - footer {
                    data[i] = 30
                    data[i + 1] = 210
                    data[i + 2] = 40
                    data[i + 3] = 255
                } else {
                    let pageY = y - header + offset
                    data[i] = UInt8((pageY * 9) % 251)
                    data[i + 1] = UInt8((x * 5) % 255)
                    data[i + 2] = UInt8((pageY * 11 + x) % 255)
                    data[i + 3] = 255
                }
            }
        }
        return image(width: width, height: height, data: data)
    }

    /// Synthetic page: unique horizontal bands so overlap matching is unambiguous.
    private static func makeScrollFrame(offset: Int) -> CGImage? {
        let width = 160
        let height = 120
        let pageHeight = 280
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let pageY = min(pageHeight - 1, y + offset)
            let band = UInt8((pageY * 7) % 251)
            for x in 0..<width {
                let i = (y * width + x) * 4
                data[i] = band
                data[i + 1] = UInt8((x * 3) % 255)
                data[i + 2] = UInt8((pageY * 13 + x) % 255)
                data[i + 3] = 255
            }
        }
        return image(width: width, height: height, data: data)
    }

    private static func makeSolid(width: Int, height: Int, color: (UInt8, UInt8, UInt8)) -> CGImage? {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: data.count, by: 4) {
            data[i] = color.0
            data[i + 1] = color.1
            data[i + 2] = color.2
            data[i + 3] = 255
        }
        return image(width: width, height: height, data: data)
    }

    private static func image(width: Int, height: Int, data: [UInt8]) -> CGImage? {
        var pixels = data
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        return pixels.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            return ctx.makeImage()
        }
    }
}
