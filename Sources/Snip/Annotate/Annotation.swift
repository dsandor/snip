import AppKit
import CoreGraphics

enum AnnotationTool: Int, CaseIterable {
    case highlight
    case rectangle
    case ellipse
    case arrow

    var title: String {
        switch self {
        case .highlight: return "Highlight"
        case .rectangle: return "Box"
        case .ellipse: return "Circle"
        case .arrow: return "Arrow"
        }
    }

    var symbolName: String {
        switch self {
        case .highlight: return "highlighter"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .arrow: return "arrow.up.right"
        }
    }
}

struct Annotation {
    var tool: AnnotationTool
    var start: CGPoint
    var end: CGPoint
    var color: NSColor
    var lineWidth: CGFloat

    var rect: CGRect {
        ScreenGeometry.normalized(CGRect(
            x: start.x,
            y: start.y,
            width: end.x - start.x,
            height: end.y - start.y
        ))
    }

    func draw(in context: CGContext, imageHeight: CGFloat) {
        context.saveGState()
        defer { context.restoreGState() }

        let cgColor = color.cgColor
        context.setStrokeColor(cgColor)
        context.setFillColor(cgColor)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch tool {
        case .highlight:
            context.setFillColor(color.withAlphaComponent(0.35).cgColor)
            context.fill(flipped(rect, imageHeight: imageHeight))
        case .rectangle:
            context.stroke(flipped(rect, imageHeight: imageHeight))
        case .ellipse:
            context.strokeEllipse(in: flipped(rect, imageHeight: imageHeight))
        case .arrow:
            drawArrow(in: context, imageHeight: imageHeight)
        }
    }

    func drawPreview(in view: NSView) {
        let path: NSBezierPath
        switch tool {
        case .highlight:
            color.withAlphaComponent(0.35).setFill()
            rect.fill()
            return
        case .rectangle:
            path = NSBezierPath(rect: rect)
        case .ellipse:
            path = NSBezierPath(ovalIn: rect)
        case .arrow:
            drawArrowPreview()
            return
        }
        color.setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }

    private func drawArrow(in context: CGContext, imageHeight: CGFloat) {
        let s = CGPoint(x: start.x, y: imageHeight - start.y)
        let e = CGPoint(x: end.x, y: imageHeight - end.y)
        context.move(to: s)
        context.addLine(to: e)
        context.strokePath()

        let angle = atan2(e.y - s.y, e.x - s.x)
        let head: CGFloat = max(12, lineWidth * 4)
        let a1 = angle + .pi * 0.82
        let a2 = angle - .pi * 0.82
        context.move(to: e)
        context.addLine(to: CGPoint(x: e.x + cos(a1) * head, y: e.y + sin(a1) * head))
        context.addLine(to: CGPoint(x: e.x + cos(a2) * head, y: e.y + sin(a2) * head))
        context.closePath()
        context.fillPath()
    }

    private func drawArrowPreview() {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        color.setStroke()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.stroke()

        let angle = atan2(end.y - start.y, end.x - start.x)
        let head: CGFloat = max(12, lineWidth * 4)
        let a1 = angle + .pi * 0.82
        let a2 = angle - .pi * 0.82
        let headPath = NSBezierPath()
        headPath.move(to: end)
        headPath.line(to: CGPoint(x: end.x + cos(a1) * head, y: end.y + sin(a1) * head))
        headPath.line(to: CGPoint(x: end.x + cos(a2) * head, y: end.y + sin(a2) * head))
        headPath.close()
        color.setFill()
        headPath.fill()
    }

    private func flipped(_ rect: CGRect, imageHeight: CGFloat) -> CGRect {
        CGRect(x: rect.origin.x, y: imageHeight - rect.origin.y - rect.height, width: rect.width, height: rect.height)
    }
}

enum AnnotationRenderer {
    static func render(image: CGImage, annotations: [Annotation]) -> CGImage? {
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for annotation in annotations {
            annotation.draw(in: ctx, imageHeight: CGFloat(height))
        }
        return ctx.makeImage()
    }
}
