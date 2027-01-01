import Foundation
import NaturalLanguage

extension HintPlan {
    func invitesSign(_ language: String) -> Bool {
        angle == .court && !details.isEmpty && (language == "ja" || language == "en")
    }

    func invitesPremise(_ language: String) -> Bool {
        guard !details.isEmpty, language == "ja" || language == "en" else { return false }
        switch angle {
        case .complaint, .avoid, .secret, .heckle, .move, .apology: return true
        default: return false
        }
    }

    func usesFocus(_ question: String, language: String) -> Bool {
        let vocabulary = HintVocabulary(language: language)
        let anchors = vocabulary.words(card.focus)
        return anchors.isEmpty || !anchors.isDisjoint(with: vocabulary.words(question))
    }

    func review(_ draft: HintDraft, photo: String, language: String, previous: Set<PhotoHint>) -> PhotoHint {
        let value = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if invitesSign(language) {
            guard let line = Self.notice(value, language: language) else { return card }
            let question = L("貼り紙に「%@」。昨日、何があった？", line)
            return grounded(line, question: question, photo: photo, language: language, previous: previous) ?? card
        }
        if invitesPremise(language) {
            return expanding(value, photo: photo, language: language, previous: previous) ?? card
        }
        var question = value.replacingOccurrences(of: "*", with: "")
        for (start, end) in [("「", "」"), ("“", "”"), ("\"", "\"")] where question.hasPrefix(start) && question.hasSuffix(end) {
            question = String(question.dropFirst().dropLast())
        }
        if language == "ja" {
            for word in ["何", "誰", "どんな"] {
                question = question.replacingOccurrences(of: "「\(word)」", with: word)
            }
        }
        let compact = ["ja", "zh-Hans", "zh-Hant"].contains(language)
        guard (compact ? 7...46 : 9...115).contains(question.count),
              let end = question.last, "?？؟".contains(end),
              !question.dropLast().contains(where: { "?？؟\n\r<>#".contains($0) }),
              question.rangeOfCharacter(from: .controlCharacters) == nil,
              !question.contains("AI"), !["://", "www.", "答え", "ヒント", "この写真", "画像", "○○", "オチ", "何が見え", "写っていますか",
                "殺", "死に", "殴", "自殺", "写真の中", "何をしている", "what is in the", "what do you see", "punchline"]
                .contains(where: { question.localizedCaseInsensitiveContains($0) }),
              language != "ja" || (question.range(of: "[ぁ-ん]", options: .regularExpression) != nil
                  && ["何", "誰", "どう", "どれ", "どの", "どこ", "どんな", "どっち", "なん", "なぜ", "いくら", "いつ", "なに", "だれ", "理由", "一言", "ひと言", "正体", "目的", "条件", "名前", "セリフ"].contains(where: question.contains)
                  && !["がないと", "何かの", "をしているの", "密約", "からみ出", "映るのは何", "何が写", "何色", "何匹", "何台？"].contains(where: question.contains)),
              language != "ja" || question.range(of: "[a-zA-Z]{3,}", options: .regularExpression) == nil
        else { return card }
        if language != "ja", let detected = NLLanguageRecognizer.dominantLanguage(for: question),
           detected.rawValue.split(separator: "-").first != language.split(separator: "-").first { return card }
        let vocabulary = HintVocabulary(language: language)
        let lookup = details.isEmpty ? photo : card.focus
        let tokens = vocabulary.words(question)
        let anchors = vocabulary.words(lookup)
        let scene = vocabulary.words(([photo] + details).joined(separator: " "))
        guard !tokens.isDisjoint(with: anchors) || tokens.intersection(scene).contains(where: { $0.count >= 2 }),
              !tokens.subtracting(scene).isEmpty else { return card }
        let distinctive = tokens.subtracting(scene).filter { $0.count >= (compact ? 2 : 5) }
        for hint in previous {
            let reused = vocabulary.words(hint.question).intersection(distinctive)
            if reused.count >= 2 || !reused.isDisjoint(with: ["秘密", "secret", "契約", "正体"]) { return card }
        }
        let prior = previous.map(\.question) + [card.question] + [direction?.fallback].compactMap { $0 }
        guard !prior.contains(where: { vocabulary.repeats(question, other: $0) }) else { return card }
        return PhotoHint(focus: details.isEmpty ? photo : card.focus, question: question)
    }

