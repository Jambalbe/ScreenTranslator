import Foundation
import UIKit
@preconcurrency import Vision
import ImageIO

enum ScreenReadingError: LocalizedError {
    case invalidImage
    case noText

    var errorDescription: String? {
        switch self {
        case .invalidImage: "This image couldn’t be opened."
        case .noText: "No text found on this screen."
        }
    }
}

enum ScreenReader {
    static func recognize(in image: UIImage, source: AppLanguage) async throws -> [RecognizedBlock] {
        guard let cgImage = image.cgImage else { throw ScreenReadingError.invalidImage }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let blocks = observations.compactMap { observation -> RecognizedBlock? in
                    guard let candidate = observation.topCandidates(1).first,
                          !candidate.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        return nil
                    }
                    return RecognizedBlock(
                        id: UUID(),
                        original: candidate.string,
                        translation: candidate.string,
                        boundingBox: observation.boundingBox,
                        confidence: candidate.confidence
                    )
                }

                guard !blocks.isEmpty else {
                    continuation.resume(throwing: ScreenReadingError.noText)
                    return
                }
                let background = orientation == .up ? ParagraphBackground(image: cgImage) : nil
                let lines = blocks.map { ParagraphGrouper.Line(text: $0.original, bounds: $0.boundingBox) }
                let groups = ParagraphGrouper.group(lines, imageAspectRatio: image.size.width / image.size.height) {
                    upper, lower, trailing in
                    background?.separates(upper, lower, trailing: trailing) ?? false
                }
                let paragraphs = groups.map { indices -> RecognizedBlock in
                    let first = blocks[indices[0]]
                    guard indices.count > 1 else { return first }
                    let lines = indices.map { blocks[$0] }
                    let text = lines.map(\.original).joined(separator: "\n")
                    let bounds = lines.reduce(CGRect.null) { $0.union($1.boundingBox) }
                    return RecognizedBlock(
                        id: first.id,
                        original: text,
                        translation: text,
                        boundingBox: bounds,
                        confidence: lines.map(\.confidence).min() ?? first.confidence,
                        lineCount: lines.count
                    )
                }
                continuation.resume(returning: paragraphs)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            if let supported = try? request.supportedRecognitionLanguages() {
                let priorities: [AppLanguage] = [source, .chinese, .english, .russian] + AppLanguage.targetLanguages
                var added: Set<String> = []
                let languages = priorities.compactMap(\.recognitionCode).compactMap { code in
                    supported.first { $0 == code } ?? supported.first { $0.hasPrefix(code + "-") }
                }.filter { added.insert($0).inserted }
                if !languages.isEmpty {
                    request.recognitionLanguages = languages
                }
            }

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(
                        cgImage: cgImage,
                        orientation: orientation,
                        options: [:]
                    ).perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
