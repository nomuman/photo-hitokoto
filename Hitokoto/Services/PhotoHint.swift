import Foundation

struct PhotoHint: Hashable, Codable, Sendable {
    let focus: String
    let question: String
}

enum HintAngle: Int, CaseIterable, Sendable {
    case complaint, resignation, fee
    case avoid, secret, excuse
    case heckle, photographer, queue
    case court, sport, interview
    case before, apology, later
    case again, retort, reply
    case headline, move, ad
    case riddle, verse, finish

    var title: String {
        switch self {
        case .complaint, .resignation, .fee: L("モノにしゃべらせる")
        case .avoid, .secret, .excuse: L("主役になりきる")
        case .heckle, .photographer, .queue: L("写真の外を想像する")
        case .court, .sport, .interview: L("別の場面に見立てる")
        case .before, .apology, .later: L("時間をずらす")
        case .again, .retort, .reply: L("会話をつなぐ")
        case .headline, .move, .ad: L("短く名づける")
        case .riddle, .verse, .finish: L("言葉で遊ぶ")
        }
    }

    var fallback: String {
        switch self {
        case .complaint: L("いちばん働いた物が言いたい文句は？")
        case .resignation: L("ここにある物が一つだけ辞表を出した。理由は？")
        case .fee: L("写ってる物が「次は有料」と言い出した。何の料金？")
        case .avoid: L("今だけは絶対に言われたくない一言って？")
        case .secret: L("頭の中でこっそり何を計算してる？")
        case .excuse: L("遅刻の証拠写真にこれを添えて、どう言い訳する？")
        case .heckle: L("画面の端から飛んできた、妙に的確なヤジは？")
        case .photographer: L("撮った人が、シャッターを切る前に念を押したことは？")
        case .queue: L("この順番を何時間も待ってたのは、どんな人？")
        case .court: L("この写真が裁判の証拠なら、何の罪？")
        case .sport: L("新競技の決勝。どの瞬間に減点された？")
        case .interview: L("これが最終面接なら、採用の決め手はどこ？")
        case .before: L("この3秒前、何て豪語してた？")
        case .apology: L("真っ先に誰に謝りに行く？")
        case .later: L("10年後、アルバムのこの一枚に何て書き足す？")
        case .again: L("「またか」と言われて、前回との違いをどう説明する？")
        case .retort: L("思わず「そこに気づくんだ」と返したひと言は？")
        case .reply: L("「話が違う」と言ったら、契約書のどこを指された？")
        case .headline: L("明日の一面にこの写真。地元紙の見出しは？")
        case .move: L("この必殺技、どんな名前で実況する？")
        case .ad: L("何を売ってるか最後まで謎のCM。締めのひと言は？")
        case .riddle: L("写ってる二つを選んで、意外な共通点を見つけるなら？")
        case .verse: L("この場の気まずさを五・七・五で詠むなら？")
        case .finish: L("「まさか」のあと、いちばん小さな心配事を続けるなら？")
        }
    }

    static func deck() -> [Self] {
        let opening: Self = [Self.court, .avoid, .secret, .complaint, .heckle, .apology, .move].randomElement() ?? .court
        let groups = Dictionary(grouping: allCases) { $0.rawValue / 3 }
        let first = opening.rawValue / 3
        let order = [first] + groups.keys.filter { $0 != first }.shuffled()
        let hands = order.map { key -> [Self] in
            let choices = (groups[key] ?? []).shuffled()
            return key == first ? [opening] + choices.filter { $0 != opening } : choices
        }
        return (0..<3).flatMap { round in hands.map { $0[round] } }
    }
}

enum HintScene {
    private static let fingerprints: [Int: String] = {
        guard let url = Bundle.main.url(forResource: "HintScenes", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([Int: String].self, from: data)) ?? [:]
    }()

    static func cards(for picture: Picture?, bundle: Bundle = .main) -> [PhotoHint] {
        guard let picture, fingerprints[picture.code] == picture.sha256 else { return [] }
        func text(_ key: String) -> String? {
            let value = bundle.localizedString(forKey: key, value: nil, table: "PhotoHints")
            return value.isEmpty || value == key ? nil : value
        }
        var cards = [PhotoHint]()
        for slot in 1...3 {
            let key = "\(picture.code).\(slot)"
            guard let focus = text("look." + key), let question = text("photo." + key) else { return [] }
            cards.append(PhotoHint(focus: focus, question: question))
        }
        return cards
    }
}

struct HintPlan: Hashable, Sendable {
    let card: PhotoHint
    let details: [String]
    let angle: HintAngle?
    var inspiration: String?
    var direction: HintAngle?

    static func deck(cards: [PhotoHint]) -> [Self] {
        let details = cards.map(\.focus)
        let opening = zip(cards, HintAngle.deck().prefix(8).shuffled()).map { card, direction in
            Self(card: card, details: details, angle: nil, direction: direction)
        }
        let next = HintAngle.deck().enumerated().map { index, angle in
            let source = cards.isEmpty ? nil : cards[index % cards.count]
            let card = PhotoHint(focus: source?.focus ?? angle.title, question: angle.fallback)
            return Self(card: card, details: details, angle: angle, inspiration: source?.question, direction: angle)
        }
        return opening + next
    }
}

struct HintDeck {
    private var cards = [PhotoHint]()
    private var remaining = [HintPlan]()
    private var prepared: PhotoHint?
    private var historyURL: URL?
    private(set) var recent = [PhotoHint]()
    private(set) var visible: PhotoHint?
    private(set) var waiting = false

    var next: HintPlan? { remaining.last }

    mutating func start(cards: [PhotoHint], historyURL: URL? = nil) {
        guard remaining.isEmpty else { return }
        self.cards = cards
        self.historyURL = historyURL
        if let historyURL, let data = try? Data(contentsOf: historyURL),
           let saved = try? JSONDecoder().decode([PhotoHint].self, from: data) {
            recent = Array(saved.suffix(12))
        }
        refill()
    }

    private mutating func refill() {
        var ordered = cards.shuffled()
        if ordered.count > 1, ordered.first?.focus == recent.last?.focus {
            ordered.swapAt(0, 1)
        }
        remaining = HintPlan.deck(cards: ordered).reversed()
    }

    mutating func advance() {
        guard !waiting, let plan = next else { return }
        guard let prepared else {
            waiting = true
            return
        }
        show(prepared, for: plan)
    }

    mutating func prepare(_ hint: PhotoHint, for request: HintPlan) {
        guard next == request, prepared == nil else { return }
        if waiting {
            show(hint, for: request)
        } else {
            prepared = hint
        }
    }

    private mutating func show(_ hint: PhotoHint, for plan: HintPlan) {
        var result = hint
        let seen = Set(recent.map(\.question))
        if seen.contains(hint.question),
           let alternative = HintAngle.allCases.shuffled().first(where: { !seen.contains($0.fallback) }) {
            result = PhotoHint(focus: plan.card.focus, question: alternative.fallback)
        }
        remaining.removeLast()
        prepared = nil
        waiting = false
        visible = result
        recent = Array((recent + [result]).suffix(12))
        if let historyURL, let data = try? JSONEncoder().encode(recent) {
            try? data.write(to: historyURL, options: .atomic)
        }
        if remaining.isEmpty { refill() }
    }

    mutating func close() {
        waiting = false
        visible = nil
    }
}
