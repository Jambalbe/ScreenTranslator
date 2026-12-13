import CoreGraphics

struct ParagraphBackground {
    private let width: Int
    private let height: Int
    private let pixels: [UInt8]

    init?(image: CGImage) {
        let scale = min(1, 960 / CGFloat(max(image.width, image.height)))
        let width = max(1, Int(CGFloat(image.width) * scale))
        let height = max(1, Int(CGFloat(image.height) * scale))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return nil }
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    func separates(_ upper: CGRect, _ lower: CGRect, trailing: Bool) -> Bool {
        let edge = trailing ? max(upper.maxX, lower.maxX) : min(upper.minX, lower.minX)
        let direction: CGFloat = trailing ? 1 : -1
        let spacing = max(1 / CGFloat(width), min(upper.height, lower.height) * CGFloat(height) / CGFloat(width) * 0.19)
        let middleY = (upper.minY + lower.maxY) / 2
        return (1...3).filter { probe in
            let x = edge + direction * spacing * CGFloat(probe)
            guard x > 0, x < 1 else { return false }
            let above = colorOffset(x: x, y: upper.midY)
            let below = colorOffset(x: x, y: lower.midY)
            let between = colorOffset(x: x, y: middleY)
            return differs(above, below) || (differs(above, between) && differs(below, between))
        }.count >= 2
    }

    private func colorOffset(x: CGFloat, y: CGFloat) -> Int {
        let column = min(width - 1, max(0, Int(x * CGFloat(width))))
        let row = min(height - 1, max(0, Int((1 - y) * CGFloat(height))))
        return (row * width + column) * 4
    }

    private func differs(_ lhs: Int, _ rhs: Int) -> Bool {
        // Text gutters avoid most foreground pixels. Check each RGB channel for a visible color change.
        (0..<3).contains { abs(Int(pixels[lhs + $0]) - Int(pixels[rhs + $0])) >= 20 }
    }
}
