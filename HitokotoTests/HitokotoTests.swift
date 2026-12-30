import XCTest
import UIKit
import UserNotifications
@testable import Hitokoto

final class TopicTests: XCTestCase {
    func testWhiteboardFontAndLocalizedCaptions() throws {
        let marker = try XCTUnwrap(UIFont(name: BoardMarker.name, size: 32))
        XCTAssertEqual(marker.fontName, BoardMarker.name)
        XCTAssertNotNil(UIImage(named: "Whiteboard"))
        let root = try XCTUnwrap(Bundle.main.resourceURL)
        for language in Bundle.main.localizations where language != "Base" {
            let url = root.appending(path: "\(language).lproj/Localizable.strings")
            let labels = try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url))
            let label = try XCTUnwrap(labels["ひとことを書く"])
            let useMarker = !["ar", "ko", "th", "vi", "zh-Hans", "zh-Hant"].contains(language)
            XCTAssertEqual(BoardMarker.supports(label, language: language), useMarker, language)
        }
        XCTAssertTrue(BoardMarker.supports("今「閉」連打\nしたよね？", language: "ja"))
        XCTAssertFalse(BoardMarker.supports("こんにちは🦙", language: "ja"))
        XCTAssertFalse(BoardMarker.supports("Hello مرحبا", language: "en"))
        XCTAssertFalse(BoardMarker.supports("有", language: "zh-Hant"))
    }

    func testPromptLayoutAdaptsToWindowAndTextSize() {
        for width in [320, 390, 600, 659] {
            XCTAssertNil(PromptLayout(width: CGFloat(width), type: .large).pictureWidth)
        }
        for width: CGFloat in [660, 744, 834, 1024, 1366] {
            let layout = PromptLayout(width: width, type: .large)
            XCTAssertTrue(layout.paired)
            let textWidth = min(width, layout.pageWidth) - 2 * LayoutScale.margin - layout.gap - (layout.pictureWidth ?? width)
            XCTAssertGreaterThanOrEqual(textWidth, 290)
        }
        XCTAssertFalse(PromptLayout(width: 466, type: .large, height: 678).paired)
        XCTAssertTrue(PromptLayout(width: 951, type: .large, height: 669).paired)
        XCTAssertFalse(PromptLayout(width: 669, type: .large, height: 951).paired)
        XCTAssertFalse(PromptLayout(width: 834, type: .large, height: 1194).paired)
        XCTAssertTrue(PromptLayout(width: 1194, type: .large, height: 834).paired)
        XCTAssertFalse(PromptLayout(width: 744, type: .xxxLarge).paired)
        XCTAssertFalse(PromptLayout(width: 1366, type: .accessibility5).paired)
    }

    let morning = Topic(day: 1, slot: .morning)
    let evening = Topic(day: 1, slot: .evening)

    @MainActor
    func testSnapshotCoverHidesEveryLayerAndRevealsTheOriginalWindow() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.isHidden = false
        defer {
            window.isHidden = true
            window.windowScene = nil
        }
        let content = UIView(frame: window.bounds)
        window.addSubview(content)
        let center = NotificationCenter.default
        defer { center.post(name: UIScene.didActivateNotification, object: scene) }
        center.post(name: UIScene.willDeactivateNotification, object: scene)
        let cover = try XCTUnwrap(window.subviews.last as? SnapshotCover)
        XCTAssertEqual(cover.frame, window.bounds)
        XCTAssertEqual(cover.backgroundColor?.resolvedColor(with: window.traitCollection).cgColor.alpha, 1)
        let sheet = UIView(frame: window.bounds)
        window.addSubview(sheet)
        center.post(name: UIScene.didEnterBackgroundNotification, object: scene)
        XCTAssertTrue(window.subviews.last === cover)
        XCTAssertEqual(window.subviews.filter { $0 is SnapshotCover }.count, 1)
        center.post(name: UIScene.didActivateNotification, object: scene)
        XCTAssertNil(cover.superview)
        XCTAssertTrue(window.subviews.last === sheet)
        XCTAssertTrue(content.superview === window)
    }

    func testJapanBoundariesBeforeAfterAndMidnight() {
        XCTAssertNil(Topic.latest(at: Topic.origin))
        XCTAssertEqual(Topic.latest(at: morning.release.addingTimeInterval(-0.1)), Topic(day: 0, slot: .evening))
        XCTAssertEqual(Topic.latest(at: morning.release), morning)
        XCTAssertEqual(Topic.latest(at: evening.release.addingTimeInterval(-0.1)), morning)
        XCTAssertEqual(Topic.latest(at: evening.release), evening)
        XCTAssertEqual(Topic.latest(at: evening.release.addingTimeInterval(21600)), evening)
        XCTAssertEqual(Topic.next(at: evening.release), Topic(day: 2, slot: .morning))
        XCTAssertEqual(morning.dayKey, "2026-12-28")
        XCTAssertEqual(morning.cutoff.timeIntervalSince(morning.release), 43200)
        XCTAssertEqual(Topic(day: 5, slot: .morning).dayKey, "2027-01-01")
        XCTAssertEqual(Topic(day: 5, slot: .morning).firstYearPicture?.code, 11)
    }

    func testHistoryUsesTheCalendarDayShownOnDevice() throws {
        let tokyo = Topic.calendar.timeZone
        let pacific = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let next = Topic(day: morning.day + 1, slot: .morning)
        XCTAssertEqual(DateText.localDay(morning.release, timeZone: tokyo), DateText.localDay(evening.release, timeZone: tokyo))
        XCTAssertNotEqual(DateText.localDay(morning.release, timeZone: pacific), DateText.localDay(evening.release, timeZone: pacific))
        XCTAssertEqual(DateText.localDay(evening.release, timeZone: pacific), DateText.localDay(next.release, timeZone: pacific))
        let newYear = Topic(day: 5, slot: .morning).release
        XCTAssertEqual(DateText.localDay(newYear, timeZone: tokyo).year, 2027)
        XCTAssertEqual(DateText.localDay(newYear, timeZone: pacific).year, 2026)
    }

    func testHistorySearchMatchesAnswersDraftsAndDatesAndStopsWhenCanceled() async throws {
        let first = Topic(day: 0, slot: .morning)
        let next = first.other(.evening)
        let future = Topic(day: 1, slot: .morning)
        let pacific = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var journal = Journal()
        let old = try journal.save("Café", for: first, at: first.release)
        let recent = try journal.save("朝の一枚", for: first, at: first.release.addingTimeInterval(1))
        _ = try journal.save("Café", for: future, at: future.release)
        journal.drafts[next.id] = "下書き"
        func query(_ keyword: String, saved: Bool = false) -> HistoryQuery {
            HistoryQuery(latest: next, savedOnly: saved, keyword: keyword, answers: journal.answersByTopic,
                         drafts: journal.drafts, timeZone: pacific)
        }
        XCTAssertEqual(query("").entries.map(\.topic), [next, first])
        XCTAssertEqual(query("", saved: true).entries.map(\.recordID), [recent.id])
        let text = try await query("cafe", saved: true).matchingEntries()
        XCTAssertEqual(text.map(\.recordID), [old.id])
        let draft = try await query("下書き").matchingEntries()
        XCTAssertEqual(draft.map(\.topic), [next])
        let saved = try await query("下書き", saved: true).matchingEntries()
        XCTAssertTrue(saved.isEmpty)
        let key = try await query(first.dayKey).matchingEntries()
        XCTAssertEqual(key.map(\.topic), [next, first])
        let stamp = DateText.date(first.release, includeYear: true, timeZone: pacific)
        let local = try await query(stamp).matchingEntries()
        XCTAssertEqual(local.map(\.topic), [first])
        for digits in ["٢٧", "２７"] {
            let expected = [next, first].filter {
                $0.dayKey.contains(digits) ||
                DateText.date($0.release, includeYear: true, timeZone: pacific).localizedStandardContains(digits)
            }
            let found = try await query(digits).matchingEntries()
            XCTAssertEqual(found.map(\.topic), expected)
        }

        let gate = AsyncStream<Void>.makeStream()
        let request = query("朝")
        let pending = Task {
            for await _ in gate.stream {}
            return try await request.matchingEntries()
        }
        pending.cancel()
        gate.continuation.finish()
        do {
            _ = try await pending.value
            XCTFail("Canceled search returned results")
        } catch is CancellationError {}
    }

    func testHistoryMonthCountsLocalWritingDaysAndKeepsEveryAnswer() throws {
        let jan1 = Topic(day: 5, slot: .morning)
        let jan2 = Topic(day: 6, slot: .morning)
        var journal = Journal()
        _ = try journal.save("December", for: morning, at: evening.release)
        let first = try journal.save("Yesterday's photo", for: morning, at: jan1.release, id: "a")
        let second = try journal.save("Another", for: morning, at: jan1.release, publish: true, id: "b")
        let last = try journal.save("Today", for: jan1, at: jan1.other(.evening).release)
        journal.drafts[jan2.id] = "Draft"
        func january() -> HistoryMonth {
            HistoryMonth(journal: journal, selection: jan1.release, now: jan2.release, timeZone: Topic.calendar.timeZone)
        }
        XCTAssertEqual(january().records.count, 1)
        XCTAssertEqual(january().records[jan1.midnight], [last, second, first])
        XCTAssertNil(january().records[jan2.midnight])
        try journal.delete(last)
        XCTAssertEqual(january().records[jan1.midnight]?.first, second)
        try journal.delete(second)
        try journal.delete(first)
        XCTAssertTrue(january().records.isEmpty)
        XCTAssertEqual(january().prompts, [jan1.other(.evening), jan1])
    }

    func testHistorySearchUsesLocalDatesThroughoutTheFirstYear() async throws {
        let latest = Topic(day: 364, slot: .evening)
        func query(_ keyword: String, in zone: TimeZone = Topic.calendar.timeZone) -> HistoryQuery {
            HistoryQuery(latest: latest, savedOnly: false, keyword: keyword, answers: [:], drafts: [:], timeZone: zone)
        }
        let all = query("").entries
        XCTAssertEqual(all.count, 730)
        XCTAssertEqual(all.first?.topic.number, 730)
        XCTAssertEqual(all.last?.topic.number, 1)
        let none = try await query("日付にも回答にもない").matchingEntries()
        XCTAssertTrue(none.isEmpty)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        formatter.setLocalizedDateFormatFromTemplate("yMMMdEEE")
        let pacific = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for zone in [Topic.calendar.timeZone, pacific, Topic.calendar.timeZone] {
            formatter.timeZone = zone
            for topic in [morning, latest] {
                let date = formatter.string(from: topic.release)
                let expected = all.filter { formatter.string(from: $0.topic.release).localizedStandardContains(date) }
                let found = try await query(date, in: zone).matchingEntries()
                XCTAssertEqual(found, expected)
            }
        }
    }

    func testHistoryMonthBoundsAndReleasesAcrossNewYear() {
        let newYear = Topic(day: 5, slot: .morning)
        func month(_ selection: Date?, _ now: Date) -> HistoryMonth {
            HistoryMonth(journal: Journal(), selection: selection, now: now, timeZone: Topic.calendar.timeZone)
        }
        let january = month(nil, newYear.release)
        XCTAssertEqual(january.days.count, 31)
        XCTAssertEqual(january.leadingSpaces, 4)
        XCTAssertEqual(january.selected, newYear.midnight)
        XCTAssertEqual(january.prompts, [newYear])
        XCTAssertEqual(january.previous, Topic(day: 4, slot: .morning).midnight)
        XCTAssertNil(january.next)
        let december = month(january.previous, newYear.release)
        XCTAssertEqual(december.next, newYear.midnight)
        XCTAssertNil(december.previous)
        XCTAssertEqual(december.available?.lowerBound, Topic.origin)
        XCTAssertEqual(month(.distantPast, newYear.release).selected, Topic.origin)
        XCTAssertEqual(month(.distantFuture, newYear.release).selected, newYear.midnight)
        XCTAssertTrue(month(nil, newYear.release.addingTimeInterval(-1)).prompts.isEmpty)
        XCTAssertTrue(month(nil, Topic.origin.addingTimeInterval(-1)).prompts.isEmpty)
    }

    func testHistoryMonthFollowsLocalMidnightAndDaylightSaving() throws {
        let pacific = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let newYear = Topic(day: 5, slot: .morning)
        var journal = Journal()
        _ = try journal.save("December here", for: evening, at: newYear.release)
        let local = HistoryMonth(journal: journal, selection: nil, now: newYear.release, timeZone: pacific)
        XCTAssertEqual(local.calendar.component(.month, from: local.selected), 12)
        XCTAssertEqual(local.records[local.selected]?.first?.topic, evening)
        XCTAssertEqual(local.prompts, [newYear, Topic(day: 4, slot: .evening)])
        for day in ["2027-03-14", "2027-11-07", "2028-02-29"] {
            let current = try XCTUnwrap(Topic(dayKey: day, slot: .evening))
            let month = HistoryMonth(journal: journal, selection: current.release,
                                     now: current.release.addingTimeInterval(86400), timeZone: pacific)
            let next = Topic(day: current.day + 1, slot: .morning)
            XCTAssertEqual(month.prompts, [next, current])
            XCTAssertEqual(month.days.count, day.hasSuffix("29") ? 29 : day.hasPrefix("2027-03") ? 31 : 30)
            XCTAssertTrue(month.days.allSatisfy { month.calendar.startOfDay(for: $0) == $0 })
        }
    }

    func testPrivacyLinkUsesTheAppLanguageWithoutSendingItToThePhotoServer() {
        let url = PhotoClient.privacyURL
        XCTAssertEqual(url.host, PhotoClient.origin.host)
        XCTAssertEqual(url.path, "/privacy.html")
        XCTAssertEqual(url.fragment, Bundle.main.preferredLocalizations.first)
        XCTAssertNil(url.query)
    }

    func testLocalizedCopyCoversEveryKeyAndPhoto() throws {
        let root = try XCTUnwrap(Bundle.main.resourceURL)
        func strings(_ language: String, _ table: String) throws -> [String: String] {
            let file = root.appending(path: "\(language).lproj/\(table).strings")
            return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: file))
        }
        func formats(_ text: String) -> [String] {
            text.matches(of: #/%(?:ld|@|.)/#).map { String($0.output) }
        }

        let keys = Set(try strings("ja", "Localizable").keys)
        let languages = Set(Bundle.main.localizations).subtracting(["Base"])
        XCTAssertEqual(languages, ["ar", "de", "en", "es", "fr", "id", "it", "ja", "ko", "pt", "th", "vi", "zh-Hans", "zh-Hant"])
        for language in languages {
            let labels = try strings(language, "Localizable")
            let info = try strings(language, "InfoPlist")
            XCTAssertEqual(Set(labels.keys), keys, language)
            XCTAssertEqual(info["CFBundleDisplayName"], labels["写真でひとこと"], language)
            for controls in [
                ["お題", "みんなの投稿", "お題一覧"],
                ["すべてのお題", "書いたもの", "カレンダー"],
                ["前の月", "次の月"],
                ["お題だけを送る", "ひとこと付きで共有", "作例を送る", "公開する"],
                ["笑った", "笑った作品", "届いた笑い"],
                ["おすすめ", "新着", "笑った作品", "代表作"],
                ["みんなの投稿", "同じお題の投稿者", "自分だけ"],
                ["この投稿に国旗を付ける", "国旗を外す", "公開を取り消す"],
                ["匿名で代表作にする", "選んだ作品と公開名を表示", "代表作と公開名を外す", "すべて外す"],
                ["公開を取り消す", "ひとことを削除", "公開した投稿と反応を削除", "すべての記録を削除"]
            ] {
                let names = try controls.map { try XCTUnwrap(labels[$0], "\(language) \($0)") }
                XCTAssertEqual(Set(names).count, controls.count, "\(language) \(names)")
            }
            for (message, control) in [
                ("朝と夕方は別のお題です。下書きや「自分だけ」では、ほかの人の投稿は読めません。", "自分だけ"),
                ("以前の「輪」のメンバーには、今も見える場合があります。「みんなの投稿」には載りません。", "みんなの投稿"),
                ("端末に保存しました。公開できたか確認してください。", "公開状態を確認"),
                ("「お題一覧」で前のお題を探したり、下書きの続きを書いたりできます。", "お題一覧"),
                ("「お題だけを共有」では写真とリンクを送れます。「ひとこと付きで共有」なら、自分のひとことも入ります。どちらもアプリ内の公開範囲は変わりません。", "お題だけを送る"),
                ("「お題だけを共有」では写真とリンクを送れます。「ひとこと付きで共有」なら、自分のひとことも入ります。どちらもアプリ内の公開範囲は変わりません。", "ひとこと付きで共有"),
                ("週末のお題を先に見て、金曜の朝9時（日本時間）までに一票。", "おすすめ"),
                ("予約を確認できませんでした。", "予約を確認し直す"),
                ("%ld件中%ld件の予約を確認しました。", "予約を確認し直す"),
                ("古い通知の予約が残っています。予約を更新してください。", "予約を確認し直す")
            ] {
                let text = try XCTUnwrap(labels[message], language)
                let name = try XCTUnwrap(labels[control], language)
                XCTAssertTrue(text.contains(name), "\(language) \(text) — \(name)")
            }
            let descriptions = Picture.deck.compactMap { labels[$0.alt] }
            XCTAssertEqual(Set(descriptions).count, Picture.deck.count, language)
            let locale = Locale(identifier: language)
            let region = try XCTUnwrap(PostFlag("JP")).name(in: locale)
            let template = try XCTUnwrap(labels["投稿時の接続元（推定）　%@"])
            XCTAssertTrue(String(format: template, locale: locale, region).contains(region), language)
            for (key, value) in labels {
                XCTAssertFalse(value.clean.isEmpty, "\(language) \(key)")
                XCTAssertEqual(formats(key), formats(value), "\(language) \(key)")
            }
        }
    }

    func testFirstYearPreservesOriginalScheduleAndStartsANewCatalogAfterDay365() {
        let original = [
            1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 19, 24, 35, 16,
            23, 22, 13, 14, 31, 20, 17, 42, 25, 34, 43, 38, 39, 32, 21, 66,
            45, 54, 49, 48, 41, 64, 57, 36, 27, 50, 61, 18, 51, 30, 33, 46,
            59, 68, 47, 52, 15, 58, 63, 56, 65, 62, 71, 70, 67, 44, 69, 60
        ]
        let year = Topic.scheduled(at: Topic.origin, count: 730, enabled: [.morning, .evening])
        XCTAssertEqual(year.prefix(original.count).compactMap(\.firstYearPicture?.code), original)
        XCTAssertEqual(year.last?.dayKey, "2027-12-26")
        XCTAssertEqual(year.last?.slot, .evening)
        XCTAssertTrue(year.allSatisfy { $0.firstYearPicture?.id == $0.id })

        let next = Topic.next(at: Topic(day: 364, slot: .evening).release)
        XCTAssertEqual(next, Topic(day: 365, slot: .morning))
        XCTAssertEqual(next.photoYear, 2)
        XCTAssertEqual(next.photoIndex, 0)
        XCTAssertNil(next.firstYearPicture)
        XCTAssertEqual(Topic(day: 730, slot: .morning).photoYear, 3)
    }

    func testEveryImageIsDecodableAndHasMatchingDescription() throws {
        XCTAssertEqual(Picture.deck.count, 730)
        XCTAssertEqual(Set(Picture.deck.map(\.code)).count, 730)
        var photos = Set<Data>()
        for number in 1...730 {
            try autoreleasepool {
                let topic = Topic(day: (number - 1) / 2, slot: number.isMultiple(of: 2) ? .evening : .morning)
                let picture = try XCTUnwrap(topic.firstYearPicture)
                let url = try PhotoFixtures.url(picture)
                XCTAssertNil(Bundle.main.url(forResource: picture.file, withExtension: "webp", subdirectory: "Topics"))
                XCTAssertEqual(url.pathExtension, "webp")
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                XCTAssertTrue(picture.matches(data), topic.id)
                XCTAssertTrue(photos.insert(data).inserted, url.lastPathComponent)
                let image = try XCTUnwrap(UIImage(data: data), url.lastPathComponent)
                XCTAssertGreaterThanOrEqual(image.size.width, 700)
                XCTAssertGreaterThanOrEqual(image.size.height, 520)
                XCTAssertGreaterThan(picture.alt.count, 8, picture.file)
                XCTAssertEqual(picture.code, Picture.deck[number - 1].code)
            }
        }
    }

    func testNotificationIdentifiersAreCanonicalAndRejectMalformedPayloads() {
        for value in ["-1.18", "+2.18", "1.-9", "1.09", "01.9", "..9", "1.18.", "0.19", "366000.18", "🍏"] {
            XCTAssertNil(Topic(id: value))
        }
        XCTAssertEqual(Topic(id: morning.id), morning)
        XCTAssertEqual(Topic(id: evening.id), evening)
    }

    func testRollingWindowAndSingleSlot() {
        let all = Topic.scheduled(at: morning.release, count: 56, enabled: [.morning, .evening])
        XCTAssertEqual(all.first, evening)
        XCTAssertEqual(all.last, Topic(day: 29, slot: .morning))
        XCTAssertEqual(all.count, 56)
        XCTAssertEqual(Set(all).count, all.count)
        let mornings = Topic.scheduled(at: morning.release, count: 56, enabled: [.morning])
        XCTAssertTrue(mornings.allSatisfy { $0.slot == .morning && $0.release > morning.release })
        XCTAssertEqual(mornings.last?.day, 57)
        XCTAssertTrue(Topic.scheduled(at: Date(), count: 56, enabled: []).isEmpty)
    }

    func testCalendarRequestsRemainInJapanTime() throws {
        let all = Topic.scheduled(at: Date(), count: 56, enabled: Set(Slot.allCases))
        for topic in all {
            var when = Topic.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: topic.release)
            when.calendar = Topic.calendar
            when.timeZone = Topic.calendar.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            let date = try XCTUnwrap(trigger.nextTriggerDate())
            XCTAssertEqual(date.timeIntervalSince(topic.release), 0, accuracy: 0.001)
        }
    }

    func testReminderUsesSavedDaysAndStopsPredictingAfterTomorrow() throws {
        let seventh = Topic(day: 7, slot: .morning)
        let now = seventh.release
        var journal = Journal()
        func title(_ topic: Topic) -> String {
            ReminderStreak(journal: journal, now: now, timeZone: Topic.calendar.timeZone).title(for: topic)
        }
        journal.drafts[seventh.id] = "Not saved"
        XCTAssertEqual(title(seventh), L("お題が届きました"))
        for day in 1...6 {
            _ = try journal.save("Private", for: morning, at: Topic(day: day, slot: .morning).release)
        }
        _ = try journal.save("Another", for: evening, at: Topic(day: 6, slot: .evening).release)
        XCTAssertEqual(title(seventh), L("🔥 昨日まで%ld日連続！", 6))
        XCTAssertEqual(title(seventh.other(.evening)), L("あとひとことで%ld日連続！", 7))
        let tomorrow = Topic(day: 8, slot: .morning)
        XCTAssertEqual(title(tomorrow), L("お題が届きました"))
        let saved = try journal.save("Personal", for: morning, at: now)
        XCTAssertEqual(title(seventh.other(.evening)), L("🎉 %ld日連続達成！", 7))
        XCTAssertEqual(title(tomorrow), L("昨日まで%ld日連続。今日はどう書く？", 7))
        XCTAssertEqual(title(Topic(day: 9, slot: .evening)), L("お題が届きました"))
        try journal.delete(saved)
        XCTAssertEqual(title(seventh.other(.evening)), L("あとひとことで%ld日連続！", 7))
        XCTAssertEqual(title(tomorrow), L("お題が届きました"))
    }

    func testReminderRestartsAfterGapAndRotatesEachKindOfTitle() throws {
        var journal = Journal()
        _ = try journal.save("Before gap", for: morning, at: morning.release)
        var variations = Set<String>()
        for day in 3...6 {
            let today = Topic(day: day, slot: .morning)
            _ = try journal.save("Saved", for: morning, at: today.release)
            let streak = ReminderStreak(journal: journal, now: today.release, timeZone: Topic.calendar.timeZone)
            let tomorrow = Topic(day: day + 1, slot: .morning)
            if day == 3 {
                XCTAssertEqual(streak.title(for: today.other(.evening)), L("お題が届きました"))
                XCTAssertEqual(streak.title(for: tomorrow.other(.evening)), L("今日も書けば%ld日連続！", 2))
                continue
            }
            for topic in [today.other(.evening), tomorrow, tomorrow.other(.evening)] {
                let title = streak.title(for: topic)
                XCTAssertNotEqual(title, L("お題が届きました"))
                variations.insert(title.filter { !$0.isNumber })
                XCTAssertEqual(title, streak.title(for: topic))
            }
        }
        XCTAssertEqual(variations.count, 9)
    }

    func testReminderFollowsLocalDaysAcrossDSTAndTokyoDateChange() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for date in ["2027-03-14", "2027-11-07"] {
            let today = try XCTUnwrap(Topic(dayKey: date, slot: .evening))
            var journal = Journal()
            for day in [today.day - 1, today.day] {
                _ = try journal.save("Private", for: morning, at: Topic(day: day, slot: .evening).release)
            }
            let next = Topic(day: today.day + 1, slot: .morning)
            let streak = ReminderStreak(journal: journal, now: today.release, timeZone: zone)
            XCTAssertEqual(streak.title(for: next), L("今日も書いて%ld日連続！", 2))
            XCTAssertEqual(streak.title(for: next.other(.evening)), L("昨日まで%ld日連続。今日の一枚は？", 2))
        }
    }

    @MainActor
    func testPhotoNotificationsDescribeThePhotoEvenWithoutAnAttachment() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        for (topic, photo) in [(morning, true), (evening, false), (Topic(day: 32, slot: .morning), false), (Topic(day: 364, slot: .evening), true)] {
            try? FileManager.default.removeItem(at: url)
            let content = try Reminders.content(for: topic, photo: photo ? try PhotoFixtures.photo(topic) : nil, temporaryFile: url)
            XCTAssertEqual(content.body, topic.photoDescription)
            XCTAssertEqual(content.attachments.isEmpty, !photo)
            if photo {
                XCTAssertTrue(try Data(contentsOf: url).starts(with: [0xff, 0xd8, 0xff]))
                XCTAssertNotNil(UIImage(contentsOfFile: url.path()))
            }
            XCTAssertEqual(Reminders.isCurrent(content, for: topic), photo)
        }
    }

    @MainActor
    func testReminderWithAnOldCaptionNeedsAnUpdate() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let content = try Reminders.content(for: morning, photo: try PhotoFixtures.photo(morning), temporaryFile: url)
        XCTAssertTrue(Reminders.isCurrent(content, for: morning))
        let title = L("あとひとことで%ld日連続！", 7)
        XCTAssertFalse(Reminders.isCurrent(content, for: morning, title: title))
        content.title = title
        XCTAssertTrue(Reminders.isCurrent(content, for: morning, title: title))
        XCTAssertFalse(Reminders.isCurrent(content, for: morning))
        content.title = L("お題が届きました")
        content.body = "この写真に、ひとこと。"
        XCTAssertFalse(Reminders.isCurrent(content, for: morning))
        content.body = morning.photoDescription
        content.userInfo["language"] = "old"
        XCTAssertFalse(Reminders.isCurrent(content, for: morning))
    }

    func testRoutineReminderStatesNeedNoWarning() {
        let topics = Topic.scheduled(at: morning.release, count: 56, enabled: Set(Slot.allCases))
        let pending = Dictionary(uniqueKeysWithValues: topics.map { ($0.id, true) })
        let ready = ReminderStatus.verify(topics, pending: pending)
        XCTAssertEqual(ready, .scheduled)
        XCTAssertNil(ready.warning)
        XCTAssertNil(ReminderStatus.off.warning)
        XCTAssertNil(ReminderStatus.checking.warning)
        XCTAssertNil(ReminderStatus.off.detail)
        let stages: [ReminderStatus] = [.checking, .scheduling, .preparingPhotos, .scheduled]
        XCTAssertEqual(Set(stages.compactMap(\.detail)).count, stages.count)
        XCTAssertTrue(stages.allSatisfy { $0.warning == nil })
        XCTAssertEqual(ReminderStatus.missingPhotos.detail, ReminderStatus.missingPhotos.warning)
    }

    func testReminderWarningsDistinguishFailures() {
        XCTAssertEqual(ReminderStatus.denied.warning, L("端末の設定で通知を許可してください。"))
        XCTAssertEqual(ReminderStatus.unavailable.warning, L("予約を確認できませんでした。"))
        XCTAssertEqual(ReminderStatus.missingPhotos.warning, L("一部は写真なしで届きます。"))
        let pending = [morning.id: true, evening.id: true, "0.9": true]
        let extra = ReminderStatus.verify([morning, evening], pending: pending)
        XCTAssertEqual(extra.warning, L("古い通知の予約が残っています。予約を更新してください。"))
        XCTAssertEqual(ReminderStatus.incomplete(1, 2).warning, L("%ld件中%ld件の予約を確認しました。", 2, 1))
    }

    func testMissingOrWrongReservationIsNotCountedAsScheduled() {
        let topics = [morning, evening]
        XCTAssertEqual(ReminderStatus.verify(topics, pending: [:]), .incomplete(0,2))
        XCTAssertEqual(ReminderStatus.verify(topics, pending: [morning.id: true, "0.18": true]), .incomplete(1,2))
        XCTAssertEqual(ReminderStatus.verify(topics, pending: [morning.id: true, evening.id: false]), .missingPhotos)
        XCTAssertEqual(ReminderStatus.verify([], pending: [:]), .off)
        XCTAssertEqual(ReminderStatus.verify([], pending: [morning.id: true]), .unavailable)
    }
}

