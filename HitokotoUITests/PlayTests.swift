import XCTest

@MainActor
final class PlayTests: XCTestCase {
    private let app = XCUIApplication()
    private let waitTime: TimeInterval = 25
    private let fixture = UUID().uuidString

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func open(_ language: String = "ja", locale: String = "ja_JP", large: Bool = false) {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HITOKOTO_TEST_JOURNAL"] = fixture
        #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
        app.launchEnvironment["HITOKOTO_TEST_BLOCKED_CAPTION"] = "Free gift"
        #endif
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: waitTime))
    }

    private func show(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: waitTime), element.description)
        for _ in 0..<6 {
            if element.isHittable { return }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.60))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.25))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        XCTAssertTrue(element.isHittable, element.description)
    }

    private func tap(_ element: XCUIElement) {
        show(element)
        element.tap()
    }

    private func button(_ label: String) { tap(app.buttons[label].firstMatch) }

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

    private func enterCaption(_ value: String) {
        button("write")
        let input = field("caption")
        tap(input)
        input.typeText(value)
        XCTAssertTrue(app.buttons["send"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
    }

    private func deleteAnswer() {
        button("more-record")
        button("ひとことを削除")
        let notice = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "ほかのアプリで共有した画像は残ります")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: waitTime))
        picture("Copy-Delete")
        button("削除する")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
    }

    func testCaptionPersistsAndDeletesInHistory() {
        open()
        picture("01-Home")
        enterCaption("片方は南極です。")
        picture("02-Compose")
        button("send")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, "片方は南極です。")
        verifyVisibility("自分だけ")
        picture("03-Saved")
        app.terminate()
        open()
        XCTAssertEqual(app.staticTexts["answer"].label, "片方は南極です。")
        tap(app.tabBars.buttons["記録"])
        XCTAssertTrue(app.buttons["fastest"].waitForExistence(timeout: waitTime))
        picture("04-History")
        button("fastest")
        XCTAssertTrue(app.staticTexts["answer"].waitForExistence(timeout: waitTime))
        deleteAnswer()
        app.terminate()
        open()
        XCTAssertTrue(app.buttons["write"].exists)
        XCTAssertFalse(app.staticTexts["answer"].exists)
    }

    func testDraftSurvivesRelaunchAndDefaultsToPrivate() {
        open()
        enterCaption("Tomorrow")
        tap(app.segmentedControls.buttons["世界"])
        XCTAssertEqual(app.buttons["send"].label, "世界に公開")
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
        button("破棄して閉じる")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["Tomorrow"].exists)
    }

    func testRejectsTooLongAndSupportsClosing() {
        open()
        enterCaption(String(repeating: "a", count: 41))
        XCTAssertFalse(app.buttons["send"].isEnabled)
        let excess = app.staticTexts["excess-characters"]
        XCTAssertTrue(excess.waitForExistence(timeout: waitTime))
        XCTAssertEqual(excess.label, "あと1文字減らしてください")
        XCTAssertTrue(excess.isHittable)
        XCTAssertLessThanOrEqual(excess.frame.maxY, app.segmentedControls["audience"].frame.minY)
        picture("Copy-Limit")
        field("caption").typeText(XCUIKeyboardKey.delete.rawValue)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: app.buttons["send"])
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
        XCTAssertEqual((field("caption").value as? String)?.count, 40)
        XCTAssertFalse(excess.exists)
        button("下書きを破棄")
        button("破棄して閉じる")
    }

    func testFullDeletionExplainsWhatWillBeLostAndCanBeCanceled() {
        open()
        button("settings")
        button("erase-all")
        let dialog = app.alerts.firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: waitTime))
        let warning = dialog.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "元に戻せません")).firstMatch
        XCTAssertTrue(warning.exists)
        XCTAssertTrue(warning.label.contains("下書き"))
        XCTAssertFalse(warning.label.contains("輪"))
        picture("Copy-EraseAll")
        tap(dialog.buttons["キャンセル"])
        XCTAssertTrue(app.buttons["erase-all"].waitForExistence(timeout: waitTime))
    }

    func testAboutExplainsTimingAndHowToContactUs() {
        open()
        button("settings")
        button("写真と投稿について")
        let timing = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "お題を初めて開いてから保存するまで")).firstMatch
        XCTAssertTrue(timing.waitForExistence(timeout: waitTime))
        XCTAssertTrue(timing.label.contains("アプリを閉じている間"))
        let help = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "ベータフィードバックを送信")).firstMatch
        show(help)
        XCTAssertTrue(help.label.contains("投稿の「…」から通報"))
        picture("Copy-About")
    }

    func testPhotoZoomSettingsAndTranslationExamples() {
        open()
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        tap(photo)
        button("拡大")
        button("縮小")
        button("閉じる")
        button("settings")
        XCTAssertTrue(app.switches["notify-9"].firstMatch.waitForExistence(timeout: waitTime))
        picture("08-Settings")
        if #available(iOS 18, *) {
            button("翻訳の例")
            XCTAssertTrue(app.navigationBars["翻訳の例"].waitForExistence(timeout: waitTime))
            XCTAssertTrue(app.staticTexts["This meeting could have been a walk."].waitForExistence(timeout: waitTime))
            picture("09-Examples")
        }
    }

    func testLargeTypeCanOpenComposer() {
        open(large: true)
        picture("10-Large")
        button("write")
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        picture("11-LargeCompose")
        button("閉じる")
        XCTAssertTrue(app.buttons["write"].waitForExistence(timeout: waitTime))
    }

    func testSharingStartsOnDeviceWithoutPublishing() {
        open()
        enterCaption("Such a long walk.")
        button("send")
        XCTAssertEqual(app.buttons["more-record"].label, "ひとことの操作")
        XCTAssertEqual(app.buttons["share-record"].label, "画像を共有")
        button("more-record")
        button("ひとことをタグ付きでコピー")
        XCTAssertTrue(app.staticTexts["ひとことをタグ付きでコピーしました"].waitForExistence(timeout: waitTime))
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
        for (language, locale, title, action, disclosure) in [
            ("ja", "ja_JP", "写真でひとこと", "ひとことを書く", "AI生成写真"),
            ("en", "en_US", "Photo Hitokoto", "Write a caption", "AI photo"),
            ("ko", "ko_KR", "사진에 한마디", "한마디 쓰기", "AI 생성 사진"),
            ("es", "es_ES", "Foto Hitokoto", "Escribir un pie de foto", "Foto con IA"),
            ("zh-Hans", "zh_CN", "看图说一句", "写一句话", "AI生成图片"),
            ("zh-Hant", "zh_TW", "看圖說一句", "寫一句話", "AI 生成照片"),
            ("de", "de_DE", "Foto Hitokoto", "Bildtext schreiben", "KI-Foto"),
            ("fr", "fr_FR", "Photo Hitokoto", "Écrire une légende", "Photo IA"),
            ("pt", "pt_BR", "Foto Hitokoto", "Escrever legenda", "Foto gerada por IA"),
            ("it", "it_IT", "Foto Hitokoto", "Scrivi una didascalia", "Foto IA"),
            ("id", "id_ID", "Foto Hitokoto", "Tulis satu kalimat", "Foto buatan AI"),
            ("ar", "ar_EG", "صورة وكلمة", "اكتب تعليقًا", "صورة مولّدة بالذكاء الاصطناعي")
        ] {
            open(language, locale: locale)
            XCTAssertTrue(app.staticTexts[title].exists)
            XCTAssertEqual(app.buttons["write"].label, action)
            let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
            XCTAssertTrue(photo.label.hasPrefix(disclosure + " · "), "\(language) \(photo.label)")
            picture("13-" + language)
            app.terminate()
        }
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    private func openFirstDay(slot: Int) {
        tap(app.tabBars.buttons["記録"])
        let search = field("search")
        if search.exists, search.value as? String != "2026-12-27" {
            tap(search)
            search.typeText("2026-12-27\n")
        }
        button("history-0.\(slot)")
    }

    func testWorldResumesDraftAndPrivateSaveStaysLocked() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        tap(app.tabBars.buttons["世界"])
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
        XCTAssertEqual(write.label, "続きを書く")
        tap(write)
        XCTAssertTrue(field("caption").waitForExistence(timeout: waitTime))
        XCTAssertEqual(field("caption").value as? String, "My first thought")
        XCTAssertEqual(app.buttons["send"].label, "自分だけに保存")
        button("send")
        XCTAssertTrue(app.buttons["all-photos"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.buttons[photoID].exists)
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertEqual(write.label, "公開範囲を選ぶ")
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
        XCTAssertTrue(field("answer-first").exists)
        XCTAssertFalse(app.buttons["see-world"].exists)
        openFirstDay(slot: 9)
        enterCaption("大きい方は来客用です。")
        button("閉じる")
        XCTAssertTrue(app.staticTexts["大きい方は来客用です。"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[morning].exists)
        XCTAssertFalse(app.staticTexts[evening].exists)
        picture("Locked-World")

        openFirstDay(slot: 9)
        button("write")
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        picture("Private-Morning")
        button("world-visibility")
        XCTAssertTrue(app.buttons["publish"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["publish"].label, "世界に公開")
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
        XCTAssertTrue(app.buttons["all-photos"].waitForExistence(timeout: waitTime))
        XCTAssertTrue(field("world-locked").exists)
        XCTAssertFalse(app.staticTexts[evening].exists)
        XCTAssertEqual(app.buttons["answer-world-0.18"].label, "公開範囲を選ぶ")
        picture("Private-Evening")
        button("answer-world-0.18")
        button("publish")
        XCTAssertTrue(app.staticTexts[evening].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[morning].exists)
        picture("Published-Evening")

        openFirstDay(slot: 18)
        verifyVisibility("公開中")
        button("visibility")
        button("withdraw")
        verifyVisibility("自分だけ")
        XCTAssertEqual(app.staticTexts["answer"].label, "本日の議題は、おやつです。")
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[evening].exists)
        picture("Withdrawn-Evening")
        button("all-photos")
        XCTAssertTrue(app.staticTexts[morning].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[evening].exists)
        openFirstDay(slot: 9)
        button("visibility")
        button("withdraw")
        verifyVisibility("自分だけ")
    }

    func testRejectedCaptionCanBeEditedOrKeptPrivateButNotRepublished() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        let reason = "宣伝や勧誘を含むひとことは公開できません。"
        open()
        enterCaption("Free gift")
        tap(app.segmentedControls.buttons["世界"])
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        XCTAssertEqual(error.label, reason)
        XCTAssertFalse(app.buttons["send"].isEnabled)
        XCTAssertEqual(field("caption").value as? String, "Free gift")
        picture("Review-Composer")
        button("閉じる")
        XCTAssertTrue(field("answer-first").waitForExistence(timeout: waitTime))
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
        picture("Review-Saved")
        button("閉じる")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        XCTAssertTrue(app.buttons["world-visibility"].waitForExistence(timeout: waitTime))
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
    }

    func testEditingRejectedCaptionReenablesPublicSubmission() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("Free gift")
        tap(app.segmentedControls.buttons["世界"])
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        tap(app.segmentedControls.buttons["自分だけ"])
        XCTAssertTrue(app.buttons["send"].isEnabled)
        XCTAssertFalse(error.exists)
        tap(app.segmentedControls.buttons["世界"])
        XCTAssertFalse(app.buttons["send"].isEnabled)
        let input = field("caption")
        tap(input)
        input.typeText(" for the cat")
        XCTAssertTrue(error.waitForNonExistence(timeout: waitTime))
        let edited = try XCTUnwrap(input.value as? String)
        XCTAssertTrue(edited.contains("the cat"))
        button("send")
        verifyVisibility("公開中")
        XCTAssertTrue(app.buttons["see-world"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.staticTexts["answer"].label, edited.trimmingCharacters(in: .whitespacesAndNewlines))
        deleteAnswer()
    }

    func testContactDetailsCanOnlyBeSavedPrivately() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("09000000000")
        tap(app.segmentedControls.buttons["世界"])
        button("send")
        let error = app.staticTexts["error"]
        XCTAssertTrue(error.waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.buttons["send"].isEnabled)
        tap(app.segmentedControls.buttons["自分だけ"])
        XCTAssertTrue(error.waitForNonExistence(timeout: waitTime))
        button("send")
        verifyVisibility("自分だけ")
        XCTAssertEqual(app.staticTexts["answer"].label, "09000000000")
        XCTAssertFalse(app.buttons["see-world"].exists)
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
        tap(app.segmentedControls.buttons["世界"])
        button("send")
        verifyVisibility("公開中")
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(app.staticTexts[japanese].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[english].exists)
        XCTAssertTrue(app.staticTexts[korean].exists)
        XCTAssertTrue(app.staticTexts["自分の投稿"].exists)
        button("laugh-" + first)
        let reaction = app.buttons["laugh-" + first]
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '1'"), object: reaction)
        await fulfillment(of: [updated], timeout: waitTime)
        picture("19-International")
        button("options-" + second)
        button("この人をブロック")
        let undo = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "「ブロックと非表示」から解除できます")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: waitTime))
        picture("Copy-Block")
        button("ブロック")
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
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(app.staticTexts[english].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts[korean].exists)
        openFirstDay(slot: 18)
        button("visibility")
        button("withdraw")
        verifyVisibility("自分だけ")
    }

    private struct LocalWriter: Sendable {
        let token = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "").lowercased()

        func publish(_ text: String, slot: Int = 18) async throws -> String {
            let data = try await send(["action":"publish", "ticket":UUID().uuidString.lowercased(),
                                       "day":"2026-12-27", "slot":slot, "message":text])
            struct Published: Decodable { let post: String }
            return try JSONDecoder().decode(Published.self, from: data).post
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

    func testPublicFromPrivateAndBack() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        XCTAssertFalse(app.buttons["new-circle"].exists)
        XCTAssertFalse(app.tabBars.buttons["輪"].exists)
        let photo = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-'")).firstMatch
        let historyID = photo.identifier.replacingOccurrences(of: "photo-", with: "history-")
        func openSavedCaption() {
            tap(app.tabBars.buttons["記録"])
            button(historyID)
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
        picture("16-World")
        button("all-photos")
        XCTAssertTrue(app.staticTexts["The missing sock"].waitForExistence(timeout: waitTime))
        openSavedCaption()
        button("visibility")
        XCTAssertTrue(app.buttons["withdraw"].waitForExistence(timeout: waitTime))
        XCTAssertEqual(app.buttons["withdraw"].label, "公開を取り消す")
        button("withdraw")
        verifyVisibility("自分だけ")
        XCTAssertFalse(app.buttons["see-world"].exists)
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(field("world-locked").waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["The missing sock"].exists)
        openSavedCaption()
    }

    func testDirectPublicAndDelete() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("This is the last one.")
        tap(app.segmentedControls.buttons["世界"])
        XCTAssertEqual(app.buttons["send"].label, "世界に公開")
        XCTAssertTrue(app.staticTexts["同じお題に投稿した人が読めます。名前は表示されません。"].exists)
        picture("17-Publish")
        button("send")
        XCTAssertTrue(app.buttons["send"].waitForNonExistence(timeout: 40))
        verifyVisibility("公開中")
        deleteAnswer()
        tap(app.tabBars.buttons["世界"])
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
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'お題が届きました'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 70))
        let description = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "茶トラの猫")).firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        XCTAssertTrue(banner.isHittable)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "12-Banner"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        banner.tap()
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
        }
        func verify(_ phrase: String) {
            let predicate = NSPredicate(format: "label CONTAINS %@", phrase)
            let ready = XCTNSPredicateExpectation(predicate: predicate, object: status)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 65), .completed, status.label)
        }
        toggle(9, on: true)
        verify("56件予約しました")
        toggle(18, on: true)
        verify("56件予約しました")
        XCTAssertFalse(status.label.contains("写真なし"))
        picture("11-Scheduled")
        toggle(9, on: false)
        verify("56件予約しました")
        toggle(18, on: false)
        verify("通知はオフ")
        button("閉じる")
    }
    #endif
}
