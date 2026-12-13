import CoreGraphics

enum OverlayLayout {
    struct Item {
        let sourceIndex: Int
        let lineCount: Int
    }

    struct Placement {
        enum Style {
            case caption(fontSize: CGFloat)
            case marker(number: Int, members: [Int])
        }

        let sourceIndex: Int
        let rect: CGRect
        let style: Style
    }

    static let padding: CGFloat = 5

    static func place(
        items: [Item],
        anchors: [CGRect],
        canvas: CGSize,
        measure: (Int, CGFloat, CGFloat) -> CGFloat?
    ) -> [Placement] {
        guard canvas.width >= 24, canvas.height >= 24 else { return [] }
        var placements: [Placement] = []
        var unplaced: [Item] = []
        for item in items {
            if let caption = caption(for: item, anchors: anchors, canvas: canvas, placed: placements, measure: measure) {
                placements.append(caption)
            } else {
                unplaced.append(item)
            }
        }

        // Reserve readable captions first. Use one marker for each nearby section.
        for (number, members) in sections(for: unplaced, anchors: anchors).enumerated() {
            let anchor = members.reduce(CGRect.null) { $0.union(anchors[$1]) }
            if let rect = marker(near: anchor, canvas: canvas, placed: placements) {
                placements.append(Placement(
                    sourceIndex: members[0],
                    rect: rect,
                    style: .marker(number: number + 1, members: members)
                ))
            }
        }
        return placements
    }

    private static func caption(
        for item: Item,
        anchors: [CGRect],
        canvas: CGSize,
        placed: [Placement],
        measure: (Int, CGFloat, CGFloat) -> CGFloat?
    ) -> Placement? {
        let anchor = anchors[item.sourceIndex]
        // A sideways OCR line can have a very tall, narrow box. Use a horizontal callout or a marker.
        let sideways = anchor.height > anchor.width * 2.5
        let sourceLineHeight = sideways ? anchor.width : anchor.height / CGFloat(max(1, item.lineCount))
        let fontSize = min(21, max(12, (sourceLineHeight * 0.84).rounded()))
        let maxWidth = min(canvas.width, max(anchor.width, canvas.width * 0.7))
        let preferredWidth = min(maxWidth, max(sideways ? 90 : 50, anchor.width))
        let maxHeight = min(canvas.height * 0.36, max(42, sideways ? 90 : anchor.height + 40))
        let widths = [preferredWidth, min(maxWidth, preferredWidth + 36), maxWidth]
        let neighbors = anchors.enumerated().filter { $0.offset != item.sourceIndex }.map(\.element)

        for (index, width) in widths.enumerated() {
            if index > 0, width == widths[index - 1] { continue }
            guard let textHeight = measure(item.sourceIndex, fontSize, max(1, width - 2 * padding)) else { continue }
            let height = max(ceil(textHeight) + 2 * padding, sideways ? 0 : min(anchor.height, maxHeight))
            guard height <= maxHeight else { continue }
            let size = CGSize(width: width, height: height)
            let positions = [
                CGPoint(x: anchor.minX, y: anchor.midY - height / 2),
                CGPoint(x: anchor.maxX - width, y: anchor.midY - height / 2),
                CGPoint(x: anchor.minX, y: anchor.minY),
                CGPoint(x: anchor.minX, y: anchor.maxY + 2),
                CGPoint(x: anchor.minX, y: anchor.minY - height - 2)
            ]

            for position in positions {
                let rect = clamped(origin: position, size: size, canvas: canvas)
                guard !placed.contains(where: { $0.rect.insetBy(dx: -1, dy: -1).intersects(rect) }),
                      !neighbors.contains(where: { overlapsText($0, rect) })
                else { continue }
                return Placement(sourceIndex: item.sourceIndex, rect: rect, style: .caption(fontSize: fontSize))
            }
        }
        return nil
    }

    private static func sections(for items: [Item], anchors: [CGRect]) -> [[Int]] {
        var groups: [[Int]] = []
        for item in items {
            let index = item.sourceIndex
            let candidates = groups.indices.filter { group in
                groups[group].contains { neighborsInSection(anchors[$0], anchors[index]) }
            }
            if candidates.count == 1, let group = candidates.first {
                groups[group].append(index)
            } else {
                groups.append([index])
            }
        }
        return groups
    }

    private static func neighborsInSection(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        // Upright paragraphs already have section boundaries from OCR. Only merge dense sideways lines here.
        guard lhs.height > lhs.width * 2.5, rhs.height > rhs.width * 2.5 else { return false }
        let overlap = min(lhs.maxY, rhs.maxY) - max(lhs.minY, rhs.minY)
        let gap = max(lhs.minX, rhs.minX) - min(lhs.maxX, rhs.maxX)
        return overlap >= min(lhs.height, rhs.height) * 0.65
            && gap <= min(lhs.width, rhs.width) * 0.8
    }

    private static func marker(near anchor: CGRect, canvas: CGSize, placed: [Placement]) -> CGRect? {
        let size = CGSize(width: 24, height: 24)
        let centerX = anchor.midX - size.width / 2
        let centerY = anchor.midY - size.height / 2
        let positions = [
            CGPoint(x: anchor.minX - size.width - 2, y: centerY),
            CGPoint(x: anchor.maxX + 2, y: centerY),
            CGPoint(x: centerX, y: anchor.minY - size.height - 2),
            CGPoint(x: centerX, y: anchor.maxY + 2),
            CGPoint(x: centerX, y: centerY)
        ]
        return positions.lazy.map { clamped(origin: $0, size: size, canvas: canvas) }
            .first { rect in !placed.contains { $0.rect.insetBy(dx: -1, dy: -1).intersects(rect) } }
    }

    private static func overlapsText(_ anchor: CGRect, _ caption: CGRect) -> Bool {
        let overlap = anchor.intersection(caption)
        return !overlap.isNull && overlap.width > 2 && overlap.height > 2
    }

    private static func clamped(origin: CGPoint, size: CGSize, canvas: CGSize) -> CGRect {
        CGRect(
            x: min(max(0, origin.x), canvas.width - size.width),
            y: min(max(0, origin.y), canvas.height - size.height),
            width: size.width,
            height: size.height
        )
    }
}
