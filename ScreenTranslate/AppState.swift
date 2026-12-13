import Combine
import Foundation
import OSLog
import SwiftUI
import Translation
import UIKit

@MainActor
final class AppState: ObservableObject {
    enum Phase: Equatable {
        case idle
        case reading
        case translating
        case preparing
        case ready
        case partial
        case failed(String)

        var showsResult: Bool {
            self == .ready || self == .partial
        }
    }

    @Published var phase: Phase = .idle
    @Published var document: TranslationDocument?
    @Published private(set) var translationBatch: TranslationBatch?
    @Published var presentsResult = false
    @Published private(set) var translatedBlockCount = 0
    @Published private(set) var totalBlockCount = 0
    @Published private(set) var editableImage: UIImage?
    private(set) var photoSelection = PhotoSelection()

    let settings: AppSettings
    let history: HistoryStore

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "ScreenTranslate",
        category: "TranslationPerformance"
    )
    private var activeProcessID: UUID?
    private var recognitionTask: Task<Void, Never>?
    private var translationPlan: MixedTranslationPlan?
    private var nextBatchIndex = 0
    private var translations: [UUID: String] = [:]
    private var lastTranslationError: String?

    init(settings: AppSettings, history: HistoryStore) {
        self.settings = settings
        self.history = history
    }

    func process(_ image: UIImage) {
        editableImage = image
        photoSelection = PhotoSelection()
        translateImage(image)
    }

    func applySelection(_ selection: PhotoSelection) {
        guard let editableImage else { return }
        photoSelection = selection
        translateImage(editableImage)
    }

    private func translateImage(_ sourceImage: UIImage) {
        cancelCurrentWork()

        let processID = UUID()
        let source = settings.source
        let target = settings.target
        let startedAt = ContinuousClock.now
        let selection = photoSelection

        activeProcessID = processID
        phase = .reading
        document = nil
        translatedBlockCount = 0
        totalBlockCount = 0
        presentsResult = true

        logger.info(
            "Processing started; source: \(source.rawValue), target: \(target.rawValue)"
        )

        recognitionTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if activeProcessID == processID {
                    recognitionTask = nil
                }
            }

            do {
                let image = selection.render(sourceImage)
                let ocrStartedAt = ContinuousClock.now
                let blocks = try await ScreenReader.recognize(in: image, source: source)
                guard !Task.isCancelled, activeProcessID == processID else {
                    logger.info("Discarded stale OCR result")
                    return
                }

                let ocrMilliseconds = Self.milliseconds(
                    from: ocrStartedAt.duration(to: .now)
                )
                logger.info(
                    "OCR finished in \(ocrMilliseconds) ms; blocks: \(blocks.count)"
                )

                document = TranslationDocument(
                    id: processID,
                    image: image,
                    blocks: blocks,
                    source: source,
                    target: target,
                    createdAt: Date()
                )
                totalBlockCount = blocks.count
                phase = .translating
                translationPlan = MixedTranslationPlan(blocks: blocks, preferredSource: source, target: target)
                advanceTranslation()
            } catch {
                guard !Task.isCancelled, activeProcessID == processID else { return }
                let elapsedMilliseconds = Self.milliseconds(
                    from: startedAt.duration(to: .now)
                )
                logger.error(
                    "Processing failed after \(elapsedMilliseconds) ms: \(error.localizedDescription)"
                )
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func translate(using session: TranslationSession, batch: TranslationBatch) async {
        guard phase == .translating,
              translationBatch?.id == batch.id else { return }

        let requests = batch.pieces.map {
            TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id.uuidString)
        }
        let pieceIDs = Set(batch.pieces.map(\.id))
        do {
            for try await response in session.translate(batch: requests) {
                guard !Task.isCancelled, translationBatch?.id == batch.id else {
                    session.cancel()
                    return
                }
                guard let key = response.clientIdentifier,
                      let id = UUID(uuidString: key), pieceIDs.contains(id) else { continue }
                recordTranslation(response.targetText, for: id)
            }
        } catch {
            guard !Task.isCancelled, translationBatch?.id == batch.id else { return }
            lastTranslationError = error.localizedDescription
            logger.error("Translation batch failed for \(batch.source.rawValue): \(error.localizedDescription)")

            // Apple can stop a batch after one bad region. Retry missing items only when its model is ready.
            if let source = batch.source.localeLanguage, let target = batch.target.localeLanguage,
               await LanguageAvailability(preferredStrategy: .lowLatency).status(from: source, to: target) == .installed {
                for piece in batch.pieces {
                    guard !Task.isCancelled, translationBatch?.id == batch.id else { return }
                    guard translations[piece.id] == nil else { continue }
                    do {
                        let response = try await session.translate(piece.text)
                        guard !Task.isCancelled, translationBatch?.id == batch.id else { return }
                        recordTranslation(response.targetText, for: piece.id)
                    } catch {
                        guard !Task.isCancelled, translationBatch?.id == batch.id else { return }
                    }
                }
            }
        }

        guard !Task.isCancelled, translationBatch?.id == batch.id else { return }
        advanceTranslation()
    }

    private func recordTranslation(_ text: String, for id: UUID) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        translations[id] = text
    }

    private func advanceTranslation() {
        guard let plan = translationPlan, var current = document else { return }

        var completedRegions = 0
        var requestedRegions = 0
        for (index, pieces) in plan.regions.enumerated() {
            let requests = pieces.filter { $0.source != nil }
            guard !requests.isEmpty else { continue }
            requestedRegions += 1
            if requests.allSatisfy({ translations[$0.id] != nil }) {
                completedRegions += 1
            }
            let translated = pieces.map { translations[$0.id] ?? $0.text }.joined()
            current.blocks[index].translation = translated
            current.blocks[index].hasTranslation = translated != current.blocks[index].original
        }
        translatedBlockCount = completedRegions
        totalBlockCount = requestedRegions

        if nextBatchIndex < plan.batches.count {
            translationBatch = plan.batches[nextBatchIndex]
            nextBatchIndex += 1
            return
        }

        document = current
        translationBatch = nil
        if completedRegions == requestedRegions {
            phase = .ready
            if settings.savesHistory {
                history.add(current)
            }
        } else if !translations.isEmpty {
            phase = .partial
        } else {
            phase = .failed(lastTranslationError ?? "No text could be translated.")
        }
    }

    func retry() {
        guard let editableImage else { return }
        translateImage(editableImage)
    }

    func closeResult() {
        cancelCurrentWork()
        activeProcessID = nil
        presentsResult = false
        phase = .idle
        document = nil
        editableImage = nil
        translatedBlockCount = 0
        totalBlockCount = 0
    }

    private func cancelCurrentWork() {
        recognitionTask?.cancel()
        recognitionTask = nil
        translationBatch = nil
        translationPlan = nil
        nextBatchIndex = 0
        translations = [:]
        lastTranslationError = nil
    }

    private static func milliseconds(from duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) * 1_000
            + Double(components.attoseconds) / 1_000_000_000_000_000
    }
}
