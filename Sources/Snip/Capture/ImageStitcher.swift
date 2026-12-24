import CoreGraphics
import Foundation

enum ImageStitcher {
    struct Bitmap {
        var width: Int
        var height: Int
        var bytesPerRow: Int
        var data: [UInt8]
    }

    static func bitmap(from image: CGImage) -> Bitmap? {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var data = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return nil }
        return Bitmap(width: width, height: height, bytesPerRow: bytesPerRow, data: data)
    }

    static func image(from bitmap: Bitmap) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        return bitmap.data.withUnsafeBytes { raw -> CGImage? in
            guard let ctx = CGContext(
                data: UnsafeMutableRawPointer(mutating: raw.baseAddress),
                width: bitmap.width,
                height: bitmap.height,
                bitsPerComponent: 8,
                bytesPerRow: bitmap.bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            return ctx.makeImage()
        }
    }

    /// Stitch vertically scrolled frames into one tall image.
    static func stitch(_ frames: [CGImage]) -> CGImage? {
        guard let first = frames.first else { return nil }
        guard frames.count > 1 else { return first }

        let bitmaps = frames.compactMap(bitmap(from:))
        guard bitmaps.count >= 2, var canvas = bitmaps.first else { return first }

        var previous = canvas
        var footerHeight = 0
        var canvasHasFooter = true

        for next in bitmaps.dropFirst() {
            if next.width != previous.width || next.height != previous.height {
                continue
            }
            if imagesAreSimilar(previous, next) {
                continue
            }

            let header = stickyHeaderHeight(previous, next)
            let footer = stickyFooterHeight(previous, next)
            footerHeight = max(footerHeight, footer)

            if let delta = bestScrollDelta(previous: previous, next: next, header: header, footer: footer, downward: true) {
                if delta <= 2 {
                    previous = next
                    continue
                }
                if canvasHasFooter {
                    canvas = stripFooter(canvas, footer: footerHeight)
                    canvasHasFooter = false
                } else if footer > 0, bottomMatchesFooter(canvas, next, footer: footer) {
                    canvas = stripFooter(canvas, footer: footer)
                }
                canvas = appendContent(canvas, next, delta: delta, footer: footer)
                previous = next
                continue
            }

            if let delta = bestScrollDelta(previous: previous, next: next, header: header, footer: footer, downward: false) {
                if delta <= 2 {
                    previous = next
                    continue
                }
                if canvasHasFooter {
                    canvas = stripFooter(canvas, footer: footerHeight)
                    canvasHasFooter = false
                } else if footer > 0, bottomMatchesFooter(canvas, next, footer: footer) {
                    canvas = stripFooter(canvas, footer: footer)
                }
                canvas = prependContent(canvas, next, delta: delta, header: header, footer: footer)
                previous = next
                continue
            }

            // No reliable overlap. Skip the frame rather than duplicating a whole viewport.
            previous = next
        }

        if footerHeight > 0, let last = bitmaps.last, !bottomMatchesFooter(canvas, last, footer: footerHeight) {
            canvas = appendFooter(canvas, last, footer: footerHeight)
        }

        canvas = trimDuplicatedTail(canvas)
        return image(from: canvas)
    }

    static func bestVerticalOffset(previous: Bitmap, next: Bitmap, stickyHeader: Int) -> Int? {
        bestScrollDelta(previous: previous, next: next, header: stickyHeader, footer: 0, downward: true)
    }

    static func stickyHeaderHeight(_ a: Bitmap, _ b: Bitmap) -> Int {
        stickyEdgeHeight(a, b, fromTop: true)
    }

    static func stickyFooterHeight(_ a: Bitmap, _ b: Bitmap) -> Int {
        stickyEdgeHeight(a, b, fromTop: false)
    }

    static func imagesAreSimilar(_ a: Bitmap, _ b: Bitmap) -> Bool {
        guard a.width == b.width, a.height == b.height else { return false }
        let step = max(1, a.height / 40)
        var total = 0.0
        var count = 0
        var row = 0
        while row < a.height {
            total += rowDifference(a, row, b, row)
            count += 1
            row += step
        }
        return (total / Double(max(count, 1))) < 2.5
    }

    private static func bestScrollDelta(
        previous: Bitmap,
        next: Bitmap,
        header: Int,
        footer: Int,
        downward: Bool
    ) -> Int? {
        let height = min(previous.height, next.height)
        let contentTop = min(header, height / 3)
        let contentBottom = max(contentTop + 16, height - min(footer, height / 3))
        let contentHeight = contentBottom - contentTop
        guard contentHeight > 24 else { return nil }

        let minOverlap = max(24, contentHeight / 8)
        let maxDelta = contentHeight - minOverlap
        guard maxDelta >= 1 else { return nil }

        let previousPrints = fingerprints(previous, from: contentTop, to: contentBottom)
        let nextPrints = fingerprints(next, from: contentTop, to: contentBottom)

        var bestDelta = 1
        var bestScore = -1
        var secondScore = -1

        for delta in 1...maxDelta {
            let score: Int
            if downward {
                score = fingerprintOverlap(previousPrints, nextPrints, delta: delta)
            } else {
                score = fingerprintOverlap(nextPrints, previousPrints, delta: delta)
            }
            if score > bestScore {
                secondScore = bestScore
                bestScore = score
                bestDelta = delta
            } else if score > secondScore {
                secondScore = score
            }
        }

        let overlap = contentHeight - bestDelta
        guard overlap > 0, bestScore >= max(12, overlap / 3) else { return nil }
        if secondScore >= 0, bestScore < secondScore + max(4, overlap / 12), bestScore < overlap * 3 / 4 {
            return nil
        }

        let pixelScore: Double
        if downward {
            pixelScore = contentMismatch(
                previous: previous,
                next: next,
                delta: bestDelta,
                header: contentTop,
                footerStart: contentBottom
            )
        } else {
            pixelScore = contentMismatch(
                previous: next,
                next: previous,
                delta: bestDelta,
                header: contentTop,
                footerStart: contentBottom
            )
        }
        if pixelScore > 22 {
            return nil
        }
        return bestDelta
    }

    private static func fingerprintOverlap(_ previous: [UInt64], _ next: [UInt64], delta: Int) -> Int {
        let overlap = previous.count - delta
        guard overlap > 0, next.count >= overlap else { return 0 }
        var matches = 0
        for i in 0..<overlap {
            if previous[i + delta] == next[i] {
                matches += 1
            }
        }
        return matches
    }

    private static func fingerprints(_ bitmap: Bitmap, from: Int, to: Int) -> [UInt64] {
        var prints: [UInt64] = []
        prints.reserveCapacity(max(0, to - from))
        let left = bitmap.width / 12
        let right = bitmap.width - max(8, bitmap.width / 18)
        for row in from..<to {
            var hash: UInt64 = 1469598103934665603
            let rowStart = row * bitmap.bytesPerRow
            var x = left
            while x < right {
                let i = rowStart + x * 4
                hash ^= UInt64(bitmap.data[i] >> 3)
                hash = hash &* 1099511628211
                hash ^= UInt64(bitmap.data[i + 1] >> 3)
                hash = hash &* 1099511628211
                hash ^= UInt64(bitmap.data[i + 2] >> 3)
                hash = hash &* 1099511628211
                x += 3
            }
            prints.append(hash)
        }
        return prints
    }

    private static func contentMismatch(
        previous: Bitmap,
        next: Bitmap,
        delta: Int,
        header: Int,
        footerStart: Int
    ) -> Double {
        let overlap = (footerStart - header) - delta
        guard overlap > 8 else { return .greatestFiniteMagnitude }
        let samples = min(64, overlap)
        let step = max(1, overlap / samples)
        var total = 0.0
        var count = 0
        var row = 0
        while row < overlap {
            total += rowDifference(previous, header + delta + row, next, header + row)
            count += 1
            row += step
        }
        return total / Double(max(count, 1))
    }

    private static func stickyEdgeHeight(_ a: Bitmap, _ b: Bitmap, fromTop: Bool) -> Int {
        let maxEdge = min(a.height, b.height) / 3
        var matched = 0
        while matched < maxEdge {
            let rowA = fromTop ? matched : a.height - 1 - matched
            let rowB = fromTop ? matched : b.height - 1 - matched
            if rowDifference(a, rowA, b, rowB) > 6 {
                break
            }
            matched += 1
        }
        return matched >= 8 ? matched : 0
    }

    /// Mean absolute difference on sampled pixels, ignoring a thin scrollbar gutter.
    private static func rowDifference(_ a: Bitmap, _ rowA: Int, _ b: Bitmap, _ rowB: Int) -> Double {
        guard rowA >= 0, rowB >= 0, rowA < a.height, rowB < b.height else { return 255 }
        let width = min(a.width, b.width)
        let left = width / 12
        let right = width - max(8, width / 18)
        let step = max(1, (right - left) / 64)
        var total = 0
        var count = 0
        var x = left
        let aRow = rowA * a.bytesPerRow
        let bRow = rowB * b.bytesPerRow
        while x < right {
            let ai = aRow + x * 4
            let bi = bRow + x * 4
            total += abs(Int(a.data[ai]) - Int(b.data[bi]))
            total += abs(Int(a.data[ai + 1]) - Int(b.data[bi + 1]))
            total += abs(Int(a.data[ai + 2]) - Int(b.data[bi + 2]))
            count += 3
            x += step
        }
        return Double(total) / Double(max(count, 1))
    }

    private static func bottomMatchesFooter(_ canvas: Bitmap, _ frame: Bitmap, footer: Int) -> Bool {
        guard footer > 0, canvas.height >= footer, frame.height >= footer else { return false }
        var total = 0.0
        for i in 0..<footer {
            total += rowDifference(canvas, canvas.height - footer + i, frame, frame.height - footer + i)
        }
        return (total / Double(footer)) < 6
    }

    /// Drop a repeated trailing band, such as the last line being appended twice.
    private static func trimDuplicatedTail(_ canvas: Bitmap) -> Bitmap {
        let maxBand = min(80, canvas.height / 4)
        guard maxBand >= 12 else { return canvas }
        var bestBand = 0
        for band in 12...maxBand {
            var total = 0.0
            for i in 0..<band {
                total += rowDifference(canvas, canvas.height - band + i, canvas, canvas.height - 2 * band + i)
            }
            if (total / Double(band)) < 3.5 {
                bestBand = band
            }
        }
        guard bestBand > 0 else { return canvas }
        return stripFooter(canvas, footer: bestBand)
    }

    private static func stripFooter(_ canvas: Bitmap, footer: Int) -> Bitmap {
        guard footer > 0, canvas.height > footer else { return canvas }
        var out = canvas
        out.height -= footer
        out.data.removeLast(footer * canvas.bytesPerRow)
        return out
    }

    private static func appendContent(_ canvas: Bitmap, _ next: Bitmap, delta: Int, footer: Int) -> Bitmap {
        let contentEnd = next.height - max(0, footer)
        let start = max(0, contentEnd - delta)
        return appendRows(canvas, next, from: start, to: contentEnd)
    }

    private static func prependContent(_ canvas: Bitmap, _ next: Bitmap, delta: Int, header: Int, footer: Int) -> Bitmap {
        let start = max(0, header)
        let end = min(next.height - max(0, footer), start + delta)
        guard end > start else { return canvas }
        var out = canvas
        let addRows = end - start
        out.height += addRows
        var data = [UInt8]()
        data.reserveCapacity(out.height * out.bytesPerRow)
        let headerBytes = min(header, canvas.height) * canvas.bytesPerRow
        data.append(contentsOf: canvas.data[0..<headerBytes])
        data.append(contentsOf: next.data[(start * next.bytesPerRow)..<(end * next.bytesPerRow)])
        data.append(contentsOf: canvas.data[headerBytes...])
        out.data = data
        return out
    }

    private static func appendFooter(_ canvas: Bitmap, _ last: Bitmap, footer: Int) -> Bitmap {
        let start = max(0, last.height - footer)
        return appendRows(canvas, last, from: start, to: last.height)
    }

    private static func appendRows(_ canvas: Bitmap, _ next: Bitmap, from: Int, to: Int) -> Bitmap {
        let start = max(0, min(from, next.height))
        let end = max(start, min(to, next.height))
        let addRows = end - start
        guard addRows > 0 else { return canvas }
        var out = canvas
        out.height += addRows
        out.data.reserveCapacity(out.height * out.bytesPerRow)
        out.data.append(contentsOf: next.data[(start * next.bytesPerRow)..<(end * next.bytesPerRow)])
        return out
    }
}
