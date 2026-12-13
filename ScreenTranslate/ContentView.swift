import PhotosUI
import SwiftUI
import Translation
import UIKit

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: AppSettings
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var selectedTab = 0
    @State private var showsOnboarding = false
    @State private var showsFirstSetup = false

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                HomeView()
            }
            .tabItem { Label("Translate", systemImage: "viewfinder") }
            .tag(0)

            NavigationStack {
                HistoryView()
            }
            .tabItem { Label("History", systemImage: "clock") }
            .tag(1)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(2)
        }
        .tint(.blue)
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView {
                hasCompletedOnboarding = true
                showsOnboarding = false
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    showsFirstSetup = true
                }
            }
        }
        .sheet(isPresented: $showsFirstSetup) {
            ShortcutSetupView()
        }
        .fullScreenCover(isPresented: $appState.presentsResult) {
            TranslationResultView()
        }
        .task {
            if !hasCompletedOnboarding {
                showsOnboarding = true
            }
            loadPendingShortcutImage()
        }
        .onReceive(NotificationCenter.default.publisher(for: .pendingScreenshotReady)) { _ in
            loadPendingShortcutImage()
        }
    }

    private func loadPendingShortcutImage() {
        if let image = PendingScreenshotStore.take() {
            appState.process(image)
        }
    }
}

private struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: AppSettings
    @State private var photoItem: PhotosPickerItem?
    @State private var showsSetup = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                hero
                languageCard
                setupCard
                privacyNote
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Translate Screen")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showsSetup) {
            ShortcutSetupView()
        }
        .onChange(of: photoItem) { _, newValue in
            guard let newValue else { return }
            Task {
                guard let data = try? await newValue.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                appState.process(image)
                photoItem = nil
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 104, height: 104)
                Image(systemName: "viewfinder")
                    .font(.system(size: 48, weight: .medium))
                    .foregroundStyle(.blue)
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.white, .blue)
                    .offset(x: 34, y: 34)
            }

            VStack(spacing: 8) {
                Text("Translate anything\nyou can see")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("Turn any screenshot into a translated screen in seconds.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Translate Screenshot", systemImage: "photo.badge.magnifyingglass")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(.white)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.top, 8)
    }

    private var languageCard: some View {
        VStack(spacing: 0) {
            LanguageRow(title: "Source Language", selection: $settings.source, options: AppLanguage.sourceLanguages)
            Divider().padding(.leading, 54)
            LanguageRow(title: "Target Language", selection: $settings.target, options: AppLanguage.targetLanguages)
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "button.programmable")
                    .font(.title2)
                    .foregroundStyle(.blue)
                    .frame(width: 42, height: 42)
                    .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Action Button Setup").font(.headline)
                    Text("Translate with one press").font(.subheadline).foregroundStyle(.secondary)
                }
            }

            Text("Use the Action Button to capture and translate whatever is on your screen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                showsSetup = true
            } label: {
                Text("Set Up Shortcut")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 12))
        }
        .padding(18)
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var privacyNote: some View {
        Label("Screenshots are read and translated on your device.", systemImage: "lock.shield.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
    }
}

private struct LanguageRow: View {
    let title: String
    @Binding var selection: AppLanguage
    let options: [AppLanguage]

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: selection.symbol)
                .foregroundStyle(.blue)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(selection.name).font(.body.weight(.medium))
            }
            Spacer()
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(options) { language in
                        Text(language.name).tag(language)
                    }
                }
            } label: {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(10)
            }
        }
        .padding(16)
    }
}

private struct ProcessingView: View {
    let phase: AppState.Phase
    let completedBlockCount: Int
    let totalBlockCount: Int

    private var content: (String, String) {
        switch phase {
        case .reading: ("Reading screen…", "Finding text and its position")
        case .translating:
            if totalBlockCount > 0 {
                (
                    "Translating…",
                    "Completed \(completedBlockCount) of \(totalBlockCount) text regions"
                )
            } else {
                ("Translating…", "Keeping the original layout")
            }
        case .preparing: ("Preparing translation…", "Almost ready")
        default: ("Working…", "")
        }
    }

