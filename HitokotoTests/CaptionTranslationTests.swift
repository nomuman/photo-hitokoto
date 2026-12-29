import XCTest
import Translation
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

    func testLanguageDetectionAndOverride() {
        let text = "Do you really think this is a good idea?"
        let detected = CaptionLanguages(text, sourceLanguage: nil, targetLanguage: "ja-JP")
        XCTAssertEqual(detected?.source.languageCode?.identifier, "en")
        XCTAssertEqual(detected?.target.languageCode?.identifier, "ja")
        let explicit = CaptionLanguages("Chat", sourceLanguage: "fr", targetLanguage: "en")
        XCTAssertEqual(explicit?.source.languageCode?.identifier, "fr")
    }
}
