import AppKit

enum Pasteboard {
    static func copy(_ image: CGImage) {
        let nsImage = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([nsImage])
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            NSPasteboard.general.setData(png, forType: .png)
        }
    }
}
