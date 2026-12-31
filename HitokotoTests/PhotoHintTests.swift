import XCTest
@testable import Hitokoto

final class PhotoHintTests: XCTestCase {
    func testEveryRoundOffersDifferentApproaches() {
        for _ in 0..<50 {
            let deck = HintAngle.deck()
            XCTAssertEqual(deck.count, 24)
            XCTAssertEqual(Set(deck), Set(HintAngle.allCases))
            XCTAssertEqual(Set(deck.map(\.fallback)).count, 24)
            for offset in stride(from: 0, to: deck.count, by: 8) {
                XCTAssertEqual(Set(deck[offset..<(offset + 8)].map(\.title)).count, 8)
            }
            XCTAssertFalse(zip(deck, deck.dropFirst()).contains { $0.title == $1.title })
        }
    }

    func testDescriptionTracksPhotoAndNeedsNoNetwork() async {
        let photos = TopicPhotos { _, _, _ in
            XCTFail("Hints must not fetch photos")
            throw Problem.connection
        }
        for topic in [Topic(day: 0, slot: .evening), Topic(day: 1, slot: .morning)] {
            let alt = await photos.hintDescription(for: topic)
            XCTAssertEqual(alt, topic.photoDescription)
            XCTAssertFalse(alt?.isEmpty ?? true)
        }
        let missing = await photos.hintDescription(for: Topic(day: 365, slot: .evening))
        XCTAssertNil(missing)
    }

    func testGeneratedQuestionUsesOnlyPhotoAngleAndLanguage() async {
        let photo = "会議室の柴犬と呼び鈴"
        let hint = await PhotoHint.make(photo: photo, angle: .complaint, language: "ja") { input, angle, language in
            XCTAssertEqual(input, photo)
            XCTAssertEqual(angle, .complaint)
            XCTAssertEqual(language, "ja")
            return HintDraft(prop: "呼び鈴", hero: "柴犬", question: " 呼び鈴が柴犬に文句を言うなら？ ")
        }
        XCTAssertEqual(hint, PhotoHint(question: "呼び鈴が柴犬に文句を言うなら？", generated: true))
    }

    func testRepairKeepsTheGeneratedPairOnlyWhenPresentInPhoto() async {
        let hint = await PhotoHint.make(photo: "猫と小箱", angle: .court, language: "ja") { _, _, _ in
            HintDraft(prop: "小箱", hero: "猫", question: "秘密は？")
        }
        XCTAssertEqual(hint, PhotoHint(question: "小箱が証拠品なら、猫は何の罪？", generated: true))
        let unrelated = await PhotoHint.make(photo: "犬と靴下", angle: .court, language: "ja") { _, _, _ in
            HintDraft(prop: "小箱", hero: "猫", question: hint.question)
        }
        XCTAssertEqual(unrelated, PhotoHint(question: HintAngle.court.fallback, generated: false))
    }

    func testNoPhotoNoModelAndErrorsPreserveTheAngle() async {
        let fallback = PhotoHint(question: HintAngle.secret.fallback, generated: false)
        let missing = await PhotoHint.make(photo: nil, angle: .secret, language: "ja") { _, _, _ in
            XCTFail("No photo description")
            return nil
        }
        let unsupported = await PhotoHint.make(photo: "犬", angle: .secret, language: "ar") { _, _, _ in nil }
        let failed = await PhotoHint.make(photo: "犬", angle: .secret, language: "ja") { _, _, _ in throw CancellationError() }
        XCTAssertEqual([missing, unsupported, failed], [fallback, fallback, fallback])
    }

    func testRejectsUnrelatedAnswersAndMalformedQuestions() async {
        for question in ["", "犬の本音です。", "犬の本音は？猫も？", "犬\nの秘密は？", "犬が○○に隠すのは？",
                         "犬の秘密はhttps://example.org？", "猫の秘密は？", "犬" + String(repeating: "あ", count: 92) + "？"] {
            let hint = await PhotoHint.make(photo: "白い犬", angle: .secret, language: "ja") { _, _, _ in
                HintDraft(prop: "鳥", hero: "猫", question: question)
            }
            XCTAssertFalse(hint.generated)
        }
    }
}
