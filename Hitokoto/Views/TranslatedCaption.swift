import NaturalLanguage
import SwiftUI
import Translation

struct CaptionLanguages: Equatable {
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
private struct DeviceCaption: View {
    @State var reading: CaptionReading
    let source: String?
    let target: String?
    @State private var manual: CaptionLanguages?
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: reading.text)
            if reading.translation != nil {
                Button {
                    reading.toggle()
                } label: {
                    if reading.showsOriginal {
                        Text("翻訳を表示")
                    } else {
                        Text("原文を表示")
                    }
                }
            } else if let manual, reading.needsTap, configuration == nil {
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
                  let pair = CaptionLanguages(reading.original, sourceLanguage: source, targetLanguage: target)
            else { return }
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
            Image(systemName: "translate").font(.footnote)
            configuration.label.font(.seedFootnoteBold)
        }
        .foregroundStyle(Color.secondaryInk)
        .frame(minHeight: LayoutScale.control)
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
