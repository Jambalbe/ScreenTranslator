import CoreGraphics

struct PhotoSelection: Equatable {
    static let fullArea = CGRect(x: 0, y: 0, width: 1, height: 1)

    private(set) var quarterTurns = 0
    var area = PhotoSelection.fullArea

    var swapsDimensions: Bool { quarterTurns % 2 != 0 }

    mutating func rotateClockwise() {
        quarterTurns = (quarterTurns + 1) % 4
        area = CGRect(x: 1 - area.maxY, y: area.minX, width: area.height, height: area.width)
    }

    func orientedSize(_ size: CGSize) -> CGSize {
        swapsDimensions ? CGSize(width: size.height, height: size.width) : size
    }

    func cropRect(in size: CGSize) -> CGRect {
        let full = CGRect(origin: .zero, size: size)
        return CGRect(
            x: area.minX * size.width,
            y: area.minY * size.height,
            width: area.width * size.width,
            height: area.height * size.height
        ).intersection(full)
    }

    mutating func moveCorner(to point: CGPoint, leading: Bool) {
        let minimum: CGFloat = 0.06
        if leading {
            let x = min(max(point.x, 0), area.maxX - minimum)
            let y = min(max(point.y, 0), area.maxY - minimum)
            area = CGRect(x: x, y: y, width: area.maxX - x, height: area.maxY - y)
        } else {
            let x = max(min(point.x, 1), area.minX + minimum)
            let y = max(min(point.y, 1), area.minY + minimum)
            area = CGRect(x: area.minX, y: area.minY, width: x - area.minX, height: y - area.minY)
        }
    }
}
