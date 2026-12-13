import CoreGraphics
import Foundation

struct ParagraphGrouper {
    struct Line {
        let text: String
        let bounds: CGRect

        var standsAlone: Bool {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.range(of: #"^\d{1,2}:\d{2}(?:\s*[AaPp][Mm])?$"#, options: .regularExpression) != nil
        }

        var beginsListItem: Bool {
            text.range(of: #"^\s*(?:[•▪◦*–—-]|\d+[.)])\s+"#, options: .regularExpression) != nil
        }
    }

    static func group(
        _ lines: [Line],
        imageAspectRatio: CGFloat,
        hasBackgroundBoundary: (CGRect, CGRect, Bool) -> Bool = { _, _, _ in false }
    ) -> [[Int]] {
        let ordered = lines.indices.sorted {
            let lhs = lines[$0].bounds
            let rhs = lines[$1].bounds
            return lhs.midY == rhs.midY ? lhs.minX < rhs.minX : lhs.midY > rhs.midY
        }
        var paragraphs: [[Int]] = []

        for index in ordered {
            let current = lines[index]
            var candidate: Int?
            if !current.standsAlone, !current.beginsListItem {
                for paragraph in paragraphs.indices {
                    guard let previousIndex = paragraphs[paragraph].last else { continue }
                    let previous = lines[previousIndex]
                    guard !previous.standsAlone,
                          let trailing = continuation(
                            from: previous.bounds,
                            to: current.bounds,
                            imageAspectRatio: imageAspectRatio
                          ),
                          !hasBackgroundBoundary(previous.bounds, current.bounds, trailing)
                    else { continue }

                    // If the line could belong to more than one column, keep it separate.
                    if candidate != nil {
                        candidate = nil
                        break
                    }
                    candidate = paragraph
                }
            }

            if let candidate {
                paragraphs[candidate].append(index)
            } else {
                paragraphs.append([index])
            }
        }
        return paragraphs
    }

    private static func continuation(
        from upper: CGRect,
        to lower: CGRect,
        imageAspectRatio: CGFloat
    ) -> Bool? {
        let lineHeight = min(upper.height, lower.height)
        let gap = upper.minY - lower.maxY
        guard lineHeight > 0,
              max(upper.height, lower.height) <= lineHeight * 1.45,
              gap >= -lineHeight * 0.12, gap <= lineHeight * 0.78
        else { return nil }

        let horizontalTolerance = max(0.004, lineHeight * 0.55 / max(imageAspectRatio, 0.1))
        let leadingDistance = abs(upper.minX - lower.minX)
        let trailingDistance = abs(upper.maxX - lower.maxX)
        let sharedWidth = min(upper.maxX, lower.maxX) - max(upper.minX, lower.minX)
        guard sharedWidth >= min(upper.width, lower.width) * 0.55,
              min(leadingDistance, trailingDistance) <= horizontalTolerance
        else { return nil }

        return trailingDistance < leadingDistance
    }
}
