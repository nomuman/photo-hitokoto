import NaturalLanguage
import SwiftUI
import Translation

struct CaptionLanguages: Equatable, Sendable {
    let source: Locale.Language
    let target: Locale.Language

    init?(_ text: String, sourceLanguage: String?, targetLanguage: String?) {
        guard text.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }),
              let sourceID = sourceLanguage ?? NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue,
              let targetID = targetLanguage ?? Locale.preferredLanguages.first else { return nil }
        source = Locale.Language(identifier: sourceID)
        target = Locale.Language(identifier: targetID)
        guard let from = source.languageCode, let to = target.languageCode,
              from.identifier != "und", to.identifier != "und",
              from != to || source.script != target.script else { return nil }
    }
}

actor CaptionLanguageDetector {
    static let shared = CaptionLanguageDetector()

    func languages(for text: String, source: String?, target: String?) -> CaptionLanguages? {
        guard !Task.isCancelled else { return nil }
        return CaptionLanguages(text, sourceLanguage: source, targetLanguage: target)
    }
}

struct CaptionReading: Equatable {
    let original: String
    private(set) var translation: String?
    private(set) var showsOriginal = true
    private(set) var needsTap = false
    private(set) var failed = false

    init(_ original: String) { self.original = original }

    var text: String { showsOriginal ? original : translation ?? original }

    @available(iOS 18, *)
    mutating func shouldStart(_ status: LanguageAvailability.Status) -> Bool {
        guard translation == nil, !failed else { return false }
        needsTap = status == .supported
        return status == .installed
    }

    mutating func translationFailed() {
        guard translation == nil else { return }
        failed = true
        needsTap = true
    }

    mutating func receive(_ result: String) {
        needsTap = false
        failed = false
        guard translation == nil, !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              result != original else { return }
        translation = result
        showsOriginal = false
    }

    mutating func toggle() {
        if translation != nil { showsOriginal.toggle() }
    }
}

struct TranslatedCaption: View {
    private struct Input: Hashable {
        let text: String
        let source: String?
        let target: String?
    }

    private let input: Input

    init(_ text: String, sourceLanguage: String? = nil, targetLanguage: String? = nil) {
        input = Input(text: text, source: sourceLanguage, target: targetLanguage)
    }

    var body: some View {
        if #available(iOS 18, *) {
            DeviceCaption(reading: CaptionReading(input.text), source: input.source, target: input.target)
                .id(input)
        } else {
            Text(verbatim: input.text)
        }
    }
}

@available(iOS 18, *)
struct DeviceCaption: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State var reading: CaptionReading
    let source: String?
    let target: String?
    @State private var manual: CaptionLanguages?
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let translation = reading.translation {
                    Text(verbatim: reading.original).hidden().accessibilityHidden(true)
                    Text(verbatim: translation).hidden().accessibilityHidden(true)
                }
                Text(verbatim: reading.text)
                    .contentTransition(.opacity)
                    .animation(reduce ? nil : .easeOut(duration: 0.14), value: reading.text)
            }
            if reading.translation != nil {
                Button {
                    reading.toggle()
                } label: {
                    ZStack(alignment: .leading) {
                        Text("翻訳を表示").opacity(reading.showsOriginal ? 1 : 0).accessibilityHidden(!reading.showsOriginal)
                        Text("原文を表示").opacity(reading.showsOriginal ? 0 : 1).accessibilityHidden(reading.showsOriginal)
                    }
                }
            } else if configuration != nil {
                DelayedProgress().frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
            } else if let manual, reading.needsTap {
                Button {
                    start(manual)
                } label: {
                    if reading.failed {
                        Text("翻訳を再試行")
                    } else {
                        Text("翻訳")
                    }
                }
            }
        }
        .buttonStyle(CaptionTranslationStyle())
        .task {
            guard configuration == nil, manual == nil, reading.translation == nil,
                  let pair = await CaptionLanguageDetector.shared.languages(for: reading.original, source: source, target: target),
                  !Task.isCancelled else { return }
            let status = await LanguageAvailability().status(from: pair.source, to: pair.target)
            guard !Task.isCancelled else { return }
            if reading.shouldStart(status) { start(pair) }
            else if reading.needsTap { manual = pair }
        }
        .translationTask(configuration) { session in
            do {
                let result = try await session.translate(reading.original)
                try Task.checkCancellation()
                reading.receive(result.targetText)
                manual = nil
            } catch {
                guard !Task.isCancelled else {
                    configuration = nil
                    if !reading.needsTap { manual = nil }
                    return
                }
                reading.translationFailed()
            }
            configuration = nil
        }
    }

    private func start(_ pair: CaptionLanguages) {
        manual = pair
        configuration = .init(source: pair.source, target: pair.target)
    }
}

private struct CaptionTranslationStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            Pin(.pinTranslate, size: 17)
            configuration.label.font(.seedFootnoteBold)
        }
        .foregroundStyle(Color.secondaryInk)
        .frame(minHeight: LayoutScale.control)
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
