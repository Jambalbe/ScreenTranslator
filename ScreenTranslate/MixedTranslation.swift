import Foundation
import NaturalLanguage
import Translation

struct TranslationPiece: Identifiable {
    let id = UUID()
    let text: String
    let source: AppLanguage?
}

struct TranslationBatch: Identifiable {
    let id = UUID()
    let source: AppLanguage
    let target: AppLanguage
    let pieces: [TranslationPiece]

    var configuration: TranslationSession.Configuration {
        TranslationSession.Configuration(
            source: source.localeLanguage,
            target: target.localeLanguage,
            preferredStrategy: .lowLatency
        )
    }
}

struct MixedTranslationPlan {
    let regions: [[TranslationPiece]]
    let batches: [TranslationBatch]

    init(blocks: [RecognizedBlock], preferredSource: AppLanguage, target: AppLanguage) {
        let segments = blocks.map { Self.segments(in: $0.original) }
        let latinContext = segments.flatMap { $0 }
            .filter { $0.script == .latin }
            .map(\.text)
            .joined(separator: " ")
        let preferredLatin = Self.latinLanguages.contains(preferredSource) ? preferredSource : nil
        let defaultLatin = preferredLatin ?? Self.latinLanguage(in: latinContext) ?? .english
        regions = segments.map { region in
            region.flatMap { segment -> [TranslationPiece] in
                let source: AppLanguage?
                switch segment.script {
                case .latin:
                    source = preferredLatin ?? Self.latinLanguage(in: segment.text) ?? defaultLatin
                case .cyrillic: source = .russian
                case .eastAsian:
                    source = preferredSource == .japanese || Self.containsKana(segment.text) ? .japanese : .chinese
                case .hangul: source = .korean
                case .arabic: source = .arabic
                case .unsupported, nil: source = nil
                }
                guard let source, source != target else {
                    return [TranslationPiece(text: segment.text, source: nil)]
                }
                return Self.separateWhitespace(in: segment.text, source: source)
            }
        }

        let grouped = Dictionary(grouping: regions.flatMap { $0 }.filter { $0.source != nil }, by: \.source)
        batches = AppLanguage.sourceLanguages.compactMap { language in
            guard let pieces = grouped[language] else { return nil }
            return TranslationBatch(source: language, target: target, pieces: pieces)
        }
    }

    private enum Script: Equatable {
        case latin, cyrillic, eastAsian, hangul, arabic, unsupported

        init?(letter: Character) {
            guard let scalar = letter.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return nil }
            switch scalar.value {
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F, 0x1E00...0x1EFF, 0xFF21...0xFF3A, 0xFF41...0xFF5A:
                self = .latin
            case 0x0400...0x052F, 0x2DE0...0x2DFF, 0xA640...0xA69F:
                self = .cyrillic
            case 0x3040...0x30FF, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
                 0xF900...0xFAFF, 0xFF66...0xFF9D, 0x20000...0x323AF:
                self = .eastAsian
            case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7FF:
                self = .hangul
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF:
                self = .arabic
            default:
                self = .unsupported
            }
        }
    }

    private struct Segment {
        let text: String
        let script: Script?
    }

    private static let latinLanguages: [AppLanguage] = [.english, .spanish, .french, .german, .italian, .portuguese]
    // Keep links, email addresses and mixed letter/number identifiers outside the translator.
    private static let protectedExpression = try! NSRegularExpression(
        pattern: #"https?://[^\s]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}|(?<![A-Za-z0-9])(?=[A-Za-z0-9._/\-]*[0-9])(?=[A-Za-z0-9._/\-]*[A-Za-z])[A-Za-z0-9]+(?:[._/\-][A-Za-z0-9]+)*(?![A-Za-z0-9])"#
    )

    private static func segments(in text: String) -> [Segment] {
        var result: [Segment] = []
        var start = text.startIndex

        for match in protectedExpression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            result += scriptRuns(in: text[start..<range.lowerBound])
            result.append(Segment(text: String(text[range]), script: nil))
            start = range.upperBound
        }
        result += scriptRuns(in: text[start...])
        return result
    }

    private static func scriptRuns(in text: Substring) -> [Segment] {
        var result: [Segment] = []
        var currentScript: Script?
        var start = text.startIndex

        for index in text.indices {
            guard let script = Script(letter: text[index]) else { continue }
            if let currentScript, currentScript != script {
                var end = index
                while end > start, text[text.index(before: end)].isWhitespace {
                    end = text.index(before: end)
                }
                result.append(Segment(text: String(text[start..<end]), script: currentScript))
                if end < index {
                    result.append(Segment(text: String(text[end..<index]), script: nil))
                }
                start = index
            }
            currentScript = script
        }
        if start < text.endIndex {
            result.append(Segment(text: String(text[start...]), script: currentScript))
        }
        return result
    }

    private static func separateWhitespace(in text: String, source: AppLanguage) -> [TranslationPiece] {
        guard let start = text.firstIndex(where: { !$0.isWhitespace }),
              let end = text.lastIndex(where: { !$0.isWhitespace }) else {
            return [TranslationPiece(text: text, source: nil)]
        }
        var pieces: [TranslationPiece] = []
        if start > text.startIndex {
            pieces.append(TranslationPiece(text: String(text[..<start]), source: nil))
        }
        pieces.append(TranslationPiece(text: String(text[start...end]), source: source))
        if end < text.index(before: text.endIndex) {
            pieces.append(TranslationPiece(text: String(text[text.index(after: end)...]), source: nil))
        }
        return pieces
    }

    private static func latinLanguage(in text: String) -> AppLanguage? {
        guard text.filter(\.isLetter).count >= 5 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = latinLanguages.map { NLLanguage(rawValue: $0.rawValue) }
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage,
              let confidence = recognizer.languageHypotheses(withMaximum: 1)[language],
              confidence >= 0.6
        else { return nil }
        return AppLanguage(rawValue: language.rawValue)
    }

    private static func containsKana(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value) || (0xFF66...0xFF9D).contains($0.value)
        }
    }
}
