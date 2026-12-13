import CoreGraphics
import Foundation

@main
struct ParagraphGroupingSmoke {
    static func main() {
        let first = ParagraphGrouper.Line(text: "请问今天还有", bounds: CGRect(x: 0.1, y: 0.8, width: 0.3, height: 0.025))
        let second = ParagraphGrouper.Line(text: "蓝色背包吗？", bounds: CGRect(x: 0.1, y: 0.762, width: 0.25, height: 0.025))
        let neighbor = ParagraphGrouper.Line(text: "另一个消息", bounds: CGRect(x: 0.1, y: 0.71, width: 0.28, height: 0.025))
        let column = ParagraphGrouper.Line(text: "单独一列", bounds: CGRect(x: 0.61, y: 0.8, width: 0.21, height: 0.025))
        let grouped = ParagraphGrouper.group([second, neighbor, column, first], imageAspectRatio: 0.6)
        precondition(grouped == [[3, 0], [2], [1]], "Only visually continuous lines should form a paragraph.")

        let timestamp = ParagraphGrouper.Line(text: "12:45", bounds: second.bounds)
        precondition(ParagraphGrouper.group([first, timestamp], imageAspectRatio: 0.6) == [[0], [1]])

        let nextBullet = ParagraphGrouper.Line(text: "2. A new item", bounds: second.bounds)
        precondition(ParagraphGrouper.group([first, nextBullet], imageAspectRatio: 0.6) == [[0], [1]])

        let context = CGContext(
            data: nil, width: 240, height: 400, bitsPerComponent: 8, bytesPerRow: 240 * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 240, height: 400))
        context.setFillColor(CGColor(gray: 0.85, alpha: 1))
        context.fill(CGRect(x: 12, y: 319, width: 102, height: 16))
        context.fill(CGRect(x: 12, y: 300, width: 102, height: 16))
        let background = ParagraphBackground(image: context.makeImage()!)!
        let bubbles = ParagraphGrouper.group([first, second], imageAspectRatio: 0.6) {
            background.separates($0, $1, trailing: $2)
        }
        precondition(bubbles == [[0], [1]], "Close chat bubbles with a visible gap must stay separate.")
        context.fill(CGRect(x: 12, y: 300, width: 102, height: 35))
        let continuousBackground = ParagraphBackground(image: context.makeImage()!)!
        precondition(!continuousBackground.separates(first.bounds, second.bounds, trailing: false))

        let text = "价格 ￥1299.50，货号：AB-482； USD 1,299.50; 1 299,50 ₽; SKU: RX-Q; 128.00"
        let protected = ProtectedTranslationText.ranges(in: text).map { String(text[$0]) }
        precondition(protected == ["￥1299.50", "货号：AB-482", "USD 1,299.50", "1 299,50 ₽", "SKU: RX-Q", "128.00"])
        print("Paragraph grouping and protected prices and SKUs passed.")

        let anchors = [
            CGRect(x: 25, y: 30, width: 58, height: 18),
            CGRect(x: 190, y: 42, width: 15, height: 208),
            CGRect(x: 214, y: 44, width: 16, height: 196),
            CGRect(x: 28, y: 205, width: 100, height: 18)
        ]
        let canvas = CGSize(width: 260, height: 350)
        let layout = OverlayLayout.place(
            items: anchors.indices.map { OverlayLayout.Item(sourceIndex: $0, lineCount: 1) },
            anchors: anchors,
            canvas: canvas
        ) { index, _, width in
            if index == 1 || index == 2 { return 240 }
            return index == 0 && width < 100 ? 110 : 32
        }
        precondition(layout.count == 3)
        precondition(layout.allSatisfy { CGRect(origin: .zero, size: canvas).contains($0.rect) })
        for index in layout.indices {
            precondition(!layout.dropFirst(index + 1).contains { $0.rect.intersects(layout[index].rect) })
        }
        if case .caption(let fontSize) = layout[0].style {
            precondition(fontSize >= 12 && layout[0].rect.width > anchors[0].width)
        } else {
            preconditionFailure("An expandable caption should remain visible at a readable size.")
        }
        let sections = layout.compactMap { placement -> [Int]? in
            if case .marker(let number, let members) = placement.style {
                precondition(number == 1)
                return members
            }
            return nil
        }
        precondition(sections == [[1, 2]], "Related sideways lines should share a single marker.")

        let labels = OverlayLayout.place(
            items: [OverlayLayout.Item(sourceIndex: 0, lineCount: 1)],
            anchors: [CGRect(x: 12, y: 30, width: 44, height: 15)],
            canvas: CGSize(width: 140, height: 180)
        ) { _, _, width in
            width >= 80 ? 15 : nil
        }
        if let label = labels.first, case .caption = label.style {
            precondition(label.rect.width >= 90, "The caption must fit the whole word including padding.")
        } else {
            preconditionFailure("An intact word should expand into available space.")
        }

        let adjacent = OverlayLayout.place(
            items: [OverlayLayout.Item(sourceIndex: 0, lineCount: 1), OverlayLayout.Item(sourceIndex: 1, lineCount: 1)],
            anchors: [
                CGRect(x: 40, y: 45, width: 90, height: 14),
                CGRect(x: 40, y: 63, width: 95, height: 14)
            ],
            canvas: canvas
        ) { _, _, _ in nil }
        precondition(adjacent.compactMap { placement -> [Int]? in
            if case .marker(_, let members) = placement.style { return members }
            return nil
        } == [[0], [1]], "Separate upright messages must keep separate reading cards.")
        print("Readable layout, marker fallback and collision checks passed.")

        var selection = PhotoSelection()
        selection.moveCorner(to: CGPoint(x: 0.125, y: 0.25), leading: true)
        selection.moveCorner(to: CGPoint(x: 0.75, y: 0.875), leading: false)
        let sourceSize = CGSize(width: 400, height: 800)
        let before = selection.cropRect(in: sourceSize)
        precondition(before == CGRect(x: 50, y: 200, width: 250, height: 500))
        selection.rotateClockwise()
        precondition(selection.orientedSize(sourceSize) == CGSize(width: 800, height: 400))
        precondition(selection.cropRect(in: selection.orientedSize(sourceSize)) == CGRect(x: 100, y: 50, width: 500, height: 250))
        for _ in 0..<3 { selection.rotateClockwise() }
        precondition(selection.quarterTurns == 0 && selection.cropRect(in: sourceSize) == before)
        print("Crop bounds and quarter-turn checks passed.")
    }
}