final class RecordTests: XCTestCase {
    let a = Topic(day: 1, slot: .morning)
    let b = Topic(day: 1, slot: .evening)

    private func location() throws -> URL {
        let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: path) }
        return path
    }

    func testCachedRecordsFollowCopiesAndNestedMutationsWithoutChangingFileFormat() throws {
        let file = JournalFile(directory: try location())
        var book = Journal()
        let record = try book.save(#"「"records":{}」"#, for: a, at: a.release, id: "records")
        let second = try book.save("笑った", for: a, at: a.release, id: "z")
        let link = Publication(state: .visible, post: UUID().uuidString)
        try book.setPublication(link, for: record)
        try file.write(book)
        let first = try file.load()
        XCTAssertEqual(first.answers(for: a).map(\.id), [second.id, record.id])
        XCTAssertEqual(first.publishedTopics, [a])
        XCTAssertTrue(first.hasPublishedAnswer(for: a))
        var edited = first
        for value in [#""records":{}"#, "🙂\n\"\\", "次の案"] {
            edited.drafts[b.id] = value
            try file.write(edited)
            let decoded = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: file.url))
            XCTAssertEqual(decoded, edited)
            XCTAssertEqual(decoded.records[record.id]?.publication, link)
        }
        edited.records[record.id]?.publication?.state = .held
        XCTAssertTrue(edited.publishedTopics.isEmpty)
        XCTAssertTrue(edited.published.isEmpty)
        XCTAssertFalse(edited.hasPublishedAnswer(for: a))
        XCTAssertEqual(first.publishedTopics, [a])
        XCTAssertEqual(first.published.first?.publication, link)
        try file.write(edited)
        XCTAssertEqual(try file.load(), edited)
        try edited.delete(second)
        XCTAssertEqual(edited.answers(for: a).map(\.id), [record.id])
        try edited.delete(record)
        XCTAssertNil(edited.fastest)
        try file.write(edited)
        XCTAssertEqual(try file.load(), edited)
        XCTAssertFalse(try String(contentsOf: file.url, encoding: .utf8).contains(link.ticket))
    }

    func testSnapshotKeepsDraftRevisionSeparateFromTheJournal() throws {
        let file = JournalFile(directory: try location())
        var book = Journal()
        book.drafts[a.id] = "ひとつめ"
        try JSONEncoder().encode(book).write(to: file.url)
        let legacy = try file.read()
        XCTAssertNil(legacy.revision)
        XCTAssertEqual(legacy.journal, book)
        let revision = try file.write(book)
        let data = try Data(contentsOf: file.url)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: data), book)
        XCTAssertEqual(try file.read().revision?.id, revision.id)
        try file.writeDraft("書きかけ", for: a, revision: revision)
        let pending = try file.read()
        XCTAssertEqual(pending.revision?.editing, a)
        XCTAssertEqual(pending.journal.drafts, [a.id: "書きかけ"])
        let sidecar = try Data(contentsOf: file.draftURL)
        let next = try file.write(book)
        XCTAssertNotEqual(next.id, revision.id)
        try sidecar.write(to: file.draftURL)
        XCTAssertEqual(try file.load(), book)
        XCTAssertNil(try file.read().revision?.editing)
    }

    func testFirstOpenPersistsAndDeletionRemovesPersonalBest() throws {
        let file = JournalFile(directory: try location())
        var book = try file.load()
        book.open(a, at: a.release)
        book.drafts[a.id] = "下書き"
        try file.write(book)
        book = try file.load()
        XCTAssertEqual(book.drafts[a.id], "下書き")
        book.open(a, at: a.release.addingTimeInterval(52))
        let one = try book.save("　まだ、朝だった。　", for: a, at: a.release.addingTimeInterval(80))
        XCTAssertEqual(one.seconds, 80)
        XCTAssertEqual(one.text, "まだ、朝だった。")
        XCTAssertNil(book.drafts[a.id])
        book.open(b, at: b.release)
        let two = try book.save("きょうは長かった", for: b, at: b.release.addingTimeInterval(10))
        XCTAssertEqual(book.fastest, two)
        try file.write(book)
        book = try file.load()
        XCTAssertEqual(book.fastest, two)
        XCTAssertEqual(book.answers(for: a).first, one)
        try book.delete(two)
        XCTAssertEqual(book.fastest, one)
        try file.write(book)
        XCTAssertEqual(try file.load().records.count, 1)
    }

    func testLateSubmissionsAndRepeatedSaveAreSeparateFromRelease() throws {
        var book = Journal()
        XCTAssertThrowsError(try book.save("まだ", for: b, at: a.release))
        XCTAssertEqual(book.records.count, 0)
        let item = try book.save("今から出ます", for: a, at: b.release.addingTimeInterval(86400))
        XCTAssertEqual(item.topic.id, a.id)
        let another = try book.save("別の答え", for: a, at: item.saved.addingTimeInterval(30))
        XCTAssertNotEqual(item.id, another.id)
        XCTAssertEqual(book.answers(for: a), [another, item])
        XCTAssertEqual(item.deliveries, [:])
    }

    func testUpgradeAndMultipleCaptionsPreserveOriginalPublicationAndNextDraft() throws {
        let file = JournalFile(directory: try location())
        var book = Journal()
        var old = try book.save("朝です", for: a, at: a.release)
        old.publication = Publication(state: .visible, post: UUID().uuidString)
        book.version = 1
        book.records = [a.id: old]
        book.opened[a.id] = a.release
        try file.write(book)
        book = try file.load()
        XCTAssertEqual(book.version, 2)
        XCTAssertEqual(book.records[old.id], old)
        book.open(a, at: b.release)
        let second = try book.save("夜でした", for: a, at: b.release.addingTimeInterval(7), publish: true)
        XCTAssertEqual(second.seconds, 7)
        XCTAssertTrue(book.isLastPublished(old))
        try book.setPublication(Publication(state: .visible, post: UUID().uuidString), for: second)
        XCTAssertFalse(book.isLastPublished(old))
        let third = try book.save("自分用", for: a, at: b.release.addingTimeInterval(10))
        book.drafts[a.id] = "次の案"
        try file.write(book)
        book = try file.load()
        XCTAssertEqual(book.published.count, 2)
        try book.delete(second)
        XCTAssertTrue(book.isLastPublished(old))
        XCTAssertEqual(book.answers(for: a), [third, old])
        try book.setPublication(nil, for: old)
        XCTAssertFalse(book.hasPublishedAnswer(for: a))
        XCTAssertEqual(book.drafts[a.id], "次の案")
    }

    func testSixtyGraphemesAndBoundaries() throws {
        let line = String(repeating: "👨‍👩‍👧‍👦", count: 60)
        XCTAssertEqual(try line.checkedCaption(forPublic: true), line)
        XCTAssertThrowsError(try (line + "あ").checkedCaption())
        XCTAssertThrowsError(try " 　".checkedCaption())
        for caption in ["1\n2", "1\t2", "1\u{200b}2"] {
            XCTAssertThrowsError(try caption.checkedCaption()) { error in
                XCTAssertEqual(error.localizedDescription, Problem.invalid.localizedDescription)
            }
        }
        XCTAssertThrowsError(try "\u{200b}".checkedCaption())
        for content in ["０９０−００００−００００", "abc@example.test", "https://example.test", "死ね"] {
            XCTAssertThrowsError(try content.checkedCaption(forPublic: true))
        }
        XCTAssertEqual(try "123456789".checkedCaption(), "123456789")
    }

    func testInterruptedPublicationDoesNotAttachToNewCaption() throws {
        var book = Journal()
        let item = try book.save("会議は長い", for: a, at: a.release, publish: true)
        XCTAssertEqual(item.publication?.state, .pending)
        try book.delete(item)
        let new = try book.save("会議が終わった", for: a, at: b.release)
        XCTAssertThrowsError(try book.setPublication(item.publication, for: item))
        XCTAssertThrowsError(try book.delete(item))
        XCTAssertEqual(book.answers(for: a).first, new)
        XCTAssertNil(new.publication)
    }

    func testBuildOneUpgradeCannotPublishPreviousGroupOrDraft() throws {
        var book = Journal()
        var old = try book.save("前の仲間だけ", for: a, at: a.release)
        old.deliveries = ["old": .shared, "second": .unconfirmed]
        book.records[old.id] = old
        book.drafts[b.id] = "下書き"
        book.hasJoined = true
        book.nickname = "会長"
        book.notifications = [.morning]
        let file = JournalFile(directory: try location())
        try file.write(book)
        let bytes = try Data(contentsOf: file.url)
        let raw = try XCTUnwrap(String(data: bytes, encoding: .utf8))
        XCTAssertFalse(raw.contains("publication"))
        XCTAssertFalse(raw.contains("worldActivity"))
        var upgraded = try file.load()
        XCTAssertEqual(upgraded, book)
        XCTAssertTrue(upgraded.hasLegacy)
        XCTAssertFalse(upgraded.usesWorld)
        upgraded.clearLegacy()
        try file.write(upgraded)
        let after = try file.load()
        XCTAssertEqual(after.answers(for: a).first?.text, old.text)
        XCTAssertEqual(after.answers(for: a).first?.deliveries, [:])
        XCTAssertEqual(after.drafts[b.id], "下書き")
        XCTAssertEqual(after.notifications, [.morning])
        XCTAssertFalse(after.hasLegacy)
        XCTAssertNil(after.answers(for: a).first?.publication)
    }

    @MainActor func testTypingChangesOnlyTheDraftAndSurvivesAnInterruptedSave() throws {
        let file = JournalFile(directory: try location())
        let model = Notebook(file: file)
        let first = try model.change { try $0.save("残す文", for: a, at: a.release, publish: true) }
        let initial = try Data(contentsOf: file.url)
        try model.saveDraft("つ", for: a)
        XCTAssertEqual(try Data(contentsOf: file.url), initial)
        XCTAssertEqual(try file.load().drafts[a.id], "つ")
        for text in ["つづき", "続き\n", "続き\n🌅", String(repeating: "あ", count: 61)] {
            try model.saveDraft(text, for: a)
            XCTAssertEqual(try Data(contentsOf: file.url), initial)
            let resumed = Notebook(file: file)
            XCTAssertEqual(resumed.journal.drafts[a.id], text)
            XCTAssertEqual(resumed.journal.records[first.id], first)
        }
        let old = try Data(contentsOf: file.draftURL)
        try model.saveDraft("別の下書き", for: b)
        try old.write(to: file.draftURL)
        XCTAssertEqual(try file.load().drafts, model.journal.drafts)
        try model.saveDraft("書き直し", for: b)
        try model.change { $0.notifications.insert(.morning) }
        XCTAssertEqual(try file.load(), model.journal)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.draftURL.path))
        try model.saveDraft("保存前", for: b)
        try model.saveDraft("決定", for: b)
        _ = try model.change { try $0.save("決定", for: b, at: b.release) }
        try old.write(to: file.draftURL)
        XCTAssertNil(try file.load().drafts[b.id])
        try model.saveDraft("", for: a)
        XCTAssertEqual(try file.load().drafts, [:])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.draftURL.path))
    }

    @MainActor func testTypingAfterRelaunchKeepsTheLastSnapshotUntilSwitchingTopics() throws {
        let file = JournalFile(directory: try location())
        var book = Journal()
        let saved = try book.save("残っている回答", for: a, at: a.release)
        try file.write(book)
        let first = Notebook(file: file)
        let snapshot = try Data(contentsOf: file.url)
        try first.saveDraft("か", for: a)
        let relaunched = Notebook(file: file)
        try relaunched.saveDraft("変換後", for: a)
        XCTAssertEqual(try Data(contentsOf: file.url), snapshot)
        XCTAssertEqual(try file.load().drafts[a.id], "変換後")
        try relaunched.saveDraft("別のお題", for: b)
        let afterSwitch = try file.load()
        XCTAssertEqual(afterSwitch.drafts, [a.id: "変換後", b.id: "別のお題"])
        XCTAssertEqual(afterSwitch.records[saved.id], saved)
        try relaunched.saveDraft("別のお題を訂正", for: b)
        try relaunched.saveDraft("", for: b)
        XCTAssertEqual(try file.load().drafts, [a.id: "変換後"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.draftURL.path))
    }

    @MainActor func testDraftWriteFailureDoesNotLoseExistingRecordsOrReplaceUnreadableDraft() throws {
        let file = JournalFile(directory: try location())
        let model = Notebook(file: file)
        try model.saveDraft("途中", for: a)
        try FileManager.default.createDirectory(at: file.draftURL, withIntermediateDirectories: false)
        XCTAssertThrowsError(try model.saveDraft("途中です", for: a))
        XCTAssertEqual(model.journal.drafts[a.id], "途中")
        try FileManager.default.removeItem(at: file.draftURL)
        try model.saveDraft("途中です", for: a)
        try model.finishDraft()
        XCTAssertEqual(try file.load(), model.journal)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.draftURL.path))
        try model.saveDraft("一", for: a)
        let broken = Data("truncated".utf8)
        try broken.write(to: file.draftURL)
        let reopened = Notebook(file: file)
        XCTAssertTrue(reopened.readError)
        XCTAssertThrowsError(try reopened.saveDraft("二", for: a))
        XCTAssertEqual(try Data(contentsOf: file.draftURL), broken)
    }

    @MainActor func testOpeningQueuesLinkAndNeverOverwritesUnreadJournal() async throws {
        let file = JournalFile(directory: try location())
        var book = Journal()
        book.drafts[a.id] = "残したい下書き"
        try file.write(book)
        let model = Notebook(file: file, deferred: true)
        XCTAssertThrowsError(try model.change { $0.drafts = [:] })
        model.receive(.prompt(b))
        XCTAssertNotNil(model.queued)
        await model.finishOpening()
        XCTAssertNil(model.queued)
        XCTAssertEqual(model.topic, b)
        XCTAssertEqual(model.journal.drafts[a.id], "残したい下書き")
        let broken = Data("broken".utf8)
        try broken.write(to: file.url)
        let recovery = Notebook(file: file, deferred: true)
        await recovery.finishOpening()
        XCTAssertTrue(recovery.readError)
        XCTAssertThrowsError(try recovery.change { $0.drafts = [:] })
        XCTAssertEqual(try Data(contentsOf: file.url), broken)
        recovery.receive(.notice(b))
        await recovery.retryOpening()
        XCTAssertTrue(recovery.readError)
        XCTAssertNotNil(recovery.queued)
        try file.write(book)
        await recovery.retryOpening()
        XCTAssertFalse(recovery.readError)
        XCTAssertFalse(recovery.opening)
        XCTAssertNil(recovery.queued)
        XCTAssertEqual(recovery.topic, b)
        XCTAssertEqual(recovery.journal.drafts[a.id], "残したい下書き")
        XCTAssertTrue(recovery.journal.notificationOpens.contains(b.id))
    }

    @MainActor func testReleaseKeepsCurrentPromptAndDraftUntilExplicitSelection() throws {
        let model = Notebook(file: JournalFile(directory: try location()))
        model.tick(a.release)
        model.topic = a
        try model.change { $0.drafts[a.id] = "書きかけ" }
        model.tick(b.release)
        XCTAssertEqual(model.topic, a)
        XCTAssertEqual(model.newPrompt, b)
        let tomorrow = Topic(day: 2, slot: .morning)
        model.tick(tomorrow.release)
        XCTAssertEqual(model.topic, a)
        XCTAssertEqual(model.newPrompt, tomorrow)
        model.topic = tomorrow
        XCTAssertNil(model.newPrompt)
        XCTAssertEqual(model.journal.drafts[a.id], "書きかけ")
    }

    @MainActor func testCorruptReadDoesNotOverwriteExistingData() throws {
        let file = JournalFile(directory: try location())
        let old = Data("partial".utf8)
        try old.write(to: file.url)
        let model = Notebook(file: file)
        XCTAssertTrue(model.readError)
        XCTAssertThrowsError(try model.change { $0.nickname = "テスト" })
        XCTAssertEqual(try Data(contentsOf: file.url), old)
    }

    @MainActor func testFailingWriteRollsBackChanges() throws {
        let dir = try location().appending(path: "new")
        let model = Notebook(file: JournalFile(directory: dir))
        XCTAssertFalse(model.readError)
        try Data([0]).write(to: dir)
        XCTAssertThrowsError(try model.change { $0.nickname = "テスト" })
        XCTAssertEqual(model.journal.nickname, "")
    }

    @MainActor func testNotificationDuringCompositionDoesNotLoseDraft() throws {
        let model = Notebook(file: JournalFile(directory: try location()))
        let first = Topic(day: 0, slot: .morning)
        let second = Topic(day: 0, slot: .evening)
        model.topic = first
        model.page = .compose(first)
        try model.change { $0.drafts[first.id] = "途中の言葉" }
        model.receive(.notice(second))
        XCTAssertEqual(model.topic, first)
        model.page = nil
        model.resumeEvent()
        XCTAssertEqual(model.topic, second)
        XCTAssertEqual(model.journal.drafts[first.id], "途中の言葉")
        XCTAssertEqual(model.journal.notificationOpens, [second.id])
    }
}
