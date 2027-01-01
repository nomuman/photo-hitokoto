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

    func testPreparationCanNeverChangeOrDelayTheVisibleHint() throws {
        let cards = try HintScene.cards(for: XCTUnwrap(Picture.deck.first))
        var deck = HintDeck()
        XCTAssertNil(deck.next)
        deck.advance(cards: cards)
        let request = try XCTUnwrap(deck.next)
        XCTAssertEqual(deck.visible, cards[0])
        XCTAssertEqual(request.card, cards[1])
        let edited = PhotoHint(focus: request.card.focus, question: "別の問いは？")
        deck.prepare(edited, for: request)
        XCTAssertEqual(deck.visible, cards[0])
        deck.advance(cards: [])
        XCTAssertEqual(deck.visible, edited)
        deck.prepare(edited, for: request)
        deck.advance(cards: [])
        XCTAssertEqual(deck.visible, cards[2])
        XCTAssertEqual(deck.previous.count, 3)
        let fourth = try XCTUnwrap(deck.next)
        deck.prepare(edited, for: fourth)
        deck.close()
        XCTAssertNil(deck.visible)
        XCTAssertNil(deck.next)
        deck.prepare(edited, for: fourth)
        deck.advance(cards: [])
        XCTAssertEqual(deck.visible, fourth.card)
    }

    func testGeneratedComparisonAddsOnlyVerifiedDetails() async {
        let source = photo, request = penguin
        let hint = await PhotoHint.make(photo: source, image: nil, plan: request, language: "ja", previous: []) {
            description, image, plan, language in
            XCTAssertEqual(description, source)
            XCTAssertNil(image)
            XCTAssertEqual(plan, request)
            XCTAssertEqual(language, "ja")
            return HintDraft(text: " 靴下のすぐ横に丸い窓。 ")
        }
        XCTAssertEqual(hint.focus, "奥の一羽だけそっぽを向いてる。靴下のすぐ横に丸い窓")
        XCTAssertEqual(hint.question, request.card.question)
        let repeated = penguin.review(HintDraft(text: "靴下のすぐ横に丸い窓"), photo: source,
                                      language: "ja", previous: [hint])
        XCTAssertEqual(repeated, penguin.card)
    }

    func testGeneratedObservationConnectsTwoDetailsWithoutChangingTheQuestion() {
        let plan = HintPlan(card: PhotoHint(focus: "頭も入らない傘", question: "何を守るため？"),
                            details: ["頭も入らない傘", "後ろの人の傘は普通の大きさ"], angle: nil)
        let text = "頭も入らない傘。後ろの人の傘は普通の大きさ"
        let hint = plan.review(HintDraft(text: "後ろの人の傘は普通の大きさ。"),
                               photo: "小さな傘", language: "ja", previous: [])
        XCTAssertEqual(hint, PhotoHint(focus: text, question: plan.card.question))
        let alternate = HintPlan(card: PhotoHint(focus: plan.details[1], question: "どうやって取り違えた？"),
                                 details: plan.details, angle: nil)
        let reverse = HintDraft(text: plan.card.focus)
        XCTAssertEqual(alternate.review(reverse, photo: "小さな傘", language: "ja", previous: [hint]), alternate.card)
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

    func testComparisonsCannotSpoilTheNextDetailOrRepeatTheLastComparison() throws {
        let picture = try XCTUnwrap(Picture.deck.first { $0.code == 2 })
        let cards = HintScene.cards(for: picture)
        let plans = HintPlan.deck(cards: cards)
        let second = plans[1], third = plans[2]
        XCTAssertEqual(second.details, [cards[0].focus, cards[1].focus])
        XCTAssertEqual(third.details, cards.map(\.focus))
        let spoiler = HintDraft(text: cards[2].focus)
        XCTAssertEqual(second.review(spoiler, photo: photo, language: "ja", previous: [cards[0]]), cards[1])
        let first = HintDraft(text: cards[0].focus)
        let pair = second.review(first, photo: photo, language: "ja", previous: [cards[0]])
        XCTAssertTrue(pair.focus.contains(cards[0].focus))
        XCTAssertEqual(third.review(first, photo: photo, language: "ja", previous: [cards[0], pair]), cards[2])
        let remaining = third.excludingSeenPairs(language: "ja", previous: [cards[0], pair])
        XCTAssertEqual(remaining.details, [cards[2].focus])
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

    func testTooFastToPrepareStillGivesThreePairsAndEveryAngle() {
        let cards = [penguin.card, PhotoHint(focus: "丸い窓は三つ", question: "窓ごとに何が違う？"),
                     PhotoHint(focus: "靴下だけ床の上", question: "誰が忘れた？")]
        var deck = HintDeck()
        for index in 0..<(cards.count + HintAngle.allCases.count) {
            deck.advance(cards: cards)
            XCTAssertEqual(deck.previous.count, index + 1)
            if index < cards.count {
                XCTAssertEqual(deck.visible, cards[index])
            } else {
                XCTAssertTrue(cards.map(\.focus).contains(deck.visible?.focus ?? ""))
            }
        }
        XCTAssertNil(deck.next)
        deck.advance(cards: cards)
        XCTAssertEqual(deck.visible, cards[0])
        XCTAssertEqual(deck.previous.count, 1)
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