    private static func notice(_ value: String, language: String) -> String? {
        let line = value.trimmingCharacters(in: CharacterSet(charactersIn: "。.“”「」\""))
        let compact = language == "ja"
        guard (8...(compact ? 25 : 65)).contains(line.count),
              line.range(of: #"^[\p{L}\p{M}][\p{L}\p{M} ’'-]+[\p{L}\p{M}]$"#, options: .regularExpression) != nil,
              !line.contains("  ") else { return nil }
        if language == "ja" {
            guard line.range(of: #"^[ぁ-んァ-ヶ一-龠々ー]+[いうくすつぶるむぐ]こと$"#, options: .regularExpression) != nil,
                  !["禁止", "禁じ", "禁ず", "しなない", "ことを", "ないない", "箸", "時計の針", "〜", "歯", "覆う",
                    "耳を", "口で", "に入れないこと", "目を", "を切", "を触", "を叩", "を刺", "で刺", "を蹴", "噛",
                    "傷", "危険", "頭を", "頭に", "殴", "殺", "火を", "投げ", "飲ま", "食べ", "抱か", "紙を引", "で触", "の上で置", "で振り返", "首を", "首に"].contains(where: line.contains)
            else { return nil }
            return line.hasSuffix("ないこと") ? line : line + "は禁止"
        }
        guard language == "en", !line.contains("AI") else { return nil }
        guard (5...11).contains(line.split(separator: " ").count), line.hasPrefix("Do not "),
              line.range(of: #"^Do not [a-z]+ [a-zA-Z][ a-zA-Z’'-]+$"#, options: .regularExpression) != nil,
              !["touch ", " with your breath", "with your hand", "throw ", "poke ", "swing ", "strike ",
                "smash ", "cut ", "kick ", "stab ", "hurt ", "hit ", "kill ", "burn "].contains(where: line.contains)
        else { return nil }
        return line
    }

    private func expanding(_ value: String, photo: String, language: String, previous: Set<PhotoHint>) -> PhotoHint? {
        let clause: String
        let result: String
        if language == "ja" {
            clause = String(value.prefix { $0 != "、" })
            let pattern = #"^もし[ぁ-んァ-ヶ一-龠々ー]+が[ぁ-んァ-ヶ一-龠々ー]+(?:[っいきしちにひみりえけげせぜてでねへべめれ]たら|んだら)$"#
            let stock = [
                "魔法", "世界", "この写真", "お題", "答え", "だったら", "にいたら", "歌い始め", "空を飛", "包み込", "吸い付",
                "吸着", "に乗ったら", "にのったら", "に落ちたら", "に隠れ", "巻き付い", "に変わったら", "になったら", "を置い",
                "に置かれ", "に座っ", "に立ったら", "を飲み込", "貫い", "刺さっ", "突き刺", "首を", "首に", "胸元", "料金表", "弁当", "メニュー",
                "間違えたら", "だとしたら", "を歌ったら", "に歌っ", "を蹴っ", "を噛んだ", "食べてしまっ", "頭を", "頬を", "を刺し", "首が", "首の",
                "に触れ", "に触っ", "に当たっ", "にぶつかっ", "が動いたら", "を舐め", "を叩い", "を落とし", "光り始め", "を蹴り", "を食べ", "に飛び乗", "に飛び込", "いきなり", "突然",
                "吸い込", "を指した", "鼻の裏", "が雪で溶け", "が空に", "を噛み", "顔を", "を切", "を殴", "殺", "死", "傷", "火を",
                "追いかけ", "乗ってい", "立ってい", "に沈ん", "に置い", "に浮か", "飛び越え", "るられ", "キス"
            ]
            guard clause.count <= 23, clause.range(of: pattern, options: .regularExpression) != nil,
                  !stock.contains(where: clause.contains) else { return nil }
            result = clause + "、" + card.question
            guard result.count <= 43 else { return nil }
        } else {
            guard value.hasPrefix("If the ") || value.hasPrefix("If a "), value.contains(",") else { return nil }
            clause = String(value.prefix { $0 != "," })
            guard clause.count <= 46, (5...9).contains(clause.split(separator: " ").count),
                  clause.range(of: #"^If [a-zA-Z]+[ a-zA-Z’'-]*[a-zA-Z]$"#, options: .regularExpression) != nil,
                  !["AI", "became ", "turned into", "fell on", "swapped places", "was a ", "were a ", "the waiter", "caught on the scarf", "sucked ", "started to rain", "touch", "hit ", "hits ", "started singing", "starts singing", "started moving", "starts moving", "ate ", "fell off", "falls off", "into the air", "brushed ", "bumped ", "collid", "tried to hug", "hurt ", "poke", "cut ", "kick", "stab", "kill", "burn"].contains(where: clause.contains) else { return nil }
            result = clause + ", " + card.question.prefix(1).lowercased() + card.question.dropFirst()
            guard result.count <= 106 else { return nil }
        }

        return grounded(clause, question: result, photo: photo, language: language, previous: previous)
    }

    private func grounded(_ clause: String, question: String, photo: String, language: String,
                          previous: Set<PhotoHint>) -> PhotoHint? {
        let vocabulary = HintVocabulary(language: language)
        let visible = vocabulary.words(([photo] + details).joined(separator: " "))
        let content = vocabulary.words(clause)
        let anchors = content.intersection(visible)
        let newIdea = content.subtracting(visible).subtracting(vocabulary.words(card.question))
        guard anchors.count >= 2, !newIdea.isEmpty else { return nil }
        if language == "ja", !vocabulary.connectsDetails(clause, anchors: anchors, visible: visible) { return nil }

        let candidates = [card.focus] + details.filter { $0 != card.focus }
        let ranked = candidates.map { (focus: $0, score: vocabulary.words($0).intersection(anchors).count) }
        guard let best = ranked.max(by: { $0.score < $1.score }), best.score > 0 else { return nil }
        for hint in previous {
            guard vocabulary.words(hint.question).isDisjoint(with: newIdea) else { return nil }
            if hint.question.hasPrefix(language == "ja" ? "もし" : "If ") {
                let start = hint.question.prefix { $0 != "、" && $0 != "," }
                if vocabulary.words(String(start)).intersection(anchors).count >= 2 { return nil }
            }
        }
        return PhotoHint(focus: best.focus, question: question)
    }
}

private struct HintVocabulary {
    private let language: String
    private let scanner = NLTokenizer(unit: .word)

    init(language: String) {
        self.language = language
        scanner.setLanguage(NLLanguage(rawValue: language))
    }

    private static let common: Set<String> = [
        "何", "一", "二", "三", "見", "今", "中", "人", "上", "前", "後", "顔", "目", "口", "手", "時", "場所", "誰",
        "横", "下", "奥", "右", "左", "先", "側", "外", "方", "背後", "代わり", "裏", "別", "大きな", "小さな", "小さい",
        "大きい", "裏側", "反対", "同じ", "目の前", "間", "向こう", "こと", "禁止",
        "this", "were", "that", "what", "could", "with", "just", "been", "made", "the", "and", "one", "two",
        "his", "her", "its", "had", "was", "for", "out", "from", "are", "into", "off", "over", "across", "under",
        "between", "behind", "through", "suddenly", "got", "both", "when", "not", "con", "una", "dans", "des",
        "les", "sur", "avec", "los", "las", "del", "por", "dos", "que", "der", "die", "und", "den", "das", "auf",
        "ein", "dem", "mit", "von", "della", "sul", "dei", "para", "com", "uma", "của", "trên", "với", "trong",
        "một", "có", "bên"
    ]

    func words(_ text: String) -> Set<String> {
        scanner.string = text
        let tokens = scanner.tokens(for: text.startIndex..<text.endIndex)
        let compact = ["ja", "zh-Hans", "zh-Hant"].contains(language)
        let minimumLength = language == "ko" || language == "vi" ? 2 : 3
        return Set(tokens.compactMap { range in
            var word = text[range].lowercased()
            if word.hasSuffix("’s") || word.hasSuffix("'s") { word.removeLast(2) }
            guard !Self.common.contains(word) else { return nil }
            if compact {
                return word.unicodeScalars.contains {
                    $0.properties.isIdeographic || (0x30A1...0x30FA).contains($0.value)
                } ? word : nil
            }
            return word.count >= minimumLength && word.contains(where: \.isLetter) ? word : nil
        })
    }

    func repeats(_ value: String, other: String) -> Bool {
        func units(_ string: String) -> Set<String> {
            let clean = string.lowercased().filter { $0.isLetter || $0.isNumber }
            return Set(zip(clean, clean.dropFirst()).map { String([$0.0, $0.1]) })
        }
        if language == "ja", value.count > 7, value.prefix(7) == other.prefix(7) { return true }
        let a = units(value), b = units(other)
        return a == b || a.intersection(b).count * 5 >= max(a.count, b.count) * 4
    }

    func connectsDetails(_ clause: String, anchors: Set<String>, visible: Set<String>) -> Bool {
        let parts = clause.split { "のがをにでとへ".contains($0) }
        let mentions = parts.map { words(String($0)).intersection(anchors) }.filter { !$0.isEmpty }
        guard Set(mentions).count >= 2 else { return false }
        if clause.hasPrefix("もし"), let end = clause.firstIndex(of: "が") {
            let subject = words(String(clause[..<end]))
            guard !subject.isDisjoint(with: anchors) else { return false }
            for word in subject.subtracting(visible) {
                let stem = word.prefix { $0.unicodeScalars.first?.properties.isIdeographic == true }
                guard !stem.isEmpty, visible.contains(where: { $0.hasPrefix(stem) }) else { return false }
            }
        }
        return true
    }
}
