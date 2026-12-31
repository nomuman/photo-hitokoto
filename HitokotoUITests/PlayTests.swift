import UIKit
import XCTest

@MainActor
final class PlayTests: XCTestCase {
    private let app = XCUIApplication()
    private let waitTime: TimeInterval = 25
    private let fixture = UUID().uuidString

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func open(_ language: String = "ja", locale: String = "ja_JP", size: UIContentSizeCategory? = nil, reader: Bool = false) {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HITOKOTO_TEST_JOURNAL"] = fixture
        #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
        app.launchEnvironment["HITOKOTO_TEST_BLOCKED_CAPTION"] = "Free gift"
        #endif
        if let size { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size.rawValue] }
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: waitTime))
        if !reader && app.buttons["shelf-picks"].exists { tap(app.tabBars.buttons.element(boundBy: 0)) }
    }

    private func show(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: waitTime), element.description)
        for _ in 0..<6 {
            if element.isHittable { return }
            let above = element.frame.midY < app.frame.midY
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: above ? 0.27 : 0.65))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: above ? 0.65 : 0.27))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        XCTAssertTrue(element.isHittable, element.description)
    }

    private func tap(_ element: XCUIElement) {
        show(element)
        element.tap()
    }

    private func button(_ label: String) { tap(app.buttons[label].firstMatch) }

    private func selectAudience(_ label: String) {
        button("audience")
        button(label)
    }

    private func enableFlag() -> XCUIElement {
        let choice = app.switches["show-flag"].firstMatch
        show(choice)
        XCTAssertEqual(choice.value as? String, "0")
        tap(choice.switches.firstMatch)
        let explanation = field("flag-explanation")
        XCTAssertTrue(explanation.waitForExistence(timeout: waitTime))
        XCTAssertEqual(choice.value as? String, "1")
        XCTAssertTrue(explanation.isHittable)
        return explanation
    }

    private func verifyVisibility(_ text: String) {
        let control = app.buttons["visibility"]
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true AND label CONTAINS %@", text),
            object: control
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 40), .completed, control.description)
    }

    private func picture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func field(_ key: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: key).firstMatch
    }

    private func verifySingleInput(_ field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let frame = field.frame
        let inputs = app.textFields.allElementsBoundByIndex + app.textViews.allElementsBoundByIndex + app.searchFields.allElementsBoundByIndex
        let identifiers = inputs.filter { $0.frame.intersects(frame) }.map(\.identifier)
        XCTAssertEqual(identifiers, [field.identifier], file: file, line: line)
    }

    private func verifyWritingInsets(_ input: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.frame
        let rect = input.frame
        XCTAssertEqual(rect.minX - screen.minX, 32, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(screen.maxX - rect.maxX, 32, accuracy: 0.5, file: file, line: line)
    }

    private func enterCaption(_ value: String) {
        button("write")
        let input = field("caption")
        tap(input)
        input.typeText(value)
        XCTAssertTrue(app.buttons["send"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
    }

    private func deleteAnswer(attachment: String, published: Bool = true) {
        button("more-record")
        button("ひとことを削除")
        let notice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "ほかのアプリで共有した画像や文章は残ります")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.alerts.buttons["キャンセル"].exists)
        XCTAssertEqual(notice.label.contains("このお題の投稿は読めなくなります"), published)
        picture(attachment)
        button("削除する")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
    }

    func testCaptionPersistsAndDeletesInHistory() {
        open()
        XCTAssertFalse(app.buttons["see-world"].exists)
        XCTAssertFalse(app.staticTexts["公開すると、このお題の投稿が読めます"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '次のお題は'")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["写真でひとこと"].exists)
        XCTAssertTrue(app.buttons["settings"].isHittable)
        XCTAssertFalse(app.buttons["weekly"].exists)
        XCTAssertFalse(app.buttons["page-menu"].exists)
        XCTAssertEqual(app.buttons["settings"].label, "設定")
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        XCTAssertGreaterThan(photo.frame.width, app.frame.width - 4)
        XCTAssertFalse(app.staticTexts["AIで作った写真"].exists)
        picture("01-Home")
        let caption = "前髪だけは守りたい。"
        enterCaption(caption)
        XCTAssertFalse(app.staticTexts["閉じても下書きが残ります"].exists)
        picture("02-Compose")
        button("send")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, caption)
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        XCTAssertFalse(app.buttons["world-visibility"].exists)
        XCTAssertFalse(app.staticTexts["AIで作った写真"].exists)
        XCTAssertLessThan(app.buttons["share-record"].frame.width, app.frame.width * 0.8)
        picture("03-Saved")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(app.staticTexts["locked-answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["locked-answer"].label, caption)
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertFalse(app.buttons["settings"].exists)
        XCTAssertFalse(app.buttons["practice"].exists)
        XCTAssertFalse(app.buttons["share-prompt"].exists)
        picture("05-Locked")
        app.terminate()
        open()
        XCTAssertEqual(app.staticTexts["answer"].label, caption)
        tap(app.tabBars.buttons["お題一覧"])
        XCTAssertTrue(app.segmentedControls.buttons["保存済み"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["お題一覧"].exists)
        picture("04-History")
        let picker = app.segmentedControls
        let all = picker.buttons["すべてのお題"]
        let saved = picker.buttons["保存済み"]
        let calendar = picker.buttons["カレンダー"]
        let menu = app.buttons["page-menu"]
        let controls = [all, saved, calendar, menu]
        let frames = controls.map(\.frame)
        for destination in [saved, calendar, all] {
            tap(destination)
            XCTAssertTrue(destination.isSelected)
            XCTAssertEqual(controls.map(\.frame), frames)
        }
        XCTAssertFalse(app.buttons["settings"].exists)
        button("page-menu")
        XCTAssertTrue(app.buttons["weekly"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["設定"].exists)
        picture("HistoryMenu")
        button("fastest")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        deleteAnswer(attachment: "Copy-DeletePrivate", published: false)
        app.terminate()
        open()
        XCTAssertTrue(app.buttons["write"].exists)
        XCTAssertFalse(app.staticTexts["answer"].exists)
    }

    func testCaptionKeepsBothInsetsWhenTyping() {
        open()
        button("write")
        let caption = field("caption")
        XCTAssertTrue(caption.waitForExistence(timeout: waitTime))
        XCTAssertEqual(caption.label, "ひとこと")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: waitTime))
        verifySingleInput(caption)
        verifyWritingInsets(caption)
        tap(caption)
        caption.typeText("ひ")
        XCTAssertEqual(caption.value as? String, "ひ")
        verifyWritingInsets(caption)
        let send = app.buttons["send"].frame
        XCTAssertEqual(app.frame.maxX - send.maxX, 20, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(send.height, 53.5)
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(send.maxY + 7.5, app.keyboards.firstMatch.frame.minY)
        }
        caption.typeText(XCUIKeyboardKey.return.rawValue)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(caption.value as? String, "ひ")
        verifyWritingInsets(caption)
    }

    func testArabicCaptionKeepsInsetsAndOriginalText() {
        open("ar", locale: "ar_EG")
        button("write")
        let caption = field("caption")
        tap(caption)
        verifyWritingInsets(caption)
        caption.typeText("ت")
        XCTAssertEqual(caption.value as? String, "ت")
        verifyWritingInsets(caption)
        caption.typeText("جربة")
        XCTAssertEqual(caption.value as? String, "تجربة")
        button("send")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, "تجربة")
    }

    func testMaximumTypeKeepsLongCaptionHintVisible() {
        open("id", locale: "id_ID", size: .accessibilityExtraExtraExtraLarge)
        button("write")
        let input = field("caption")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: waitTime))
        XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
        XCTAssertEqual(input.label, "Satu kalimat")
        XCTAssertTrue(input.isHittable)
        verifyWritingInsets(input)
        XCTAssertGreaterThanOrEqual(input.frame.minY, app.navigationBars.firstMatch.frame.maxY)
        XCTAssertLessThan(input.frame.maxY, keyboard.frame.minY)
        picture("LargestType-Hint")
        input.typeText("Coba")
        XCTAssertEqual(input.value as? String, "Coba")
        verifyWritingInsets(input)
        XCTAssertEqual(app.buttons["audience"].value as? String, "Hanya saya")
        XCTAssertTrue(app.buttons["send"].isHittable)
        button("send")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, "Coba")
    }

    func testMaximumTypeCanCorrectAndSaveCaption() {
        open(size: .accessibilityExtraExtraExtraLarge)
        let answer = String(repeating: "a", count: 60)
        enterCaption(answer + "b")
        let input = field("caption")
        let warning = app.staticTexts["excess-characters"]
        let send = app.buttons["send"]
        XCTAssertTrue(warning.waitForExistence(timeout: waitTime))
        XCTAssertTrue(warning.isHittable)
        XCTAssertFalse(send.isEnabled)
        XCTAssertTrue(input.isHittable)
        verifyWritingInsets(input)
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(warning.frame.maxY, app.keyboards.firstMatch.frame.minY)
        }
        picture("LargestType-Limit")
        input.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(warning.waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(input.value as? String, answer)
        verifyWritingInsets(input)
        XCTAssertTrue(app.buttons["audience"].isHittable)
        XCTAssertTrue(send.isEnabled && send.isHittable)
        picture("LargestType-Corrected")
        button("send")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, answer)
        tap(app.tabBars.buttons["お題一覧"])
        let search = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", "search")).firstMatch
        if search.exists { verifyLargestTypeSearch(search) }
    }

    private func verifyLargestTypeSearch(_ search: XCUIElement) {
        tap(search)
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history-'")).firstMatch
        let keyboard = app.keyboards.firstMatch
        let onscreen = keyboard.waitForExistence(timeout: 3)
        let firstID = first.identifier
        let searchFrame = search.frame
        let rowTop = first.frame.minY
        let rowOffset = rowTop - searchFrame.minY
        search.typeText("2")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "2"), object: search)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: waitTime), .completed)
        if onscreen { XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime)) }
        XCTAssertEqual(first.identifier, firstID)
        XCTAssertEqual(search.frame.height, searchFrame.height, accuracy: 1)
        XCTAssertEqual(search.frame.width, searchFrame.width, accuracy: 1)
        XCTAssertEqual(first.frame.minY - search.frame.minY, rowOffset, accuracy: 1)
        search.typeText(XCUIKeyboardKey.delete.rawValue)
        if onscreen { XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime)) }
        XCTAssertEqual((search.value as? String) ?? "", "")
        XCTAssertEqual(first.frame.minY - search.frame.minY, rowOffset, accuracy: 1)

        let empty = app.staticTexts["見つかりませんでした"]
        let suffix = "3141592653589793238462"
        search.typeText("2" + suffix)
        XCTAssertTrue(empty.waitForExistence(timeout: waitTime))
        XCTAssertEqual(search.value as? String, "2" + suffix)
        if onscreen {
            XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
            XCTAssertLessThanOrEqual(empty.frame.maxY, keyboard.frame.minY)
        }
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: suffix.count))
        XCTAssertTrue(first.waitForExistence(timeout: waitTime))
        XCTAssertEqual(search.value as? String, "2")
        XCTAssertEqual(first.identifier, firstID)
        XCTAssertEqual(first.frame.minY, rowTop, accuracy: 1)
        XCTAssertEqual(search.frame.minY, searchFrame.minY, accuracy: 1)
        search.typeText(XCUIKeyboardKey.delete.rawValue)
        search.typeText("zxy")
        XCTAssertTrue(empty.waitForExistence(timeout: waitTime))
        if onscreen {
            XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
            XCTAssertLessThanOrEqual(empty.frame.maxY, keyboard.frame.minY)
        }
        button("検索欄をクリア")
        XCTAssertTrue(first.waitForExistence(timeout: waitTime))
        XCTAssertEqual(first.identifier, firstID)
        XCTAssertEqual(search.frame.minY, searchFrame.minY, accuracy: 1)
        XCTAssertEqual(first.frame.minY - search.frame.minY, rowOffset, accuracy: 1)
    }

    func testComposerReturnsWithDraftAfterBackgrounding() {
        open()
        enterCaption("Tomorrow")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: waitTime))
        app.activate()
        let draft = field("caption")
        XCTAssertTrue(draft.waitForExistence(timeout: waitTime))
        XCTAssertEqual(draft.value as? String, "Tomorrow")
        button("閉じる")
        XCTAssertTrue(app.staticTexts["Tomorrow"].waitForExistence(timeout: waitTime))
    }

    func testDraftSurvivesRelaunchAndDefaultsToPrivate() {
        open()
        enterCaption("Tomorrow")
        picture("Hint-Before")
        button("hint-open")
        let prompt = field("hint-question")
        XCTAssertTrue(prompt.waitForExistence(timeout: waitTime))
        let next = app.buttons["hint-next"]
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: waitTime))
        let first = field("hint-question").label
        XCTAssertFalse(first.isEmpty)
        picture("Hint-After")
        button("hint-next")
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: waitTime))
        XCTAssertNotEqual(first, field("hint-question").label)
        XCTAssertEqual(field("caption").value as? String, "Tomorrow")
        button("hint-close")
        XCTAssertTrue(prompt.waitForNonExistence(timeout: waitTime))
        let caption = field("caption")
        XCTAssertEqual(caption.value as? String, "Tomorrow")
        tap(caption)
        caption.typeText("!")
        XCTAssertTrue((caption.value as? String)?.contains("!") == true)
        caption.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(caption.value as? String, "Tomorrow")
        selectAudience("同じお題の投稿者")
        XCTAssertEqual(app.buttons["send"].label, "公開する")
        button("閉じる")
        XCTAssertTrue(app.staticTexts["Tomorrow"].waitForExistence(timeout: waitTime))
        app.terminate()
        open()
        XCTAssertTrue(app.staticTexts["Tomorrow"].waitForExistence(timeout: waitTime))
        if app.buttons["slot-18"].isEnabled {
            button("slot-9")
            XCTAssertFalse(app.staticTexts["Tomorrow"].exists)
            button("slot-18")
        }
        button("write")
        let draft = field("caption")
        XCTAssertTrue(draft.waitForExistence(timeout: waitTime))
        XCTAssertEqual(draft.value as? String, "Tomorrow")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        button("下書きを破棄")
        XCTAssertTrue(app.alerts.buttons["キャンセル"].waitForExistence(timeout: waitTime))
        button("破棄して閉じる")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["Tomorrow"].exists)
    }

    func testDraftIsSeparateFromSavedCaptions() {
        open()
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        let historyID = photo.identifier.replacingOccurrences(of: "photo-", with: "history-")
        enterCaption("Tomorrow")
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        device.orientation = .landscapeLeft
        XCTAssertEqual(field("caption").value as? String, "Tomorrow")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        picture("Landscape-Draft")
        device.orientation = .portrait
        XCTAssertEqual(field("caption").value as? String, "Tomorrow")
        button("閉じる")
        XCTAssertEqual(app.buttons["write"].label, "下書きの続きを書く")
        XCTAssertEqual(app.buttons["write"].value as? String, "Tomorrow")
        XCTAssertFalse(app.staticTexts["自分のひとことを公開している間だけ、同じお題の投稿が読めます。"].exists)
        tap(app.tabBars.buttons["お題一覧"])
        let draft = app.buttons[historyID]
        show(draft)
        XCTAssertTrue(draft.label.contains("下書き"))
        let unanswered = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'history-' AND label CONTAINS 'まだ書いていません'"
        )).firstMatch
        XCTAssertTrue(unanswered.exists)
        XCTAssertFalse(unanswered.label.contains("No. "))
        XCTAssertFalse(unanswered.label.contains("ひとことを書く"))
        XCTAssertTrue(draft.label.contains("Tomorrow"))
        picture("Copy-Draft")
        tap(app.segmentedControls.buttons["保存済み"])
        XCTAssertTrue(app.staticTexts["まだありません"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(draft.exists)
        picture("Copy-EmptySaved")
        XCTAssertFalse(app.buttons["history-all"].exists)
        tap(app.segmentedControls.buttons["すべてのお題"])
        tap(draft)
        button("write")
        XCTAssertEqual(field("caption").value as? String, "Tomorrow")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
    }

    func testCalendarReopensEachAnswerOnItsWritingDay() {
        open()
        enterCaption("First answer")
        button("send")
        button("write-again")
        let input = field("caption")
        tap(input)
        input.typeText("Second answer")
        button("send")
        XCTAssertTrue(app.buttons["choose-answer"].waitForExistence(timeout: waitTime))
        tap(app.tabBars.buttons["お題一覧"])
        let calendar = app.segmentedControls.buttons["カレンダー"]
        let menu = app.buttons["page-menu"]
        XCTAssertTrue(calendar.waitForExistence(timeout: waitTime))
        let controls = [calendar.frame, menu.frame]
        tap(calendar)
        let total = app.staticTexts["calendar-total"]
        XCTAssertTrue(total.waitForExistence(timeout: waitTime))
        XCTAssertEqual([calendar.frame, menu.frame], controls)
        XCTAssertEqual(total.label, "1日書いた")
        let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'calendar-day-' AND selected == 1")).firstMatch
        XCTAssertTrue(day.exists)
        XCTAssertTrue((day.value as? String)?.contains("書いた日") == true)
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'calendar-entry-'"))
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries.element(boundBy: 0).label.contains("Second answer"))
        picture("Calendar-TwoAnswers")
        tap(entries.element(boundBy: 1))
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, "First answer")
        let chooser = app.buttons["choose-answer"]
        let chooserY = chooser.frame.midY
        let share = app.buttons["share-record"]
        let more = app.buttons["more-record"]
        let scope = app.buttons["visibility"]
        let bar = [chooser, scope, share, more]
        let frames = bar.map(\.frame)
        tap(chooser)
        let first = app.buttons["First answer"]
        XCTAssertTrue(first.waitForExistence(timeout: waitTime))
        XCTAssertTrue(first.isSelected)
        XCTAssertFalse(app.buttons["Second answer"].isSelected)
        button("Second answer")
        XCTAssertEqual(chooser.value as? String, "Second answer")
        XCTAssertEqual(bar.map(\.frame), frames)
        XCTAssertTrue(bar.allSatisfy(\.isHittable))
        tap(app.tabBars.buttons["お題"])
        tap(app.tabBars.buttons["お題一覧"])
        XCTAssertEqual(app.staticTexts["answer"].label, "Second answer")
        XCTAssertEqual(chooser.frame.midY, chooserY, accuracy: 1)
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(total.waitForExistence(timeout: waitTime))
        XCTAssertTrue(day.exists)
        let today = day.identifier
        let earlier = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'calendar-day-' AND enabled == 1 AND selected == 0"
        )).firstMatch
        if earlier.exists {
            tap(earlier)
            XCTAssertTrue(app.staticTexts["この日のお題"].waitForExistence(timeout: waitTime))
            XCTAssertTrue(entries.firstMatch.exists)
            XCTAssertFalse(entries.firstMatch.label.contains("Second answer"))
            tap(app.buttons[today])
            XCTAssertEqual(entries.count, 2)
        }
        let record = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'history-' AND label CONTAINS 'Second answer'"
        )).firstMatch
        let todayFrame = day.frame
        tap(app.segmentedControls.buttons["保存済み"])
        XCTAssertFalse(total.exists)
        XCTAssertFalse(day.exists)
        XCTAssertEqual(entries.count, 0)
        XCTAssertTrue(record.isHittable)
        XCTAssertEqual([calendar.frame, menu.frame], controls)
        tap(calendar)
        XCTAssertFalse(record.exists)
        XCTAssertEqual(day.identifier, today)
        XCTAssertEqual(day.frame, todayFrame)
        XCTAssertEqual(entries.count, 2)
        tap(app.segmentedControls.buttons["保存済み"])
        XCTAssertTrue(record.isHittable)
    }

    func testRejectsTooLongAndSupportsClosing() {
        open()
        let draft = String(repeating: "a", count: 61)
        enterCaption(draft)
        XCTAssertFalse(app.buttons["send"].isEnabled)
        let excess = app.staticTexts["excess-characters"]
        XCTAssertTrue(excess.waitForExistence(timeout: waitTime))
        XCTAssertEqual(excess.label, "あと1文字減らしてください")
        XCTAssertTrue(excess.isHittable)
        XCTAssertLessThanOrEqual(excess.frame.maxY, app.buttons["audience"].frame.minY)
        picture("Copy-Limit")
        button("閉じる")
        button("write")
        XCTAssertTrue(excess.waitForExistence(timeout: waitTime))
        let input = field("caption")
        XCTAssertEqual(input.value as? String, draft)
        tap(input)
        input.typeText(XCUIKeyboardKey.delete.rawValue)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: app.buttons["send"])
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
        XCTAssertEqual((field("caption").value as? String)?.count, 60)
        XCTAssertFalse(excess.exists)
        XCTAssertFalse(app.staticTexts["閉じても下書きが残ります"].exists)
        button("下書きを破棄")
        XCTAssertTrue(app.alerts.buttons["キャンセル"].waitForExistence(timeout: waitTime))
        button("破棄して閉じる")
    }

    private func openErasure(_ identifier: String) {
        button("settings")
        XCTAssertTrue(app.switches["open-reader"].firstMatch.waitForExistence(timeout: waitTime))
        button("データの削除")
        app.swipeUp()
        let action = app.buttons[identifier].firstMatch
        if !action.waitForExistence(timeout: 2) || !action.isHittable { app.swipeUp() }
        XCTAssertTrue(action.waitForExistence(timeout: waitTime))
        XCTAssertTrue(action.wait(for: \.isEnabled, toEqual: true, timeout: waitTime))
        tap(action)
    }

    func testLocalExamplesCanBeComparedWithoutUnlockingWorld() throws {
        open()
        if !app.buttons["photo-0.18"].exists {
            tap(app.tabBars.buttons["お題一覧"])
            button("page-menu")
            button("柴犬のお題で練習")
        }
        let photo = app.buttons["photo-0.18"]
        XCTAssertTrue(photo.waitForExistence(timeout: waitTime))
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "柴犬"), object: photo)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: waitTime), .completed, photo.description)
        XCTAssertEqual(photo.frame.height, photo.frame.width * 0.75, accuracy: 1)
        XCTAssertFalse(app.buttons["practice-read"].exists)
        enterCaption("会議は散歩しながらにしよう。")
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        XCTAssertFalse(field("example").exists)
        let toggle = app.buttons["practice-read"]
        show(toggle)
        let answer = app.staticTexts["answer"]
        let answerY = answer.frame.minY
        toggle.tap()
        let example = app.staticTexts["example"]
        XCTAssertTrue(example.waitForExistence(timeout: waitTime))
        XCTAssertTrue(example.isHittable)
        XCTAssertEqual(example.label, "社長、しっぽは賛成してます。")
        XCTAssertTrue(photo.label.contains("柴犬"))
        picture("39-PrivateExamples")
        let next = app.buttons["next-example"]
        XCTAssertTrue(next.isHittable)
        XCTAssertLessThanOrEqual(next.frame.maxY, app.tabBars.firstMatch.frame.minY + 1)
        let buttonY = next.frame.midY
        next.tap()
        XCTAssertTrue(example.label.contains("資料"))
        XCTAssertEqual(next.frame.midY, buttonY, accuracy: 1)
        button("like-example")
        XCTAssertTrue(app.buttons["like-example"].isSelected)
        picture("40-PrivateComparison")
        button("like-example")
        XCTAssertFalse(app.buttons["like-example"].isSelected)
        button("like-example")
        XCTAssertTrue(app.buttons["like-example"].isSelected)
        XCTAssertTrue(next.isHittable)
        next.tap()
        XCTAssertFalse(app.buttons["like-example"].isSelected)
        XCTAssertEqual(next.frame.midY, buttonY, accuracy: 1)
        tap(toggle)
        XCTAssertTrue(next.waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(answer.frame.minY, answerY, accuracy: 1)
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(field("example").exists)
        XCTAssertFalse(app.buttons["shelf-latest"].exists)
        tap(app.tabBars.buttons["お題"])
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
    }

    func testClearingPhotosPreservesPrivateCaptionAndDownloadsAgain() {
        open()
        let caption = "写真だけを消します。"
        enterCaption(caption)
        button("send")
        verifyVisibility("自分だけ")
        openErasure("clear-photos")
        let dialog = app.alerts.firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: waitTime))
        tap(dialog.buttons["confirm-clear-photos"].firstMatch)
        XCTAssertTrue(app.staticTexts["photos-cleared"].firstMatch.waitForExistence(timeout: waitTime))
        app.terminate()
        open()
        verifyVisibility("自分だけ")
        XCTAssertEqual(app.staticTexts["answer"].label, caption)
        button("share-record")
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: waitTime))
        app.terminate()
    }

    func testFullDeletionExplainsWhatWillBeLostAndCanBeCanceled() {
        open()
        openErasure("erase-all")
        let dialog = app.alerts.firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: waitTime))
        let warning = dialog.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "元に戻せません")).firstMatch
        XCTAssertTrue(warning.exists)
        XCTAssertTrue(warning.label.contains("下書き"))
        XCTAssertTrue(warning.label.contains("代表作、公開名"))
        XCTAssertTrue(warning.label.contains("投票、通報"))
        XCTAssertFalse(warning.label.contains("輪"))
        picture("Copy-EraseAll")
        tap(dialog.buttons["キャンセル"])
        XCTAssertTrue(app.buttons["erase-all"].waitForExistence(timeout: waitTime))
    }

    func testAboutExplainsTimingAndHowToContactUs() {
        open()
        button("settings")
        XCTAssertTrue(field("support-link").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["showcase"].exists)
        button("遊び方と公開範囲")
        let timing = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "お題を初めて開いてから保存するまで")).firstMatch
        XCTAssertTrue(timing.waitForExistence(timeout: waitTime))
        XCTAssertTrue(timing.label.contains("アプリを閉じていた時間"))
        let share = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "アプリ内の公開範囲は変わりません")).firstMatch
        show(share)
        XCTAssertTrue(share.label.contains("「お題だけを共有」"))
        XCTAssertTrue(share.label.contains("「ひとこと付きで共有」"))
        let reading = app.staticTexts["自分のひとことを公開している間だけ、同じお題の投稿が読めます。"]
        show(reading)
        XCTAssertTrue(app.staticTexts["朝と夕方は別のお題です。下書きや「自分だけ」では、ほかの人の投稿は読めません。"].exists)
        picture("Copy-Reading")
        let moderation = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "「公開する」を選んだときだけ")).firstMatch
        show(moderation)
        XCTAssertTrue(moderation.label.contains("この端末で内容を確認します"))
        let rules = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "賞品はありません")).firstMatch
        show(rules)
        XCTAssertTrue(rules.label.contains("OUR ENGINEERING"))
        XCTAssertTrue(rules.label.contains("Apple"))
        let help = field("about-support")
        show(help)
        XCTAssertEqual(help.label, "投稿のルールとお問い合わせ")
        XCTAssertTrue(app.staticTexts["投稿の「…」から通報したり、投稿者をブロックしたりできます。"].exists)
        picture("Copy-About")
    }

    func testPhotoSharingAndReturningToLatest() throws {
        open()
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        let latest = photo.identifier
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.9")))
        XCTAssertTrue(app.buttons["photo-0.9"].waitForExistence(timeout: waitTime))
        if !latest.hasPrefix("photo-0.") {
            button("latest")
            XCTAssertTrue(app.buttons[latest].waitForExistence(timeout: waitTime))
        }
        XCTAssertFalse(app.buttons["latest"].exists)
        tap(photo)
        button("share-prompt")
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: waitTime))
        app.terminate()
        open()
        XCTAssertTrue(app.buttons["write"].exists)
        XCTAssertFalse(app.buttons["answer"].exists)
    }

    func testPhotoZoomSettingsAndTranslationExamples() {
        open()
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        tap(photo)
        XCTAssertEqual(app.buttons["share-prompt"].label, "お題だけを共有")
        picture("Zoom")
        button("拡大")
        let zoom = app.buttons["photo-zoom"]
        XCTAssertTrue(zoom.wait(for: \.label, toEqual: "縮小", timeout: waitTime))
        zoom.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        XCTAssertTrue(zoom.wait(for: \.label, toEqual: "拡大", timeout: waitTime))
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0.74, dy: 0.55))
        corner.doubleTap()
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: waitTime))
        button("縮小")
        button("閉じる")
        XCTAssertTrue(zoom.waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(photo.wait(for: \.isHittable, toEqual: true, timeout: waitTime))
        button("settings")
        XCTAssertTrue(app.switches["notify-9"].firstMatch.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["notification-status"].exists)
        XCTAssertFalse(app.buttons["retry-notifications"].exists)
        XCTAssertFalse(app.staticTexts["公開中のひとことがあるときに、おすすめから始めます。"].exists)
        XCTAssertFalse(app.buttons["erase-all"].exists)
        XCTAssertFalse(app.buttons["ブロックと非表示"].exists)
        picture("08-Settings")
        if #available(iOS 18, *) {
            button("遊び方と公開範囲")
            button("翻訳の例")
            XCTAssertTrue(app.navigationBars["翻訳の例"].waitForExistence(timeout: waitTime))
            XCTAssertTrue(app.staticTexts["This meeting could have been a walk."].waitForExistence(timeout: waitTime))
            picture("09-Examples")
        }
    }

    func testLargeTypeCanOpenComposer() throws {
        open(size: .accessibilityLarge)
        picture("10-Large")
        button("write")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        picture("11-LargeCompose")
        let input = field("caption")
        verifyWritingInsets(input)
        tap(input)
        input.typeText("Tomorrow")
        verifyWritingInsets(input)
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(app.buttons["send"].frame.maxY + 7.5, app.keyboards.firstMatch.frame.minY)
        }
        XCTAssertFalse(app.staticTexts["閉じても下書きが残ります"].exists)
        selectAudience("同じお題の投稿者")
        XCTAssertEqual(app.buttons["send"].label, "公開する")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(input.isHittable)
        XCTAssertEqual(input.value as? String, "Tomorrow")
        let submit = app.buttons["send"]
        XCTAssertTrue(submit.isHittable)
        XCTAssertTrue(app.frame.contains(submit.frame))
        XCTAssertTrue(app.staticTexts["このお題でひとことを公開している人だけが読めます。はじめは名前を表示しません。"].isHittable)
        let action = app.buttons["send"]
        if action.frame.maxY > app.frame.maxY {
            picture("Copy-LargePublishInfo")
            app.swipeUp()
        }
        XCTAssertTrue(action.isEnabled && action.isHittable)
        XCTAssertLessThanOrEqual(action.frame.maxY, app.frame.maxY)
        try verifyButtonIsDrawn(action, language: "ja")
        picture("Copy-LargePublish")
        button("閉じる")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
    }

    func testSharingStartsOnDeviceWithoutPublishing() {
        open()
        enterCaption("Such a long walk.")
        button("send")
        XCTAssertEqual(app.buttons["more-record"].label, "ひとことの操作")
        XCTAssertEqual(app.buttons["share-record"].label, "ひとこと付きで共有")
        button("more-record")
        button("ひとこと・タグ・リンクをコピー")
        XCTAssertEqual(app.buttons["more-record"].value as? String, "ひとこと・タグ・リンクをコピーしました")
        XCTAssertFalse(app.staticTexts["ひとこと・タグ・リンクをコピーしました"].exists)
        button("share-record")
        let activity = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: waitTime))
        let action = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@", ["コピー", "Copy", "画像を保存", "Save Image"]
        )).firstMatch
        let loaded = action.waitForExistence(timeout: waitTime)
        let sheet = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        sheet.name = "12-Social"
        sheet.lifetime = .keepAlways
        add(sheet)
        XCTAssertTrue(loaded, activity.debugDescription)
        app.terminate()
        open()
        verifyVisibility("自分だけ")
    }

    func testLocalization() {
        for (language, locale, title, action, disclosure, posts, photos) in [
            ("ja", "ja_JP", "写真でひとこと", "ひとことを書く", "AIで作った写真", "みんなの投稿", "お題一覧"),
            ("en", "en_US", "Caption This!", "Write a caption", "AI photo", "Posts", "All photos"),
            ("ko", "ko_KR", "사진에 한마디", "한마디 쓰기", "AI 생성 사진", "모두의 글", "사진 목록"),
            ("es", "es_ES", "Foto Hitokoto", "Escribir un pie de foto", "Foto con IA", "Publicaciones", "Todas las fotos"),
            ("zh-Hans", "zh_CN", "看图说一句", "写一句话", "AI生成图片", "大家的帖子", "全部题图"),
            ("zh-Hant", "zh_TW", "看圖說一句", "寫一句話", "AI 生成照片", "大家的貼文", "所有題目"),
            ("de", "de_DE", "Foto Hitokoto", "Bildtext schreiben", "KI-Foto", "Beiträge", "Alle Fotos"),
            ("fr", "fr_FR", "Photo Hitokoto", "Écrire une légende", "Photo IA", "Publications", "Les photos"),
            ("pt", "pt_BR", "Foto Hitokoto", "Escrever legenda", "Foto gerada por IA", "Publicações", "Todas as fotos"),
            ("it", "it_IT", "Foto Hitokoto", "Scrivi una didascalia", "Foto IA", "Post", "Tutte le foto"),
            ("id", "id_ID", "Foto Hitokoto", "Tulis satu kalimat", "Foto buatan AI", "Unggahan", "Semua foto"),
            ("th", "th_TH", "รูปนี้ว่าไง", "เขียนคำบรรยาย", "รูปที่สร้างด้วย AI", "โพสต์", "รูปทั้งหมด"),
            ("vi", "vi_VN", "Ảnh nói gì?", "Viết chú thích", "Ảnh do AI tạo", "Bài viết", "Tất cả ảnh"),
            ("ar", "ar_EG", "صورة وكلمة", "اكتب تعليقًا", "صورة مولّدة بالذكاء الاصطناعي", "المنشورات", "كل الصور")
        ] {
            open(language, locale: locale)
            XCTAssertFalse(app.staticTexts[title].exists, language)
            XCTAssertTrue(app.buttons["settings"].isHittable, language)
            XCTAssertTrue(app.buttons["slot-9"].isHittable, language)
            XCTAssertEqual(app.buttons["write"].label, action)
            XCTAssertTrue(app.tabBars.buttons[posts].exists, language)
            XCTAssertTrue(app.tabBars.buttons[photos].exists, language)
            let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
            XCTAssertFalse(app.staticTexts[disclosure].exists, language)
            XCTAssertFalse(photo.label.isEmpty, language)
            XCTAssertFalse(photo.label.hasPrefix(disclosure), language)
            picture("13-" + language)
            tap(app.tabBars.buttons[photos])
            XCTAssertEqual(app.segmentedControls.buttons.count, 3, language)
            tap(app.segmentedControls.buttons.element(boundBy: 2))
            XCTAssertTrue(app.staticTexts["calendar-total"].waitForExistence(timeout: waitTime), language)
            XCTAssertTrue(app.staticTexts["calendar-selection"].exists, language)
            picture("Calendar-" + language)
            app.terminate()
        }
    }

    private func verifyButtonIsDrawn(_ button: XCUIElement, language: String) throws {
        let image = try XCTUnwrap(button.screenshot().image.cgImage, language)
        let width = 64, height = 24
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height,
                                                  bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                                  bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let darkest = try XCTUnwrap(pixels.min())
        let lightest = try XCTUnwrap(pixels.max())
        XCTAssertGreaterThan(lightest - darkest, 32, language)
    }

    func testLocalizedFlagChoiceAndAudience() throws {
        for (language, locale, audience, flag, publish) in [
            ("de", "de_DE", "Wer mitmacht", "Flagge für diesen Beitrag anzeigen", "Veröffentlichen"),
            ("ja", "ja_JP", "同じお題の投稿者", "この投稿に国旗を付ける", "公開する"),
            ("en", "en_US", "Others who post", "Add a flag to this post", "Publish"),
            ("ko", "ko_KR", "같은 주제의 작성자", "이 글에 국기 표시", "공개하기"),
            ("zh-Hans", "zh_CN", "同题作答者", "在这条帖子上显示旗帜", "公开发布"),
            ("zh-Hant", "zh_TW", "同題作答者", "在這則貼文顯示旗幟", "公開發布"),
            ("es", "es_ES", "Participantes", "Añadir una bandera a esta publicación", "Publicar"),
            ("fr", "fr_FR", "Les participants", "Ajouter un drapeau à cette publication", "Publier"),
            ("it", "it_IT", "Chi partecipa", "Aggiungi una bandiera al post", "Pubblica"),
            ("pt", "pt_BR", "Participantes", "Mostrar bandeira nesta publicação", "Publicar"),
            ("id", "id_ID", "Peserta lain", "Tampilkan bendera di unggahan ini", "Publikasikan"),
            ("th", "th_TH", "คนที่โพสต์ในโจทย์เดียวกัน", "แสดงธงในโพสต์นี้", "เผยแพร่"),
            ("vi", "vi_VN", "Người cùng đăng cho ảnh này", "Hiện cờ trên bài viết này", "Đăng"),
            ("ar", "ar_EG", "المشاركون", "إظهار علم مع هذا المنشور", "نشر")
        ] {
            let size: UIContentSizeCategory? = language == "de" ? .accessibilityLarge : nil
            open(language, locale: locale, size: size)
            button("write")
            button("hint-open")
            let prompt = field("hint-question")
            XCTAssertTrue(prompt.waitForExistence(timeout: waitTime), language)
            let next = app.buttons["hint-next"]
            XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: waitTime), language)
            XCTAssertFalse(field("hint-question").label.isEmpty, language)
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: waitTime), language)
            show(next)
            let footerTop = min(app.buttons["audience"].frame.minY, app.buttons["send"].frame.minY)
            XCTAssertLessThanOrEqual(next.frame.maxY, footerTop, language)
            XCTAssertGreaterThanOrEqual(app.buttons["hint-close"].frame.minY, app.navigationBars.firstMatch.frame.maxY, language)
            picture("Hint-" + language)
            button("hint-close")
            selectAudience(audience)
            let notice = app.staticTexts["store-use"].firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: waitTime), language)
            XCTAssertTrue(notice.label.contains("App Store"), language)
            let choice = app.switches["show-flag"].firstMatch
            if size != nil {
                app.swipeUp()
                XCTAssertTrue(field("flag-explanation").exists, language)
            }
            show(choice)
            let control = choice.switches.firstMatch
            let before = control.frame
            let explanation = enableFlag()
            XCTAssertEqual(choice.label, flag, language)
            XCTAssertEqual(control.frame, before, language)
            XCTAssertTrue(explanation.label.contains("VPN"), language)
            let action = app.buttons["send"]
            let footer = min(action.frame.minY, app.buttons["audience"].frame.minY)
            XCTAssertGreaterThanOrEqual(explanation.frame.minY, app.navigationBars.firstMatch.frame.maxY, language)
            XCTAssertLessThanOrEqual(explanation.frame.maxY, min(footer, app.frame.maxY), language)
            XCTAssertLessThanOrEqual(control.frame.maxY, footer, language)
            XCTAssertTrue(control.isHittable, language)
            XCTAssertTrue(action.isHittable, language)
            XCTAssertTrue(app.frame.contains(action.frame), language)
            XCTAssertTrue(app.frame.contains(app.buttons["audience"].frame), language)
            picture("Flag-" + language)
            show(action)
            XCTAssertEqual(action.label, publish, language)
            try verifyButtonIsDrawn(action, language: language)
            control.tap()
            XCTAssertEqual(choice.value as? String, "0", language)
            XCTAssertEqual(control.frame, before, language)
            app.terminate()
        }
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    private func openFirstDay(slot: Int) {
        tap(app.tabBars.buttons["お題一覧"])
        if app.navigationBars.buttons.firstMatch.exists {
            tap(app.navigationBars.buttons.firstMatch)
        }
        let search = field("search")
        if search.exists, search.value as? String != "2026-12-27" {
            XCTAssertEqual(search.label, "ひとことや日付で検索")
            verifySingleInput(search)
            tap(search)
            search.typeText("2026-12-27")
            search.typeText(XCUIKeyboardKey.return.rawValue)
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: waitTime))
            XCTAssertEqual(search.value as? String, "2026-12-27")
        }
        button("history-0.\(slot)")
    }

    func testWorldResumesDraftAndPrivateSaveStaysLocked() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        tap(app.tabBars.buttons["みんなの投稿"])
        button("slot-9")
        let write = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'answer-world-' AND identifier ENDSWITH '.9'"
        )).firstMatch
        show(write)
        let photoID = write.identifier.replacingOccurrences(of: "answer-world-", with: "photo-")
        write.tap()
        tap(field("caption"))
        field("caption").typeText("My first thought")
        button("閉じる")
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertEqual(write.label, "下書きの続きを書く")
        XCTAssertTrue(field("world-locked").label.contains("自分のひとことを公開している間だけ、同じお題の投稿が読めます。"))
        picture("Copy-LockedDraft")
        tap(write)
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("caption").value as? String, "My first thought")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        button("send")
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["all-photos"].exists)
        XCTAssertTrue(app.buttons[photoID].exists)
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertEqual(write.label, "公開範囲を確認")
        XCTAssertEqual(app.staticTexts["locked-answer"].label, "My first thought")
        picture("Copy-PrivateLocked")
        tap(write)
        XCTAssertTrue(app.buttons["publish"].waitForExistence(timeout: waitTime))
        button("閉じる")
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        tap(app.tabBars.buttons["お題"])
        verifyVisibility("自分だけ")
        XCTAssertEqual(app.staticTexts["answer"].label, "My first thought")
    }

    func testWorldRevealsOnlyThePublishedSlotAndRelocksAfterWithdrawal() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let author = LocalWriter()
        addTeardownBlock { try await author.erase() }
        let morning = "この箱だけ、床暖房なんです。"
        let evening = "散歩の件、持ち帰ります。"
        _ = try await author.publish(morning, slot: 9)
        let eveningID = try await author.publish(evening)
        open()
        XCTAssertTrue(app.buttons["write"].exists)
        XCTAssertFalse(app.buttons["see-world"].exists)
        openFirstDay(slot: 9)
        enterCaption("大きい方は来客用です。")
        button("閉じる")
        XCTAssertTrue(app.staticTexts["大きい方は来客用です。"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[morning].exists)
        XCTAssertFalse(app.staticTexts[evening].exists)
        picture("Copy-Locked")

        openFirstDay(slot: 9)
        button("write")
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        picture("Private-Morning")
        button("visibility")
        XCTAssertTrue(app.buttons["publish"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["publish"].label, "公開する")
        button("publish")
        verifyVisibility("公開中")
        button("see-world")
        XCTAssertTrue(app.staticTexts[morning].waitForExistence(timeout: waitTime))
        button("all-photos")
        XCTAssertTrue(app.buttons["answer-world-0.18"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[morning].exists)
        XCTAssertFalse(app.staticTexts[evening].exists)
        XCTAssertFalse(app.buttons["laugh-" + eveningID].exists)
        picture("Published-Morning")
        button("answer-world-0.18")
        tap(field("caption"))
        field("caption").typeText("本日の議題は、おやつです。")
        button("send")
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["all-photos"].exists)
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertFalse(app.staticTexts[evening].exists)
        XCTAssertEqual(app.buttons["answer-world-0.18"].label, "公開範囲を確認")
        picture("Private-Evening")
        button("answer-world-0.18")
        button("publish")
        XCTAssertTrue(app.staticTexts[evening].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[morning].exists)
        picture("Published-Evening")

        openFirstDay(slot: 18)
        verifyVisibility("公開中")
        button("visibility")
        withdrawPost()
        XCTAssertEqual(app.staticTexts["answer"].label, "本日の議題は、おやつです。")
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[evening].exists)
        picture("Withdrawn-Evening")
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(app.staticTexts[morning].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[evening].exists)
        openFirstDay(slot: 9)
        button("visibility")
        withdrawPost()
    }

    private func saveExampleAnswer() throws {
        open()
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.18")))
        XCTAssertTrue(app.buttons["photo-0.18"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["see-world"].exists)
        enterCaption("Does anyone have a biscuit?")
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        button("visibility")
        button("publish")
        verifyVisibility("公開中")
        tap(app.tabBars.buttons["みんなの投稿"])
    }

    private func withdrawAnswer() {
        button("visibility")
        withdrawPost()
        verifyVisibility("自分だけ")
    }

    func testReadingUnlocksOnlyThePublishedSlotAndRelocksAfterDeletingIt() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let writer = LocalWriter()
        addTeardownBlock { try await writer.erase() }
        let am = "箱に入ったら、ここが家になった。"
        let pm = "次の議題は、散歩の時間です。"
        _ = try await writer.publish(am, slot: 9)
        _ = try await writer.publish(pm)
        open()
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.9")))
        XCTAssertTrue(app.buttons["photo-0.9"].waitForExistence(timeout: waitTime))
        enterCaption("This box is mine.")
        button("閉じる")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[am].exists)
        XCTAssertFalse(app.staticTexts[pm].exists)
        picture("36-PrivateDraft")
        button("answer-world-0.9")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("caption").value as? String, "This box is mine.")
        button("send")
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["all-photos"].exists)
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertFalse(app.staticTexts[am].exists)
        XCTAssertFalse(app.staticTexts[pm].exists)
        button("answer-world-0.9")
        button("publish")
        XCTAssertTrue(app.staticTexts[am].waitForExistence(timeout: waitTime))
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(app.staticTexts[am].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[pm].exists)
        picture("37-MorningOnly")
        tap(app.tabBars.buttons["お題"])
        verifyVisibility("公開中")
        deleteAnswer(attachment: "Copy-DeleteMorning")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[am].exists)
        XCTAssertFalse(app.staticTexts[pm].exists)
    }

    func testLockedLatestPhotoOpensTheComposerWithoutRevealingCaptions() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let writer = LocalWriter()
        addTeardownBlock { try await writer.erase() }
        let evening = "おやつの予算は全会一致で可決。"
        _ = try await writer.publish(evening)
        open()
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.9")))
        XCTAssertTrue(app.buttons["photo-0.9"].waitForExistence(timeout: waitTime))
        enterCaption("This is a gift.")
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        tap(app.tabBars.buttons["みんなの投稿"])
        button("shelf-latest")
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.buttons["answer-world-0.18"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[evening].exists)
        picture("38-AnsweredPhotos")
        button("answer-world-0.18")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        XCTAssertFalse(app.staticTexts[evening].exists)
        button("閉じる")
        openFirstDay(slot: 9)
        withdrawAnswer()
    }

    func testRejectedCaptionCanBeEditedOrKeptPrivateButNotRepublished() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let reason = "宣伝や勧誘を含むひとことは公開できません。"
        open()
        enterCaption("Free gift")
        selectAudience("同じお題の投稿者")
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        XCTAssertEqual(error.label, reason)
        XCTAssertFalse(app.buttons["send"].isEnabled)
        XCTAssertEqual(field("caption").value as? String, "Free gift")
        let hint = app.staticTexts["private-save-hint"]
        XCTAssertEqual(hint.label, "「自分だけ」に切り替えると保存できます")
        picture("Review-Composer")
        button("閉じる")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["see-world"].exists)
        button("write")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("caption").value as? String, "Free gift")
        button("send")
        verifyVisibility("自分だけ")
        button("visibility")
        button("publish")
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        XCTAssertEqual(error.label, reason)
        XCTAssertFalse(app.buttons["publish"].exists)
        XCTAssertTrue(app.staticTexts["自分だけ"].exists)
        XCTAssertFalse(hint.exists)
        picture("Review-Saved")
        button("閉じる")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        XCTAssertFalse(app.buttons["world-visibility"].exists)
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
    }

    func testEditingRejectedCaptionReenablesPublicSubmission() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("Free gift")
        selectAudience("同じお題の投稿者")
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        selectAudience("自分だけ")
        XCTAssertTrue(app.buttons["send"].isEnabled)
        XCTAssertFalse(error.exists)
        XCTAssertFalse(app.staticTexts["private-save-hint"].exists)
        selectAudience("同じお題の投稿者")
        XCTAssertFalse(app.buttons["send"].isEnabled)
        let input = field("caption")
        tap(input)
        input.typeText(" for the cat")
        XCTAssertTrue(error.waitForNonExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["private-save-hint"].exists)
        let edited = try XCTUnwrap(input.value as? String)
        XCTAssertTrue(edited.contains("the cat"))
        button("send")
        verifyVisibility("公開中")
        XCTAssertTrue(app.buttons["see-world"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, edited.trimmingCharacters(in: .whitespacesAndNewlines))
        deleteAnswer(attachment: "Review-EditedDelete")
    }

    func testContactDetailsCanOnlyBeSavedPrivately() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("09000000000")
        selectAudience("同じお題の投稿者")
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["send"].isEnabled)
        selectAudience("自分だけ")
        XCTAssertTrue(error.waitForNonExistence(timeout: waitTime))
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertEqual(app.staticTexts["answer"].label, "09000000000")
    }

    func testReadAndReactToInternationalPosts() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let one = LocalWriter()
        let two = LocalWriter()
        let three = LocalWriter()
        addTeardownBlock {
            for author in [one, two, three] { try await author.erase() }
        }
        let korean = "오늘부터 간식은 두 배입니다."
        let english = "This meeting could have been a walk."
        let japanese = "散歩の件、持ち帰ります。"
        let third = try await three.publish(korean)
        let second = try await two.publish(english)
        let first = try await one.publish(japanese)
        open()
        openFirstDay(slot: 18)
        enterCaption("Mine")
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        tap(app.tabBars.buttons["みんなの投稿"])
        button("shelf-latest")
        XCTAssertTrue(app.staticTexts[japanese].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[english].exists)
        XCTAssertTrue(app.staticTexts[korean].exists)
        XCTAssertTrue(app.staticTexts["自分の投稿"].exists)
        button("shelf-liked")
        XCTAssertTrue(app.staticTexts["empty-world"].waitForExistence(timeout: waitTime))
        button("shelf-latest")
        XCTAssertTrue(app.buttons["shelf-latest"].isSelected)
        XCTAssertTrue(app.staticTexts[japanese].waitForExistence(timeout: waitTime))
        button("laugh-" + first)
        let reaction = app.buttons["laugh-" + first]
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: reaction)
        await fulfillment(of: [updated], timeout: waitTime)
        XCTAssertEqual(reaction.label, "笑った")
        picture("19-International")
        button("shelf-liked")
        XCTAssertTrue(app.staticTexts[japanese].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[english].exists)
        XCTAssertEqual(app.buttons["shelf-liked"].label, "笑った作品")
        picture("27-Liked")
        button("shelf-latest")
        button("options-" + second)
        button("この人をブロック")
        let undo = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "「ブロックと非表示」から解除できます")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.alerts.buttons["キャンセル"].exists)
        picture("Copy-Block")
        tap(app.alerts.buttons["ブロック"])
        XCTAssertTrue(app.staticTexts[english].waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[korean].exists)
        button("options-" + third)
        button("通報する")
        let report = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "理由を選ぶと運営に通報が届き")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: waitTime))
        picture("Copy-Report")
        button("宣伝・スパム")
        XCTAssertTrue(app.staticTexts[korean].waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[japanese].exists)
        tap(app.tabBars.buttons["お題"])
        button("settings")
        button("ブロックと非表示")
        button("解除")
        tap(app.navigationBars.buttons.element(boundBy: 0))
        button("閉じる")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(app.staticTexts[english].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[korean].exists)
        openFirstDay(slot: 18)
        button("visibility")
        withdrawPost()
    }

    func testHiddenPostsHaveTheirOwnWayBack() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let writer = LocalWriter()
        addTeardownBlock { try await writer.erase() }
        let message = "散歩の件、持ち帰ります。"
        let post = try await writer.publish(message)
        let mine = "おやつは経費でお願いします。"
        open()
        openFirstDay(slot: 18)
        enterCaption(mine)
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        tap(app.tabBars.buttons["みんなの投稿"])
        button("options-" + post)
        button("この投稿を非表示にする")
        XCTAssertTrue(app.staticTexts["hidden-posts"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["empty-world"].exists)
        XCTAssertFalse(app.staticTexts[message].exists)
        button("shelf-latest")
        XCTAssertTrue(app.staticTexts[mine].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts["hidden-posts"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["empty-world"].exists)
        XCTAssertFalse(app.staticTexts[message].exists)
        XCTAssertTrue(app.staticTexts["hidden-posts"].label.contains("ブロックと非表示"))
        picture("Copy-Hidden")
        XCTAssertFalse(app.buttons["設定を開く"].exists)
        tap(app.tabBars.buttons["お題"])
        button("settings")
        button("ブロックと非表示")
        button("非表示にした投稿をすべて戻す")
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["ブロックと非表示"].exists)
        button("閉じる")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(app.staticTexts[message].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["hidden-posts"].exists)
        openFirstDay(slot: 18)
        button("visibility")
        withdrawPost()
    }

    func testSamePhotoOffersAnotherAnswerWithoutRevealingVotes() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let writer = LocalWriter()
        let other = LocalWriter()
        let voter = LocalWriter()
        addTeardownBlock { for account in [writer, other, voter] { try await account.erase() } }
        let older = "本日の議題は、玄関まで来たのに出かけない件です。"
        let newest = "押したらごはんが出ると聞きました。"
        _ = try await voter.publish("決議は散歩の後で。")
        _ = try await other.publish(older)
        let key = try await writer.publish(newest)
        try await voter.laugh(at: key)
        try saveExampleAnswer()
        XCTAssertTrue(app.staticTexts[newest].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["laugh-" + key].label, "笑った")
        picture("28-PublicPicks")
        button("more-answers-0.18")
        XCTAssertTrue(app.staticTexts[older].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[newest].exists)
        XCTAssertTrue(app.staticTexts["このお題の投稿"].exists)
        XCTAssertFalse(app.buttons["shelf-latest"].exists)
        XCTAssertFalse(app.buttons["all-photos"].exists)
        picture("29-SamePhoto")
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(app.staticTexts[newest].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.buttons["shelf-picks"].isSelected)
        button("my-answer-0.18")
        verifyVisibility("公開中")
        XCTAssertEqual(app.staticTexts["answer"].label, "Does anyone have a biscuit?")
        withdrawAnswer()
    }

    func testSharedPromptOpensTheRightPhotoAndStartsAPrivateReply() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open(reader: true)
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.9")))
        XCTAssertTrue(app.buttons["photo-0.9"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
        picture("33-SharedPrompt")
        button("write")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        XCTAssertFalse(app.staticTexts["社長、しっぽは賛成してます。"].exists)
        picture("34-PrivateReply")
    }

    func testExampleSharingOffersAPhotoOrTheChosenAnswer() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        try saveExampleAnswer()
        button("more-answers-0.18")
        XCTAssertTrue(app.staticTexts["example"].label.contains("資料"))
        button("share-example")
        XCTAssertTrue(app.buttons["お題だけを共有"].firstMatch.waitForExistence(timeout: waitTime))
        picture("32-ExampleMenu")
        button("作例付きで共有")
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: waitTime))
        app.terminate()
        open()
        app.open(try XCTUnwrap(URL(string: "hitokoto://photo/0.18")))
        verifyVisibility("公開中")
        withdrawAnswer()
    }

    func testWorldExamplesFollowPublicationAndStaySeparateFromPublicPosts() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        try saveExampleAnswer()
        XCTAssertTrue(app.buttons["shelf-picks"].isSelected)
        XCTAssertTrue(app.staticTexts["example"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["example"].label, "社長、しっぽは賛成してます。")
        picture("20-Reader")
        button("like-example")
        button("more-answers-0.18")
        XCTAssertTrue(app.staticTexts["example"].label.contains("資料"))
        picture("21-AnotherAnswer")
        button("shelf-liked")
        XCTAssertEqual(app.staticTexts["example"].label, "社長、しっぽは賛成してます。")
        button("shelf-picks")
        button("my-answer-0.18")
        verifyVisibility("公開中")
        button("settings")
        let start = app.switches["open-reader"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: waitTime))
        start.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        button("閉じる")
        app.terminate()
        open(reader: true)
        XCTAssertTrue(app.staticTexts["example"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.buttons["shelf-picks"].isSelected)
        button("my-answer-0.18")
        withdrawAnswer()
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["example"].exists)
    }

    func testPickAndReturnToWeeklyPrompt() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        tap(app.tabBars.buttons["お題一覧"])
        button("page-menu")
        button("週末のお題と投票")
        let vote = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vote-'")).firstMatch
        if app.staticTexts["今週の投票は終わりました。"].waitForExistence(timeout: 2) {
            let replies = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'replies-'")).firstMatch
            tap(replies)
            XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
            return
        }
        show(vote)
        let selected = vote.identifier.replacingOccurrences(of: "vote-", with: "")
        let photo = app.buttons["weekly-photo-" + selected]
        let photoY = photo.frame.minY
        let weekly = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'weekly-photo-'"))
        let positions = weekly.allElementsBoundByIndex.map { $0.frame.minY }
        XCTAssertTrue(app.staticTexts["「おすすめ」に1票。金曜9時（日本時間）まで"].exists)
        picture("22-Choose")
        vote.tap()
        let confirmation = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "投票後は変更できません")).firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.alerts.buttons["キャンセル"].exists)
        XCTAssertTrue(app.alerts.staticTexts.count >= 2)
        picture("35-Ballot")
        tap(app.alerts.buttons["キャンセル"])
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: waitTime))
        XCTAssertFalse(field("waiting-" + selected).exists)
        button("vote-" + selected)
        XCTAssertTrue(confirmation.waitForExistence(timeout: waitTime))
        button("confirm-weekly")
        let pending = field("waiting-" + selected)
        XCTAssertTrue(pending.waitForExistence(timeout: waitTime))
        XCTAssertEqual(photo.frame.minY, photoY, accuracy: 1)
        XCTAssertEqual(weekly.count, positions.count)
        for (index, y) in positions.enumerated() {
            XCTAssertEqual(weekly.element(boundBy: index).frame.minY, y, accuracy: 1)
        }
        XCTAssertFalse(app.buttons["vote-" + selected].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '投票しました'")).firstMatch.exists)
        picture("23-Weekly")
        XCTAssertFalse(app.buttons["share-prompt"].firstMatch.isHittable)
        button("閉じる")
        tap(app.tabBars.buttons["お題"])
        openErasure("erase-world")
        button("accept-erasure")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
    }

    private func openShowcase(_ label: String = "代表作と公開名") {
        tap(app.tabBars.buttons.element(boundBy: 0))
        button("settings")
        let link = app.buttons["showcase"]
        show(link)
        XCTAssertEqual(link.label, label)
        link.tap()
        XCTAssertTrue(field("work-count").waitForExistence(timeout: waitTime))
    }

    func testMaximumTypeCanCorrectAnOverlongPublicName() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("出番が来るまで、ここで待ってます。")
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        app.terminate()

        open("pt", locale: "pt_BR", size: .accessibilityExtraExtraExtraLarge)
        openShowcase("Portfólio e nome público")
        let work = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'select-work-'")).firstMatch
        for _ in 0..<4 where !work.isHittable { app.swipeUp() }
        tap(work)
        let pen = field("pen")
        XCTAssertTrue(pen.waitForExistence(timeout: waitTime))
        let header = app.navigationBars.firstMatch
        XCTAssertGreaterThanOrEqual(pen.frame.minY, header.frame.maxY)
        picture("PublicName-Selected")
        tap(pen)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
        XCTAssertEqual(pen.label, "Nome público (opcional, até 16 caracteres)")
        XCTAssertFalse(app.buttons["showcase"].exists)
        verifySingleInput(pen)
        verifyWritingInsets(pen)
        let count = app.staticTexts["name-count"]
        XCTAssertEqual(count.label, "0 de 16 caracteres")
        XCTAssertTrue(count.isHittable)
        XCTAssertLessThanOrEqual(count.frame.maxY, keyboard.frame.minY)
        picture("PublicName-Hint")

        pen.typeText("abcdefghijklmnopq")
        let warning = app.staticTexts["name-excess"]
        XCTAssertTrue(warning.waitForExistence(timeout: waitTime))
        XCTAssertEqual(warning.label, "Caracteres acima do limite (1)")
        XCTAssertTrue(warning.isHittable)
        XCTAssertGreaterThanOrEqual(warning.frame.minY, pen.frame.maxY)
        XCTAssertLessThanOrEqual(warning.frame.maxY, keyboard.frame.minY)
        verifyWritingInsets(pen)
        picture("PublicName-Warning")
        pen.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(warning.waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(count.label, "16 de 16 caracteres")
        XCTAssertTrue(count.isHittable)
        XCTAssertEqual(pen.value as? String, "abcdefghijklmnop")
        verifyWritingInsets(pen)
        picture("PublicName-Corrected")
        tap(app.navigationBars.buttons.element(boundBy: 0))
        XCTAssertTrue(pen.waitForNonExistence(timeout: waitTime))
        show(app.buttons["showcase"])

        app.terminate()
        open()
        button("visibility")
        withdrawPost()
    }

    func testOptInShowcaseAndFirstReaction() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let visitor = LocalWriter()
        addTeardownBlock { try await visitor.erase() }
        open()
        openFirstDay(slot: 9)
        enterCaption("今朝の忘れ物が、夕方の議題になった。")
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        button("see-world")
        let reaction = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'laugh-'")).firstMatch
        show(reaction)
        let key = reaction.identifier.replacingOccurrences(of: "laugh-", with: "")
        XCTAssertFalse(app.buttons["artist-" + key].exists)
        _ = try await visitor.publish("小さな箱を予約しました。", slot: 9)
        try await visitor.laugh(at: key)
        tap(app.tabBars.buttons["お題一覧"])
        XCTAssertEqual(app.staticTexts["answer"].label, "今朝の忘れ物が、夕方の議題になった。")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.segmentedControls.buttons["保存済み"])
        XCTAssertTrue(app.images["first-laugh"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.images["first-laugh"].label, "最初の「笑った」が届きました")
        XCTAssertEqual(app.buttons["page-menu"].value as? String, "最初の「笑った」が届きました")
        picture("24-FirstLaugh")
        openShowcase()
        let selection = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'select-work-'")).firstMatch
        show(selection)
        let workCount = field("work-count")
        XCTAssertEqual(workCount.label, "0件を選択中、最大3件")
        let selectionY = selection.frame.midY
        tap(selection)
        XCTAssertEqual(workCount.label, "1件を選択中、最大3件")
        XCTAssertEqual(selection.frame.midY, selectionY, accuracy: 1)
        tap(selection)
        XCTAssertEqual(workCount.label, "0件を選択中、最大3件")
        XCTAssertEqual(selection.frame.midY, selectionY, accuracy: 1)
        tap(selection)
        XCTAssertTrue(selection.isSelected)
        let pen = field("pen")
        XCTAssertTrue(pen.waitForExistence(timeout: waitTime))
        XCTAssertTrue([XCUIElement.ElementType.textField, .textView].contains(pen.elementType))
        XCTAssertEqual(pen.label, "公開名（任意・16文字まで）")
        verifySingleInput(pen)
        verifyWritingInsets(pen)
        let save = app.buttons["save-showcase"]
        XCTAssertEqual(save.label, "匿名で代表作にする")
        XCTAssertTrue(app.staticTexts["name-visibility"].exists)
        tap(pen)
        pen.typeText("12345678901")
        let count = app.staticTexts["name-count"]
        XCTAssertFalse(count.exists)
        pen.typeText("2")
        XCTAssertTrue(count.waitForExistence(timeout: waitTime))
        XCTAssertEqual(count.label, "12文字、上限16文字")
        verifyWritingInsets(pen)
        pen.typeText("3456")
        XCTAssertEqual(count.label, "16文字、上限16文字")
        verifyWritingInsets(pen)
        XCTAssertTrue(save.isEnabled)
        pen.typeText("7")
        verifyWritingInsets(pen)
        XCTAssertFalse(count.exists)
        XCTAssertTrue(app.staticTexts["name-excess"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["name-excess"].label, "あと1文字減らしてください")
        XCTAssertFalse(save.isEnabled)
        picture("Copy-NameLimit")
        pen.typeText(XCUIKeyboardKey.return.rawValue)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(pen.value as? String, "12345678901234567")
        XCTAssertEqual(workCount.label, "1件を選択中、最大3件")
        XCTAssertFalse(save.isEnabled)
        pen.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
        pen.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 17))
        XCTAssertTrue(app.staticTexts["name-excess"].waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(save.label, "匿名で代表作にする")
        XCTAssertTrue(keyboard.waitForExistence(timeout: waitTime))
        pen.typeText("Taro")
        verifyWritingInsets(pen)
        XCTAssertTrue(app.staticTexts["name-excess"].waitForNonExistence(timeout: waitTime))
        XCTAssertEqual(save.label, "公開名付きで代表作にする")
        XCTAssertEqual(pen.value as? String, "Taro")
        picture("25-Showcase")
        button("save-showcase")
        XCTAssertTrue(app.buttons["showcase"].waitForExistence(timeout: waitTime))
        button("閉じる")
        tap(app.tabBars.buttons["お題一覧"])
        button("page-menu")
        XCTAssertTrue(app.buttons["もらった反応"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["showcase"].exists)
        XCTAssertFalse(app.buttons["代表作を選ぶ"].exists)
        XCTAssertFalse(app.buttons["代表作と公開名"].exists)
        button("もらった反応")
        let author = app.buttons["artist-" + key]
        show(author)
        let authorY = author.frame.midY
        tap(author)
        XCTAssertTrue(app.staticTexts["Taro"].waitForExistence(timeout: waitTime))
        picture("26-Portfolio")
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(author.waitForExistence(timeout: waitTime))
        XCTAssertEqual(author.frame.midY, authorY, accuracy: 1)
        tap(app.tabBars.buttons["お題一覧"])
        XCTAssertTrue(app.buttons["page-menu"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(field("first-laugh").exists)
        openShowcase()
        button("選択をすべて解除")
        XCTAssertTrue(app.staticTexts["unfeature-note"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["save-showcase"].label, "代表作と公開名を外す")
        picture("Copy-Unfeature")
        button("save-showcase")
        button("showcase")
        XCTAssertTrue(field("work-count").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("work-count").label, "0件を選択中、最大3件")
        XCTAssertTrue(selection.exists)
        tap(app.navigationBars.buttons.element(boundBy: 0))
        button("閉じる")
        tap(app.tabBars.buttons["お題一覧"])
        XCTAssertNotEqual(app.buttons["page-menu"].value as? String, "最初の「笑った」が届きました")
        button("history-0.9")
        button("visibility")
        withdrawPost()
        verifyVisibility("自分だけ")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["Taro"].exists)
    }

    private struct LocalWriter: Sendable {
        let token = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "").lowercased()

        func publish(_ text: String, slot: Int = 18) async throws -> String {
            let data = try await send(["action":"publish", "ticket":UUID().uuidString.lowercased(),
                                       "day":"2026-12-27", "slot":slot, "message":text])
            struct Published: Decodable { let post: String }
            return try JSONDecoder().decode(Published.self, from: data).post
        }

        func laugh(at post: String) async throws {
            _ = try await send(["action":"laugh", "post":post])
        }

        func erase() async throws {
            _ = try await send(["action":"erase"])
        }

        private func send(_ fields: [String:Any]) async throws -> Data {
            var request = URLRequest(url: URL(string: "http://127.0.0.1:8797/v2")!)
            request.httpMethod = "POST"
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: fields)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            return data
        }
    }

    private func withdrawPost() {
        button("withdraw")
        verifyWithdrawal()
        tap(app.alerts.buttons["公開を取り消す"])
        verifyVisibility("自分だけ")
    }

    private func verifyWithdrawal() {
        let notice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "もらった「笑った」")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: waitTime))
        XCTAssertTrue(notice.label.contains("この端末に保存したひとことは残ります"))
        XCTAssertTrue(notice.label.contains("このお題の投稿は読めなくなります"))
        XCTAssertTrue(app.alerts.buttons["キャンセル"].exists)
    }

    func testFlagChoiceBelongsToOnePostAndCanBeRemoved() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("On my way")
        let choice = app.switches["show-flag"].firstMatch
        XCTAssertFalse(choice.exists)
        selectAudience("同じお題の投稿者")
        show(choice)
        let initial = choice.frame
        _ = enableFlag()
        XCTAssertEqual(choice.frame, initial)
        picture("Flag-Compose")
        selectAudience("自分だけ")
        XCTAssertFalse(choice.exists)
        button("send")
        verifyVisibility("自分だけ")
        button("visibility")
        show(choice)
        let action = app.buttons["publish"]
        XCTAssertTrue(action.waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.frame.contains(action.frame))
        let publishFrame = action.frame
        let control = choice.switches.firstMatch
        if control.frame.maxY > publishFrame.minY { app.swipeUp() }
        let initialFrame = control.frame
        XCTAssertLessThanOrEqual(initialFrame.maxY, publishFrame.minY)
        XCTAssertTrue(control.isHittable)
        let detail = enableFlag()
        XCTAssertEqual(control.frame, initialFrame)
        XCTAssertEqual(action.frame, publishFrame)
        XCTAssertLessThanOrEqual(detail.frame.maxY, action.frame.minY)
        XCTAssertLessThanOrEqual(control.frame.maxY, action.frame.minY)
        XCTAssertTrue(action.isHittable)
        picture("Flag-Saved")
        control.tap()
        XCTAssertEqual(choice.value as? String, "0")
        XCTAssertEqual(control.frame, initialFrame)
        XCTAssertEqual(action.frame, publishFrame)
        _ = enableFlag()
        button("publish")
        verifyVisibility("公開中")
        button("see-world")
        XCTAssertTrue(app.staticTexts["On my way"].waitForExistence(timeout: waitTime))
        let flag = app.buttons["post-flag"].firstMatch
        show(flag)
        XCTAssertTrue(flag.label.contains("接続元"))
        picture("Flag-Post")
        tap(flag)
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: waitTime))
        picture("Flag-Details")
        tap(app.alerts.buttons["閉じる"])
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'options-'")).firstMatch
        tap(options)
        button("国旗を外す")
        XCTAssertTrue(flag.waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts["On my way"].exists)
        picture("Flag-Removed")
        tap(options)
        button("公開を取り消す")
        verifyWithdrawal()
        tap(app.alerts.buttons["公開を取り消す"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
    }

    func testPublicFromPrivateAndBack() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        XCTAssertFalse(app.buttons["new-circle"].exists)
        XCTAssertFalse(app.tabBars.buttons["輪"].exists)
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        let historyID = photo.identifier.replacingOccurrences(of: "photo-", with: "history-")
        func openSavedCaption() {
            tap(app.tabBars.buttons["お題一覧"])
            if !app.staticTexts["answer"].exists { button(historyID) }
            let answer = app.staticTexts["answer"]
            XCTAssertTrue(answer.waitForExistence(timeout: waitTime))
            XCTAssertEqual(answer.label, "The missing sock")
        }
        enterCaption("The missing sock")
        button("send")
        button("visibility")
        show(app.buttons["publish"])
        picture("14-Visibility")
        button("publish")
        verifyVisibility("公開中")
        picture("15-Public")
        button("see-world")
        XCTAssertTrue(app.staticTexts["The missing sock"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts["自分の投稿"].exists)
        XCTAssertTrue(app.staticTexts["このお題の投稿"].exists)
        XCTAssertEqual(app.buttons["all-photos"].label, "投稿一覧を見る")
        let empty = app.staticTexts["empty-world"]
        XCTAssertTrue(empty.waitForExistence(timeout: waitTime))
        XCTAssertEqual(empty.label, "このお題には、まだほかの投稿がありません")
        picture("16-World")
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'options-'")).firstMatch
        XCTAssertEqual(options.label, "投稿の操作")
        tap(options)
        button("公開を取り消す")
        verifyWithdrawal()
        picture("Copy-CancelWithdraw")
        tap(app.alerts.buttons["キャンセル"])
        XCTAssertTrue(app.staticTexts["The missing sock"].waitForExistence(timeout: waitTime))
        button("all-photos")
        XCTAssertTrue(app.staticTexts["The missing sock"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(empty.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["お題を見る"].exists)
        XCTAssertTrue(app.tabBars.buttons["お題"].isHittable)
        XCTAssertEqual(empty.label, "ほかの人の投稿はまだありません")
        picture("18-WorldEmpty")
        openSavedCaption()
        button("visibility")
        XCTAssertTrue(app.buttons["withdraw"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["withdraw"].label, "公開を取り消す")
        button("withdraw")
        verifyWithdrawal()
        picture("Copy-Withdraw")
        tap(app.alerts.buttons["公開を取り消す"])
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["locked-answer"].label, "The missing sock")
        XCTAssertFalse(app.staticTexts["自分の投稿"].exists)
        XCTAssertFalse(app.staticTexts["empty-world"].exists)
        picture("Copy-Withdrawn")
        openSavedCaption()
        verifyVisibility("自分だけ")
    }

    func testWriteAgainKeepsFirstPostAndRestoresAdditionalDraft() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("First answer")
        selectAudience("同じお題の投稿者")
        button("send")
        verifyVisibility("公開中")
        button("write-again")
        let input = field("caption")
        tap(input)
        input.typeText("Second answer")
        button("閉じる")
        app.terminate()
        open()
        button("write-again")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("caption").value as? String, "Second answer")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        selectAudience("同じお題の投稿者")
        button("send")
        XCTAssertTrue(app.buttons["choose-answer"].waitForExistence(timeout: waitTime))
        verifyVisibility("公開中")
        XCTAssertEqual(app.staticTexts["answer"].label, "Second answer")
        picture("Multiple-Answers")
        button("choose-answer")
        button("First answer")
        XCTAssertEqual(app.staticTexts["answer"].label, "First answer")
        button("visibility")
        button("withdraw")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "読めなくなります")).firstMatch.exists)
        button("公開を取り消す")
        verifyVisibility("自分だけ")
        XCTAssertTrue(app.buttons["see-world"].exists)
        button("choose-answer")
        button("Second answer")
        verifyVisibility("公開中")
    }

    func testDirectPublicAndDelete() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("This is the last one.")
        selectAudience("同じお題の投稿者")
        XCTAssertEqual(app.buttons["send"].label, "公開する")
        XCTAssertTrue(app.staticTexts["このお題でひとことを公開している人だけが読めます。はじめは名前を表示しません。"].exists)
        picture("17-Publish")
        button("send")
        XCTAssertTrue(app.buttons["send"].waitForNonExistence(timeout: 40))
        verifyVisibility("公開中")
        deleteAnswer(attachment: "Copy-Delete")
        tap(app.tabBars.buttons["みんなの投稿"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["This is the last one."].exists)
        picture("18-WorldLocked")
    }
    #endif

    #if HITOKOTO_LIVE_TESTS && targetEnvironment(simulator)
    #if HITOKOTO_TAP_TEST
    func testNotificationOpensItsPhotoFromHomeScreen() {
        if app.state != .notRunning { app.terminate() }
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let content = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "お題が届きました", "茶トラの猫")
        let banner = springboard.descendants(matching: .any).matching(content).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 70))
        XCTAssertTrue(banner.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let image = XCUIScreen.main.screenshot()
        banner.tap()
        let screenshot = XCTAttachment(screenshot: image)
        screenshot.name = "12-Banner"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: waitTime))
        XCTAssertTrue(app.buttons["photo-0.9"].waitForExistence(timeout: waitTime))
        picture("13-FromNotification")
    }
    #endif

    func testPhotoRemindersReconcileAndStop() {
        open()
        button("settings")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let status = app.staticTexts["notification-status"]
        func toggle(_ hour: Int, on: Bool) {
            let item = app.switches["notify-\(hour)"].firstMatch
            show(item)
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: waitTime), .completed)
            XCTAssertEqual(item.value as? String, on ? "0" : "1")
            item.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.50)).press(forDuration: 0.16)
            if on && hour == 9 {
                let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label == '許可' OR label == 'Allow'")).firstMatch
                if allow.waitForExistence(timeout: 6) { allow.tap() }
            }
            let switched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [switched], timeout: waitTime), .completed, item.description)
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 65), .completed)
            XCTAssertFalse(status.exists)
            XCTAssertFalse(app.buttons["retry-notifications"].exists)
        }
        toggle(9, on: true)
        toggle(18, on: true)
        picture("11-Scheduled")
        toggle(9, on: false)
        toggle(18, on: false)
        button("閉じる")
    }
    #endif
}
