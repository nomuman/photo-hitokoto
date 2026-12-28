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
        tap(app.segmentedControls.buttons["全員に公開"])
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
        field("caption").typeText(XCUIKeyboardKey.delete.rawValue)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: app.buttons["send"])
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
        XCTAssertEqual((field("caption").value as? String)?.count, 40)
        button("下書きを破棄")
        button("破棄して閉じる")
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
        button("more-record")
        button("一言とタグをコピー")
        XCTAssertTrue(app.staticTexts["一言とタグをコピーしました"].waitForExistence(timeout: waitTime))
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
        for (language, locale, title, action) in [
            ("en","en_US","Photo Hitokoto","Write a caption"),
            ("ko","ko_KR","사진에 한마디","한마디 쓰기"),
            ("es","es_ES","Foto Hitokoto","Escribir un pie de foto"),
            ("zh-Hans","zh_CN","看图说一句","写一句话"),
            ("zh-Hant","zh_TW","看圖說一句","寫一句話"),
            ("de","de_DE","Foto Hitokoto","Bildtext schreiben"),
            ("fr","fr_FR","Photo Hitokoto","Écrire une légende"),
            ("pt","pt_BR","Foto Hitokoto","Escrever legenda"),
            ("it","it_IT","Foto Hitokoto","Scrivi una didascalia"),
            ("id","id_ID","Foto Hitokoto","Tulis satu kalimat"),
            ("ar","ar_EG","صورة وكلمة","اكتب تعليقًا")
        ] {
            open(language, locale: locale)
            XCTAssertTrue(app.staticTexts[title].exists)
            XCTAssertEqual(app.buttons["write"].label, action)
            picture("13-" + language)
            app.terminate()
        }
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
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
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(app.staticTexts[japanese].waitForExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[english].exists)
        XCTAssertTrue(app.staticTexts[korean].exists)
        XCTAssertFalse(app.staticTexts["自分の投稿"].exists)
        button("laugh-" + first)
        let reaction = app.buttons["laugh-" + first]
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '1'"), object: reaction)
        await fulfillment(of: [updated], timeout: waitTime)
        picture("19-International")
        button("options-" + second)
        button("この人をブロック")
        button("ブロック")
        XCTAssertTrue(app.staticTexts[english].waitForNonExistence(timeout: waitTime))
        XCTAssertTrue(app.staticTexts[korean].exists)
        button("options-" + third)
        button("通報する")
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
    }

    private struct LocalWriter: Sendable {
        let token = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "").lowercased()

        func publish(_ text: String) async throws -> String {
            let data = try await send(["action":"publish", "ticket":UUID().uuidString.lowercased(),
                                       "day":"2026-12-27", "slot":18, "message":text])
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
        tap(app.tabBars.buttons["お題"])
        button("visibility")
        button("withdraw")
        verifyVisibility("自分だけ")
        button("see-world")
        XCTAssertTrue(app.buttons["all-photos"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["The missing sock"].exists)
        tap(app.tabBars.buttons["お題"])
        XCTAssertEqual(app.staticTexts["answer"].label,"The missing sock")
    }

    func testDirectPublicAndDelete() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Hitokoto-Preview-") == true)
        open()
        enterCaption("This is the last one.")
        tap(app.segmentedControls.buttons["全員に公開"])
        XCTAssertEqual(app.buttons["send"].label, "世界に公開")
        picture("17-Publish")
        button("send")
        XCTAssertTrue(app.buttons["send"].waitForNonExistence(timeout: 40))
        verifyVisibility("公開中")
        deleteAnswer()
        tap(app.tabBars.buttons["世界"])
        XCTAssertTrue(app.staticTexts["empty-world"].waitForExistence(timeout: waitTime))
        XCTAssertFalse(app.staticTexts["This is the last one."].exists)
        picture("18-WorldEmpty")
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
        verify("56件を予約済み")
        toggle(18, on: true)
        verify("56件を予約済み")
        XCTAssertFalse(status.label.contains("写真なし"))
        picture("11-Scheduled")
        toggle(9, on: false)
        verify("56件を予約済み")
        toggle(18, on: false)
        verify("通知はオフ")
        button("閉じる")
    }
    #endif
}
