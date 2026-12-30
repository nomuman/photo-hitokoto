import XCTest
import Translation
import SwiftUI
@testable import Hitokoto

final class CaptionTranslationTests: XCTestCase {
    @available(iOS 18, *)
    func testMissingLanguageWaitsForTapAndFailureKeepsOriginal() {
        var reading = CaptionReading("How about a walk?")
        XCTAssertFalse(reading.shouldStart(.unsupported))
        XCTAssertFalse(reading.needsTap)
        XCTAssertFalse(reading.shouldStart(.supported))
        XCTAssertTrue(reading.needsTap)
        XCTAssertEqual(reading.text, reading.original)
        reading.translationFailed()
        XCTAssertTrue(reading.failed)
        XCTAssertTrue(reading.needsTap)
        XCTAssertFalse(reading.shouldStart(.installed))
        XCTAssertEqual(reading.text, reading.original)
        reading.receive("散歩に行く？")
        XCTAssertFalse(reading.failed)
        XCTAssertFalse(reading.needsTap)
        XCTAssertEqual(reading.text, "散歩に行く？")
        reading.toggle()
        XCTAssertEqual(reading.text, "How about a walk?")
    }

    @available(iOS 18, *)
    func testInstalledLanguageAndIndependentReplacement() {
        var first = CaptionReading("¡Un momento!")
        XCTAssertTrue(first.shouldStart(.installed))
        XCTAssertFalse(first.needsTap)
        var replacement = CaptionReading("Is this your seat?")
        first.receive("ちょっと待って！")
        XCTAssertNil(replacement.translation)
        XCTAssertEqual(replacement.text, "Is this your seat?")
        XCTAssertTrue(replacement.shouldStart(.installed))
        replacement.receive("ここ、座りますか？")
        replacement.toggle()
        XCTAssertEqual(replacement.text, replacement.original)
        XCTAssertEqual(first.text, "ちょっと待って！")
    }

    func testToggleKeepsOriginalVerbatim() {
        let raw = " 「また明日！」🐥\n"
        var reading = CaptionReading(raw)
        XCTAssertEqual(reading.text, raw)
        reading.receive("See you tomorrow! 🐥")
        XCTAssertEqual(reading.text, "See you tomorrow! 🐥")
        reading.toggle()
        XCTAssertEqual(reading.text, raw)
        reading.receive("Duplicate response")
        XCTAssertEqual(reading.text, raw)
        reading.toggle()
        XCTAssertEqual(reading.text, "See you tomorrow! 🐥")
        XCTAssertEqual(reading.original, raw)
    }

    @MainActor
    func testTranslationAndOriginalKeepTheSameSpaceAtReadingSizes() {
        func height(_ reading: CaptionReading, width: CGFloat, size: DynamicTypeSize) -> CGFloat {
            let view = DeviceCaption(reading: reading, source: nil, target: nil)
                .font(.seedHeadline)
                .fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(size)
            return UIHostingController(rootView: view)
                .sizeThatFits(in: CGSize(width: width, height: 10_000)).height
        }
        let short = "散歩？"
        let long = "Do you mean that even if it rains all afternoon, we can still go for our long walk together?"
        for (original, translation) in [(short, long), (long, short)] {
            var reading = CaptionReading(original)
            reading.receive(translation)
            for size in [DynamicTypeSize.large, .accessibility5] {
                for width in [CGFloat(280), 353] {
                    let expected = height(reading, width: width, size: size)
                    XCTAssertGreaterThan(expected, LayoutScale.control)
                    reading.toggle()
                    XCTAssertEqual(height(reading, width: width, size: size), expected, accuracy: 0.5)
                    reading.toggle()
                }
            }
        }
    }

    func testNoResultDoesNotHideOriginal() {
        var reading = CaptionReading("bonjour")
        for result in ["", "  \n", "bonjour"] {
            reading.receive(result)
            reading.toggle()
            XCTAssertNil(reading.translation)
            XCTAssertEqual(reading.text, "bonjour")
        }
    }

    func testSameLanguageAndNonverbalCaptionsSkipTranslation() {
        XCTAssertNil(CaptionLanguages("Hello", sourceLanguage: "en-GB", targetLanguage: "en-US"))
        XCTAssertNil(CaptionLanguages("あれ", sourceLanguage: "ja", targetLanguage: "ja-JP"))
        XCTAssertNil(CaptionLanguages("🎉 123!", sourceLanguage: "en", targetLanguage: "ja"))
        XCTAssertNil(CaptionLanguages("Text", sourceLanguage: "und", targetLanguage: "ja"))
        XCTAssertNil(CaptionLanguages("สวัสดี", sourceLanguage: "th", targetLanguage: "th-TH"))
        XCTAssertNil(CaptionLanguages("Xin chào", sourceLanguage: "vi", targetLanguage: "vi-VN"))
        XCTAssertNil(CaptionLanguages("再来一次", sourceLanguage: "zh-Hans", targetLanguage: "zh-CN"))
        XCTAssertNotNil(CaptionLanguages("再来一次", sourceLanguage: "zh-Hans", targetLanguage: "zh-TW"))
        XCTAssertNotNil(CaptionLanguages("Xin chào", sourceLanguage: "vi", targetLanguage: "th-TH"))
    }

    @MainActor
    func testLanguageDetectionAndOverride() async {
        let text = "Do you really think this is a good idea?"
        let detector = CaptionLanguageDetector()
        let cancelled = Task { await detector.languages(for: text, source: nil, target: "ja-JP") }
        cancelled.cancel()
        let skipped = await cancelled.value
        XCTAssertNil(skipped)
        let detected = await detector.languages(for: text, source: nil, target: "ja-JP")
        XCTAssertEqual(detected?.source.languageCode?.identifier, "en")
        XCTAssertEqual(detected?.target.languageCode?.identifier, "ja")
        let explicit = await detector.languages(for: "Chat", source: "fr", target: "en")
        XCTAssertEqual(explicit?.source.languageCode?.identifier, "fr")
    }
}
