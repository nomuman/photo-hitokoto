import XCTest
@testable import Hitokoto

final class CaptionTranslationTests: XCTestCase {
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