    var body: some View {
        VStack(spacing: 22) {
            if phase == .translating, totalBlockCount > 0 {
                ProgressView(
                    value: Double(completedBlockCount),
                    total: Double(totalBlockCount)
                )
                .frame(width: 180)
                .tint(.blue)
            } else {
                ProgressView()
                    .controlSize(.large)
                    .tint(.blue)
            }
            VStack(spacing: 6) {
                Text(content.0).font(.title3.weight(.semibold))
                Text(content.1).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct TranslationResultView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: AppSettings
    @State private var showsOriginal = false
    @State private var selectedSection: ReadingSection?
    @State private var showsAllText = false
    @State private var showsPhotoEditor = false

    var body: some View {
        NavigationStack {
            Group {
                switch appState.phase {
                case .reading, .translating, .preparing:
                    ProcessingView(
                        phase: appState.phase,
                        completedBlockCount: appState.translatedBlockCount,
                        totalBlockCount: appState.totalBlockCount
                    )
                case .failed(let message):
                    failureView(message)
                case .ready, .partial:
                    if let document = appState.document {
                        screenshot(document)
                    }
                case .idle:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .secondarySystemBackground))
            .navigationTitle(appState.phase.showsResult ? settings.target.name : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { appState.closeResult() }
                }
                if appState.editableImage != nil, appState.translationBatch == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Translation Area", systemImage: "crop") { showsPhotoEditor = true }
                            .labelStyle(.iconOnly)
                    }
                }
                if appState.phase.showsResult {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showsOriginal.toggle() }
                        } label: {
                            Image(systemName: showsOriginal ? "character.bubble" : "photo")
                        }
                        Button {
                            showsAllText = true
                        } label: {
                            Image(systemName: "text.alignleft")
                        }
                    }
                }
            }
        }
        .background {
            if let batch = appState.translationBatch {
                Color.clear
                    .frame(width: 0, height: 0)
                    .translationTask(batch.configuration) { session in
                        await appState.translate(using: session, batch: batch)
                    }
                    .id(batch.id)
            }
        }
        .sheet(item: $selectedSection) { section in
            TextDetailSheet(section: section, isRTL: settings.target.isRightToLeft)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showsPhotoEditor) {
            if let image = appState.editableImage {
                PhotoAreaEditor(image: image, selection: appState.photoSelection) { selection in
                    appState.applySelection(selection)
                }
            }
        }
        .sheet(isPresented: $showsAllText) {
            if let document = appState.document {
                AllTextView(document: document)
            }
        }
    }

    private func screenshot(_ document: TranslationDocument) -> some View {
        GeometryReader { proxy in
            let size = fittedSize(for: document.image.size, in: proxy.size)
            let layout = showsOriginal ? [] : overlayPlacements(for: document, canvas: size)
            ZoomableScreenshot(canvasSize: size) {
                screenshotCanvas(document, size: size, layout: layout)
            }
            .id(document.id)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if appState.phase == .partial {
                    HStack {
                        Text("Translated \(appState.translatedBlockCount) of \(appState.totalBlockCount) text regions")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Try Again") { appState.retry() }
                            .font(.footnote.weight(.semibold))
                    }
                    .padding(.horizontal)
                }
                Picker("View", selection: $showsOriginal) {
                    Text("Translated").tag(false)
                    Text("Original").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 42)
            }
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    private func screenshotCanvas(
        _ document: TranslationDocument,
        size: CGSize,
        layout: [OverlayLayout.Placement]
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Image(uiImage: document.image)
                .resizable()
                .frame(width: size.width, height: size.height)
            ForEach(layout, id: \.sourceIndex) { placement in
                let block = document.blocks[placement.sourceIndex]
                OverlayTextView(
                    block: block,
                    placement: placement,
                    appearance: settings.appearance,
                    isRTL: document.target.isRightToLeft,
                    onTap: {
                        if case .marker(_, let members) = placement.style {
                            selectedSection = ReadingSection(blocks: members.map { document.blocks[$0] })
                        } else {
                            selectedSection = ReadingSection(blocks: [block])
                        }
                    }
                )
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func overlayPlacements(for document: TranslationDocument, canvas: CGSize) -> [OverlayLayout.Placement] {
        let anchors = document.blocks.map { block in
            CGRect(
                x: block.boundingBox.minX * canvas.width,
                y: (1 - block.boundingBox.maxY) * canvas.height,
                width: block.boundingBox.width * canvas.width,
                height: block.boundingBox.height * canvas.height
            )
        }
        let items = document.blocks.indices.compactMap { index -> OverlayLayout.Item? in
            let block = document.blocks[index]
            guard block.hasTranslation else { return nil }
            return OverlayLayout.Item(sourceIndex: index, lineCount: block.lineCount)
        }
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping
        let layout = OverlayLayout.place(items: items, anchors: anchors, canvas: canvas) { index, fontSize, width in
            let block = document.blocks[index]
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                .paragraphStyle: paragraphStyle
            ]
            let words = block.translation.split(whereSeparator: \.isWhitespace)
            let needsMoreWidth = words.contains { word in
                requiresWholeWord(word) && (String(word) as NSString).size(withAttributes: attributes).width > width
            }
            guard !needsMoreWidth else { return nil }
            let bounds = (block.translation as NSString).boundingRect(
                with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )
            return ceil(bounds.height) + 2
        }
        return layout
    }

    private func requiresWholeWord(_ word: Substring) -> Bool {
        word.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x30FF, 0x3400...0x9FFF, 0xAC00...0xD7FF, 0xF900...0xFAFF, 0x20000...0x323AF:
                return false
            default:
                return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
            }
        }
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: message.contains("No text") ? "text.magnifyingglass" : "exclamationmark.triangle")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            HStack {
                if appState.document != nil {
                    Button("Try Again") { appState.retry() }.buttonStyle(.borderedProminent)
                    Button("View Original") {
                        appState.phase = .ready
                        showsOriginal = true
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Close") { appState.closeResult() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(32)
    }

    private func fittedSize(for image: CGSize, in container: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(container.width / image.width, container.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}

private struct OverlayTextView: View {
    let block: RecognizedBlock
    let placement: OverlayLayout.Placement
    let appearance: TranslationAppearance
    let isRTL: Bool
    let onTap: () -> Void
    @State private var revealsOriginal = false

    var body: some View {
        let rect = placement.rect

        Group {
            switch placement.style {
            case .caption(let fontSize):
                Text(revealsOriginal ? block.original : block.translation)
                    .font(.system(size: fontSize, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: rect.width - 2 * OverlayLayout.padding, alignment: .leading)
                    .frame(width: rect.width, height: rect.height)
                    .foregroundStyle(foreground)
                    .background(background, in: RoundedRectangle(cornerRadius: 4))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                    .onTapGesture(perform: onTap)
                    .onLongPressGesture(minimumDuration: 0.12, pressing: { pressing in
                        revealsOriginal = pressing
                    }, perform: {})
                    .accessibilityLabel(block.translation)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onTap() }
            case .marker(let number, let members):
                Button(action: onTap) {
                    Text("\(number)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .frame(width: rect.width, height: rect.height)
                        .background(Color(red: 0.07, green: 0.27, blue: 0.65), in: Circle())
                        .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Translation section \(number)")
                .accessibilityHint("Opens the full translation of \(members.count) text regions")
            }
        }
        .position(x: rect.midX, y: rect.midY)
    }

    private var foreground: Color {
        switch appearance {
        case .natural: .black
        case .readable: .white
        case .minimal: .primary
        }
    }

    private var background: Color {
        switch appearance {
        case .natural: Color(red: 0.99, green: 0.98, blue: 0.95)
        case .readable: Color(red: 0.10, green: 0.14, blue: 0.20)
        case .minimal: Color(uiColor: .systemBackground)
        }
    }
}

private struct ReadingSection: Identifiable {
    let blocks: [RecognizedBlock]
    var id: UUID { blocks[0].id }
    var translation: String { blocks.map(\.translation).joined(separator: "\n\n") }
    var original: String { blocks.map(\.original).joined(separator: "\n\n") }
}

private struct TextDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let section: ReadingSection
    let isRTL: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Translation") {
                    Text(section.translation)
                        .font(.title3)
                        .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                        .textSelection(.enabled)
                    Button("Copy Translation") { UIPasteboard.general.string = section.translation }
                }
                Section("Original") {
                    Text(section.original).textSelection(.enabled)
                    Button("Copy Original") { UIPasteboard.general.string = section.original }
                }
            }
            .navigationTitle(section.blocks.count > 1 ? "Section Translation" : "Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct AllTextView: View {
    @Environment(\.dismiss) private var dismiss
    let document: TranslationDocument

    var body: some View {
        NavigationStack {
            List {
                Section("Original") {
                    Text(document.originalText).textSelection(.enabled)
                }
                Section("Translated") {
                    Text(document.translatedText)
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, document.target.isRightToLeft ? .rightToLeft : .leftToRight)
                }
            }
            .navigationTitle("All Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        UIPasteboard.general.string = document.translatedText
                    } label: {
                        Label("Copy Translation", systemImage: "doc.on.doc")
                    }
                }
            }
        }
    }
}
