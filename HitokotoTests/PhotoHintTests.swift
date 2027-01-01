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

    func testEveryPhotoHasThreeUniqueDetailsAndQuestionsInEveryLanguage() throws {
        let languages = Set(Bundle.main.localizations).subtracting(["Base"])
        XCTAssertEqual(languages.count, 14)
        XCTAssertEqual(Picture.deck.count, 730)
        for language in languages {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            var observations = Set<String>()
            var questions = Set<String>()
            for picture in Picture.deck {
                let cards = HintScene.cards(for: picture, bundle: bundle)
                let context = "\(language) \(picture.code)"
                XCTAssertEqual(Set(cards.map(\.focus)).count, 3, context)
                XCTAssertEqual(Set(cards.map(\.question)).count, 3, context)
                XCTAssertTrue(cards.allSatisfy {
                    !$0.focus.hasPrefix("look.") && !$0.focus.isEmpty
                        && $0.question.last.map("?？؟".contains) == true
                }, context)
                observations.formUnion(cards.map(\.focus))
                questions.formUnion(cards.map(\.question))
            }
            XCTAssertEqual(observations.count, Picture.deck.count * 3, language)
            XCTAssertEqual(questions.count, Picture.deck.count * 3, language)
        }
    }

    func testIdenticalPropsLeadToDifferentIdeasBeforeTheAngleRounds() throws {
        let bride = try XCTUnwrap(Picture.deck.first { $0.code == 166 })
        let astronaut = try XCTUnwrap(Picture.deck.first { $0.code == 432 })
        let wedding = HintScene.cards(for: bride)
        let space = HintScene.cards(for: astronaut)
        XCTAssertTrue(Set(wedding.map(\.focus)).isDisjoint(with: space.map(\.focus)))
        XCTAssertTrue(Set(wedding.map(\.question)).isDisjoint(with: space.map(\.question)))
        let deck = HintPlan.deck(cards: space)
        XCTAssertEqual(deck.prefix(3).map(\.card), space)
        XCTAssertEqual(deck.count, 27)
        XCTAssertEqual(Set(deck.compactMap(\.angle)), Set(HintAngle.allCases))
        XCTAssertTrue(deck.allSatisfy { $0.details.contains($0.card.focus) })
        let swapped = Picture(id: bride.id, code: bride.code, sha256: astronaut.sha256,
                              bytes: astronaut.bytes, alt: astronaut.alt)
        XCTAssertTrue(HintScene.cards(for: swapped).isEmpty)
        XCTAssertTrue(HintScene.cards(for: nil).isEmpty)
        XCTAssertEqual(HintPlan.deck(cards: []).count, 24)
    }

    private let penguin = HintPlan(
        card: PhotoHint(focus: "奥の一羽だけそっぽを向いてる", question: "靴下の件、二羽の証言はどこが食い違う？"),
        details: ["奥の一羽だけそっぽを向いてる", "洗濯機は何台も、落とし物は片方だけ", "靴下のすぐ横に丸い窓"],
        angle: nil
    )
    private let photo = "手前のペンギンがオレンジの靴下を見つめている"

    func testFirstTapWaitsForTheGeneratedQuestionAndLateResponsesDoNotReplaceIt() throws {
        let cards = try HintScene.cards(for: XCTUnwrap(Picture.deck.first))
        var deck = HintDeck()
        deck.start(cards: cards)
        let first = try XCTUnwrap(deck.next)
        deck.advance()
        deck.advance()
        XCTAssertTrue(deck.waiting)
        XCTAssertNil(deck.visible)
        let fresh = PhotoHint(focus: first.card.focus, question: "いちばん高い家賃を払うのは誰？")
        deck.prepare(fresh, for: first)
        XCTAssertEqual(deck.visible, fresh)
        XCTAssertFalse(deck.waiting)
        let second = try XCTUnwrap(deck.next)
        deck.prepare(first.card, for: first)
        deck.prepare(second.card, for: second)
        XCTAssertEqual(deck.visible, fresh)
        deck.advance()
        XCTAssertEqual(deck.visible, second.card)
        XCTAssertEqual(deck.recent, [fresh, second.card])
    }

    func testClosingWhileWaitingNeverReopensTheHint() throws {
        var deck = HintDeck()
        deck.start(cards: [penguin.card])
        let plan = try XCTUnwrap(deck.next)
        deck.advance()
        deck.close()
        deck.prepare(plan.card, for: plan)
        XCTAssertNil(deck.visible)
        XCTAssertTrue(deck.recent.isEmpty)
        deck.advance()
        XCTAssertEqual(deck.visible, plan.card)
    }

    func testAllThreeQuestionsAreGeneratedUsingDifferentDetailsAndAngles() async {
        let cards = penguin.details.map { PhotoHint(focus: $0, question: "固定の問い？") }
        let opening = HintPlan.deck(cards: cards).prefix(3)
        XCTAssertEqual(Set(opening.compactMap { $0.direction?.title }).count, 3)
        let questions = ["そっぽを向いた一羽、誰のアリバイを守ってる？", "洗濯機の中でどんな会議が始まった？", "靴下を探すために何の資格が必要？"]
        var shown = Set<PhotoHint>()
        for (plan, question) in zip(opening, questions) {
            let result = await PhotoHint.make(photo: photo, image: nil, plan: plan, language: "ja", previous: shown) {
                _, _, request, _ in
                XCTAssertEqual(request.details, cards.map(\.focus))
                return HintDraft(text: question)
            }
            XCTAssertEqual(result.question, question)
            XCTAssertEqual(result.focus, plan.card.focus)
            shown.insert(result)
        }
    }

    func testRepeatedQuestionRetriesWithANewAngle() async {
        var plan = penguin
        plan.direction = .before
        let prior = PhotoHint(focus: "別の視点", question: "一羽だけ何の言い訳を考えてる？")
        let fresh = "そっぽを向いた一羽の新しい仕事は何？"
        let result = await PhotoHint.make(photo: photo, image: nil, plan: plan, language: "ja", previous: [prior]) {
            _, _, request, _ in
            HintDraft(text: request.direction == .before ? "一羽だけ何の言い訳を考えてる?" : fresh)
        }
        XCTAssertEqual(result.question, fresh)
    }

    func testNoAnswerOrUnrelatedQuestionCanReplaceTheHint() {
        for text in ["誰が何を考えている？", "一羽だけ誰の味方？答えは秘密。", "一羽の名前は？誰が付けた？",
                     "一羽だけ誰の味方ですか\n？", "誰がロケットに乗ってる？", "一羽だけAIは何をした？"] {
            XCTAssertEqual(penguin.review(HintDraft(text: text), photo: photo, language: "ja", previous: []), penguin.card, text)
        }
    }

    func testSameSetupWithNewNounsAndWrongLanguageAreRejected() {
        let card = PhotoHint(focus: "One lost sock", question: "Who left it here?")
        let plan = HintPlan(card: card, details: [card.focus, "Six washers"], angle: nil)
        let prior = PhotoHint(focus: "Six washers", question: "What secret message did the washers hide?")
        for question in ["What secret message did the sock contain?", "このsockは誰の忘れ物？"] {
            XCTAssertEqual(plan.review(HintDraft(text: question), photo: "A sock in front of six washers",
                                       language: "en", previous: [prior]), card)
        }
    }

    func testKeepsGeneratedAlternativeIfBetterFocusDoesNotArrive() async {
        let request = penguin
        let output = "ペンギンが辞表を出したのはなぜ？"
        let hint = await PhotoHint.make(photo: photo, image: nil, plan: request, language: "ja", previous: []) {
            _, _, attempt, _ in
            attempt.direction == nil ? HintDraft(text: output) : nil
        }
        XCTAssertEqual(hint.question, output)
    }

    func testFabricatedDetailsAndReversedPremisesNeverReplaceTheOriginal() {
        let hamster = HintPlan(
            card: PhotoHint(focus: "丸い頬の下に小さな両手", question: "手には何もないと強調する理由は？"),
            details: ["空のお皿が二枚、膨れた頬も二つ", "丸い頬の下に小さな両手", "すぐ後ろは台所"],
            angle: nil
        )
        let draft = HintDraft(text: "なぜ両手がないと強調するの？")
        XCTAssertEqual(hamster.review(draft, photo: "両頬を膨らませたハムスター", language: "ja", previous: []), hamster.card)
        for detail in ["奥の一羽が洗濯機を見つめてる", "靴下の横に小さな黒い点", "洗濯機", penguin.card.focus] {
            let suggestion = HintDraft(text: detail)
            XCTAssertEqual(penguin.review(suggestion, photo: photo, language: "ja", previous: []), penguin.card, detail)
        }
    }

    func testAnAdverbFromTheCaptionIsNotAVisualDetail() {
        let plan = HintPlan(card: PhotoHint(focus: "口元がもう眠そう", question: "まだ始まってないのに、何の話だと分かった？"),
                            details: ["口元がもう眠そう", "隣で頬杖をついてる"], angle: nil)
        let draft = HintDraft(text: "もう始まってないのに、何の話だと分かった？")
        XCTAssertEqual(plan.review(draft, photo: "並ぶアザラシ", language: "ja", previous: []), plan.card)
    }

    func testUnavailableGenerationKeepsThePhotoSpecificPair() async {
        let missing = await PhotoHint.make(photo: nil, image: nil, plan: penguin, language: "ja", previous: []) { _, _, _, _ in
            XCTFail("No photo")
            return nil
        }
        let unsupported = await PhotoHint.make(photo: photo, image: nil, plan: penguin, language: "ar", previous: []) { _, _, _, _ in nil }
        let failed = await PhotoHint.make(photo: photo, image: nil, plan: penguin, language: "ja", previous: []) { _, _, _, _ in
            throw CancellationError()
        }
        XCTAssertEqual([missing, unsupported, failed], Array(repeating: penguin.card, count: 3))
    }

    private var bell: HintPlan {
        let card = PhotoHint(focus: "呼び鈴は前足のすぐ横", question: HintAngle.avoid.fallback)
        return HintPlan(card: card, details: [card.focus, "両脇にまだ余る社長椅子", "ネクタイの先が机すれすれ"], angle: .avoid)
    }

    func testImaginedActionNeedsTwoAnchorsAndDoesNotRepeat() {
        let source = "ネクタイ姿の柴犬が机に前足をそろえている。すぐ横に呼び鈴"
        let clause = "もしネクタイが呼び鈴を鳴らしたら"
        let hint = bell.review(HintDraft(text: clause + "、"), photo: source, language: "ja", previous: [])
        XCTAssertEqual(hint.focus, bell.card.focus)
        XCTAssertEqual(hint.question, clause + "、" + bell.card.question)
        for draft in [clause, "もしネクタイが呼び鈴を隠したら"] {
            XCTAssertEqual(bell.review(HintDraft(text: draft), photo: source,
                                       language: "ja", previous: [hint]), bell.card)
        }
    }

    func testRejectsAnswersGenericSwapsAndUnrelatedOrMalformedDrafts() {
        for value in ["", "この靴下の証言です。", "もしネクタイが飛んだら", "もし猫が荷物を落としたら",
                      "もしネクタイが呼び鈴に触れたら", "もしネクタイが呼び鈴を追いかけたら",
                      "もし魔法でネクタイが呼び鈴になったら", "もし呼び鈴がネクタイを包み込むたら",
                      "呼び鈴とネクタイを見て、何と答える？", "もし○○が呼び鈴を鳴らしたら",
                      "もしネクタイが呼び鈴を\n押したら", "もしネクタイがhttps://example.orgになったら",
                      "What is the dog saying about the bell?", "犬" + String(repeating: "あ", count: 92) + "？"] {
            let draft = HintDraft(text: value)
            XCTAssertEqual(bell.review(draft, photo: "ネクタイ姿の柴犬と呼び鈴", language: "ja", previous: []),
                           bell.card, value)
        }
    }

    func testASeparateSignIsFictionAndDrawsOnTwoThingsFromThePhoto() {
        let card = PhotoHint(focus: "宇宙服の人の隣で赤い靴下だけ洗濯中", question: HintAngle.court.fallback)
        let plan = HintPlan(card: card, details: [card.focus, "ヘルメットにも洗濯機にも丸い窓"], angle: .court)
        let source = "赤い靴下を洗う宇宙服の人"
        let sign = HintDraft(text: "宇宙服の窓で靴下を洗わないこと")
        let hint = plan.review(sign, photo: source, language: "ja", previous: [])
        XCTAssertEqual(hint.question, "貼り紙に「宇宙服の窓で靴下を洗わないこと」。昨日、何があった？")
        XCTAssertTrue(plan.details.contains(hint.focus))
        XCTAssertEqual(plan.review(sign, photo: source, language: "ja", previous: [hint]), card)
        for line in ["帽子を窓にかけないこと", "靴下の色は？", "宇宙服の窓で靴下を洗わないこと。オチは秘密。",
                     "宇宙服の窓で\n靴下を洗わないこと", "写真に何も書かないこと", "靴下にAIの文字を入れないこと"] {
            let draft = HintDraft(text: line)
            XCTAssertEqual(plan.review(draft, photo: source, language: "ja", previous: []), card, line)
        }
    }

    func testEnglishSetupsLeaveThePunchlineOpen() {
        let card = PhotoHint(focus: "A red tie beside the bell", question: "Who speaks first?")
        let plan = HintPlan(card: card, details: [card.focus, "A dog's paws on the table"], angle: .avoid)
        let source = "A dog with a tie and a silver bell"
        let draft = HintDraft(text: "If the tie rang the bell, then here comes the whole answer.")
        let hint = plan.review(draft, photo: source, language: "en", previous: [])
        XCTAssertEqual(hint.question, "If the tie rang the bell, who speaks first?")
        for line in ["If the cat rang the bell,", "If the tie and the bell collided,", "The dog did it!"] {
            let text = HintDraft(text: line)
            XCTAssertEqual(plan.review(text, photo: source, language: "en", previous: []), card, line)
        }
    }

    func testUnavailableModelAvoidsRecentlyShownQuestionsAcrossReopening() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let cards = try HintScene.cards(for: XCTUnwrap(Picture.deck.first))
        var last = [PhotoHint]()
        for _ in 0..<6 {
            var deck = HintDeck()
            deck.start(cards: cards, historyURL: file)
            XCTAssertEqual(deck.recent, Array(last.suffix(12)))
            XCTAssertNotEqual(deck.next?.card.focus, last.last?.focus)
            for _ in 0..<3 {
                let request = try XCTUnwrap(deck.next)
                deck.advance()
                deck.prepare(request.card, for: request)
                let hint = try XCTUnwrap(deck.visible)
                XCTAssertFalse(last.suffix(12).contains { $0.question == hint.question })
                last.append(hint)
            }
        }
    }

    func testTimeoutShowsOnlyOneCardAndIgnoresALateResult() throws {
        var deck = HintDeck()
        deck.start(cards: [penguin.card])
        let plan = try XCTUnwrap(deck.next)
        deck.advance()
        deck.prepare(plan.card, for: plan)
        deck.prepare(PhotoHint(focus: plan.card.focus, question: "遅い返事？"), for: plan)
        XCTAssertEqual(deck.visible, plan.card)
        XCTAssertEqual(deck.recent.count, 1)
    }

    func testJapaneseCompoundDoesNotCountAsTwoVisualDetails() {
        let card = PhotoHint(focus: "赤い靴下だけ洗濯中", question: HintAngle.avoid.fallback)
        let plan = HintPlan(card: card, details: [card.focus, "洗濯機がずらり"], angle: .avoid)
        let source = "靴下が一枚だけ見える洗濯機"
        for clause in ["もし洗濯機が光ったら", "もし洗濯機が洗濯機を呼んだら", "もし見知らぬ猫が洗濯機を開けたら"] {
            XCTAssertEqual(plan.review(HintDraft(text: clause), photo: source, language: "ja", previous: []), card)
        }
    }

    func testReflectionCanBecomeAnImaginaryActionWithoutBecomingAnObservation() {
        let card = PhotoHint(focus: "黒いお皿にもう一粒映ってる", question: HintAngle.avoid.fallback)
        let plan = HintPlan(card: card, details: [card.focus, "豆は一粒、差し出す手は両手"], angle: .avoid)
        let source = "緑の豆を一粒だけ載せた黒い皿を、両手で差し出す板前"
        let clause = "もし黒い皿に映るもう一粒が動き出したら"
        let result = plan.review(HintDraft(text: clause), photo: source, language: "ja", previous: [])
        XCTAssertEqual(result.focus, card.focus)
        XCTAssertEqual(result.question, clause + "、" + card.question)
    }
}
