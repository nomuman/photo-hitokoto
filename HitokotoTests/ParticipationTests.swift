import UIKit
import XCTest
@testable import Hitokoto

final class ParticipationTests: XCTestCase {
    private let first = Topic(day: 0, slot: .morning)
    private let second = Topic(day: 0, slot: .evening)

    func testPublicNameDefaultRequiresSuccessfulPublicationAndSurvivesRelaunch() throws {
        let file = JournalFile(directory: try folder())
        var journal = Journal()
        XCTAssertNil(journal.lastNameChoice)
        let named = try journal.save("朝", for: first, at: first.release, publish: true, pen: "こよみ")
        var firstLink = try XCTUnwrap(named.publication)
        XCTAssertNil(journal.lastNameChoice)
        firstLink.state = .visible
        firstLink.post = UUID().uuidString
        try journal.setPublication(firstLink, for: named)
        _ = try file.write(journal)
        journal = try file.load()
        XCTAssertEqual(journal.lastNameChoice?.pen, "こよみ")
        _ = try journal.save("非公開", for: second, at: second.release)
        let delayed = try journal.save("途中", for: second, at: second.release, publish: true, pen: "こよみ")
        XCTAssertEqual(journal.lastNameChoice?.pen, "こよみ")
        let hidden = try journal.save("夕", for: second, at: second.release.addingTimeInterval(2), publish: true)
        var secondLink = try XCTUnwrap(hidden.publication)
        secondLink.state = .visible
        try journal.setPublication(secondLink, for: hidden)
        var late = try XCTUnwrap(delayed.publication)
        late.state = .visible
        try journal.setPublication(late, for: delayed)
        _ = try file.write(journal)
        journal = try file.load()
        XCTAssertNil(journal.lastNameChoice?.pen)
        XCTAssertEqual(journal.publicName, "こよみ")
        journal.clearWorld()
        XCTAssertNil(journal.publicName)
        XCTAssertNil(journal.lastNameChoice)
    }

    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    @MainActor
    func testInitialScreenPreferenceAndPriorJournals() throws {
        let file = JournalFile(directory: try folder())
        let newReader = Notebook(file: file)
        XCTAssertEqual(newReader.tab, .today)
        XCTAssertEqual(newReader.timeline.shelf, .picks)
        newReader.note { $0.opensReader = true }
        XCTAssertEqual(Notebook(file: file).tab, .today)
        newReader.note { $0.opensReader = false }
        XCTAssertEqual(Notebook(file: file).tab, .today)
        var old = Journal()
        old.nickname = "過去の名前"
        old.drafts[first.id] = "考え中"
        old.hasJoined = true
        try file.write(old)
        let reopened = Notebook(file: file)
        XCTAssertFalse(reopened.readError)
        XCTAssertEqual(reopened.tab, .today)
        XCTAssertEqual(reopened.journal, old)
        reopened.note { $0.opensReader = true }
        XCTAssertEqual(Notebook(file: file).tab, .today)
        let privateRecord = try reopened.change { try $0.save("一言", for: second, at: second.release) }
        XCTAssertEqual(Notebook(file: file).tab, .today)
        XCTAssertFalse(reopened.journal.usesWorld)
        XCTAssertTrue(reopened.journal.published.isEmpty)
        try reopened.change {
            try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: privateRecord)
        }
        XCTAssertEqual(Notebook(file: file).tab, .world)
        try reopened.change { try $0.setPublication(nil, for: privateRecord) }
        XCTAssertEqual(Notebook(file: file).tab, .today)
    }

    func testOnlyCanonicalLinksReturnToTheSharedPhoto() throws {
        for topic in [first, second, Topic(day: 32, slot: .morning), Topic(day: 365, slot: .morning)] {
            XCTAssertEqual(Topic(link: topic.link), topic)
            XCTAssertEqual(Topic(link: URL(string: "hitokoto://photo/" + topic.id)!), topic)
        }
        let base = WorldAPI.origin.absoluteString
        for raw in [
            "hitokoto://photo/01.9", "hitokoto://photo/0.9#extra", "hitokoto://other/0.9",
            "hitokoto://photo/0.9?post=abc", "hitokoto://name@photo/0.9", "hitokoto://photo/0.%39",
            "https://example.org/photo/0.9", base + "/photo/-1.9", base + "/photo/0.9/",
            base + "/photo/0.19", base + "/photo/0.9?name=test", base + "/invite"
        ] { XCTAssertNil(Topic(link: try XCTUnwrap(URL(string: raw))), raw) }
        XCTAssertNotNil(Topic(day: 31, slot: .evening).firstYearPicture)
        XCTAssertNotNil(Topic(day: 32, slot: .morning).firstYearPicture)
    }

    @MainActor
    func testLinkWaitsForOpenComposerAndNeverPublishes() throws {
        let model = Notebook(file: JournalFile(directory: try folder()))
        model.page = .compose(first)
        model.note { $0.drafts[first.id] = "続きはあとで" }
        model.receive(.prompt(second))
        XCTAssertEqual(model.page?.id, "compose" + first.id)
        model.page = nil
        model.resumeEvent()
        XCTAssertEqual(model.topic, second)
        XCTAssertEqual(model.tab, .today)
        XCTAssertTrue(model.journal.notificationOpens.isEmpty)
        XCTAssertEqual(model.journal.drafts[first.id], "続きはあとで")
        XCTAssertTrue(model.journal.records.isEmpty)
        XCTAssertFalse(model.journal.usesWorld)
        model.receive(.prompt(Topic.next(at: Date())))
        XCTAssertEqual(model.topic, second)
        XCTAssertNotNil(model.message)
    }

    @MainActor
    func testSendingOnlyAPromptExcludesPrivateTextAndRefusesAnEarlyPreview() async throws {
        let photos = try PhotoFixtures.store(self)
        var journal = Journal()
        journal.nickname = "公開しない名前"
        let record = try journal.save("秘密の答え", for: second, at: second.release)
        let prompt = try await SocialPost(prompt: second, now: second.release, photos: photos)
        XCTAssertEqual(prompt.body, second.link.absoluteString)
        XCTAssertFalse(prompt.body.contains(record.text))
        XCTAssertFalse(prompt.body.contains(journal.nickname))
        XCTAssertFalse(prompt.body.contains(record.id))
        XCTAssertEqual(prompt.image.size, CGSize(width: 1200, height: 1014))
        do {
            _ = try await SocialPost(prompt: second, now: first.release, photos: photos)
            XCTFail("Early prompt")
        } catch Problem.future {}
        let attachment = XCTAttachment(image: prompt.image)
        attachment.name = "30-Prompt"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testBothSharedImagesKeepTheFooterBelowThePhotoAndCaption() async throws {
        let photos = try PhotoFixtures.store(self)
        var book = Journal()
        let record = try book.save(String(repeating: "笑", count: 60), for: second, at: second.release)
        for post in [try await SocialPost(prompt: second, now: second.release, photos: photos), try await SocialPost(record, photos: photos)] {
            let image = try XCTUnwrap(post.image.cgImage)
            let footer = CGRect(x: 40, y: image.height - 84, width: 358, height: 74)
            XCTAssertGreaterThan(footer.minY, post.image.size.height == 1200 ? 1106 : 880)
            let mark = try XCTUnwrap(image.cropping(to: footer))
            let context = try XCTUnwrap(CGContext(data: nil, width: mark.width, height: mark.height, bitsPerComponent: 8,
                                                  bytesPerRow: 4 * mark.width, space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(mark, in: CGRect(origin: .zero, size: footer.size))
            let channels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            var red = 0
            var ink = 0
            for pixel in 0..<(mark.width * mark.height) {
                let i = pixel * 4
                if pixel % mark.width < 55 && channels[i] > 180 && channels[i+1] < 100 && channels[i+2] < 100 { red += 1 }
                if pixel % mark.width > 70 && channels[i] < 100 && channels[i+1] < 100 && channels[i+2] < 100 { ink += 1 }
            }
            if Brand.current != nil { XCTAssertGreaterThan(red, 200) }
            XCTAssertGreaterThan(ink, 1000)
        }
    }

    func testOldServersAreOnlyUsedForStatusAndRemoval() {
        for action in [Command.Action.status, .withdraw, .erase] {
            XCTAssertTrue(Command(action: action).compatibleWithV2)
        }
        for action in [Command.Action.publish, .feed, .report, .laugh, .showcase] {
            XCTAssertFalse(Command(action: action).compatibleWithV2)
        }
        for shelf in Shelf.allCases {
            XCTAssertFalse(Command.page(for: nil, before: nil, shelf: shelf).compatibleWithV2)
        }
    }

    func testRetiredSelectionsAreIgnoredWithoutLosingAnswersOrDrafts() throws {
        let file = JournalFile(directory: try folder())
        var journal = Journal()
        let saved = try journal.save("散歩に行こう", for: second, at: second.release)
        try journal.setPublication(Publication(state: .visible, post: UUID().uuidString), for: saved)
        journal.drafts[first.id] = "途中の一言"
        try file.write(journal)
        func fields() throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        }
        var old = try fields()
        old["weeklyTopic"] = ["day": 5, "slot": 9]
        old["favoriteExamples"] = ["dog-0", "dog-1"]
        try JSONSerialization.data(withJSONObject: old).write(to: file.url)
        let restored = try file.load()
        XCTAssertEqual(restored, journal)
        try file.write(restored)
        let current = try fields()
        XCTAssertNil(current["weeklyTopic"])
        XCTAssertNil(current["favoriteExamples"])
        XCTAssertEqual(try file.load(), journal)
    }

    @MainActor
    func testReaderCanRetracePhotoAndAuthorWithoutCachingDeletedText() throws {
        let model = Notebook(file: JournalFile(directory: try folder()))
        model.showShelf(.liked)
        model.showShelf(.portfolio, author: "writer")
        model.showWorld(second)
        XCTAssertTrue(model.canReturnToReading)
        model.returnToReading()
        XCTAssertEqual(model.timeline.shelf, .portfolio)
        XCTAssertEqual(model.timeline.author, "writer")
        XCTAssertTrue(model.timeline.posts.isEmpty)
        model.returnToReading()
        XCTAssertEqual(model.timeline.shelf, .liked)
        XCTAssertFalse(model.canReturnToReading)
        model.showWorld(second)
        model.showShelf(.latest)
        XCTAssertFalse(model.canReturnToReading)
    }

    @MainActor
    func testShelfTransitionDiscardsOtherReadersResults() {
        let timeline = Timeline()
        timeline.select(nil, shelf: .portfolio, author: "one")
        let generation = timeline.refreshID
        timeline.select(nil, shelf: .portfolio, author: "two")
        XCTAssertGreaterThan(timeline.refreshID, generation)
        timeline.select(first)
        XCTAssertNil(timeline.author)
        XCTAssertEqual(timeline.filter, first)
        XCTAssertEqual(timeline.shelf, .latest)
        XCTAssertNil(timeline.next)
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    @MainActor
    func testPublishingEachSlotIsRequiredAcrossShelvesAndDeletionClearsCachedAnswers() async throws {
        let home = try folder()
        let author = Notebook(file: JournalFile(directory: home.appending(path: "writer")), api: WorldAPI(account: UUID().uuidString), moderator: CaptionModerator { _ in .allow })
        let reader = Notebook(file: JournalFile(directory: home.appending(path: "reader")), api: WorldAPI(account: UUID().uuidString), moderator: CaptionModerator { _ in .allow })
        try XCTSkipUnless(WorldAPI.service.host == "127.0.0.1")
        let accounts = [author.api, reader.api]
        addTeardownBlock {
            for api in accounts {
                guard await api.hasIdentity() else { continue }
                let result: Receipt = try await api.send(Command(action: .erase))
                XCTAssertTrue(result.ok)
                try await api.clearIdentity()
            }
        }
        try await author.save("朝だけの投稿", for: first, publish: true)
        try await author.save("夕方だけの投稿", for: second, publish: true)
        let works = Set(author.journal.published.compactMap { $0.publication?.post })
        try await author.saveShowcase(works: works, pen: "作者")
        reader.note { $0.drafts[first.id] = "下書き" }
        reader.showWorld(first)
        await reader.timeline.load(reader.api)
        XCTAssertFalse(reader.journal.hasPublishedAnswer(for: first))
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await reader.save("自分の朝", for: first, publish: false)
        XCTAssertFalse(reader.journal.usesWorld)
        XCTAssertFalse(reader.journal.hasPublishedAnswer(for: second))
        XCTAssertFalse(reader.journal.hasPublishedAnswer(for: first))
        try await reader.publish(try XCTUnwrap(reader.journal.answers(for: first).first))
        reader.showShelf(.latest)
        await reader.timeline.load(reader.api)
        let one = try XCTUnwrap(reader.timeline.posts.first { $0.message == "朝だけの投稿" })
        XCTAssertFalse(reader.timeline.posts.contains { $0.topic == second })
        try await reader.laugh(one)
        reader.showWorld(second)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await reader.save("自分の夕方", for: second, publish: true)
        try await reader.makePrivate(try XCTUnwrap(reader.journal.answers(for: second).first))
        XCTAssertFalse(reader.journal.hasPublishedAnswer(for: second))
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await reader.publish(try XCTUnwrap(reader.journal.answers(for: second).first))
        XCTAssertTrue(reader.journal.hasPublishedAnswer(for: second))
        await reader.timeline.load(reader.api)
        let two = try XCTUnwrap(reader.timeline.posts.first { $0.message == "夕方だけの投稿" })
        try await reader.laugh(two)
        reader.showShelf(.portfolio, author: one.author)
        await reader.timeline.load(reader.api)
        XCTAssertEqual(Set(reader.timeline.posts.map(\.id)), works)
        try await reader.delete(try XCTUnwrap(reader.journal.answers(for: first).first))
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        XCTAssertFalse(one.visible(in: reader.journal))
        XCTAssertTrue(two.visible(in: reader.journal))
        for shelf in [Shelf.latest, .picks, .liked, .portfolio] {
            reader.showShelf(shelf, author: shelf == .portfolio ? one.author : nil)
            await reader.timeline.load(reader.api)
            XCTAssertNil(reader.timeline.error)
            XCTAssertTrue(reader.timeline.posts.allSatisfy { $0.topic == second })
            if shelf == .liked || shelf == .portfolio { XCTAssertTrue(reader.timeline.lockedTopics.isEmpty) }
            if shelf != .picks { XCTAssertTrue(reader.timeline.posts.contains { $0.id == two.id }) }
        }
        reader.showWorld(first)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await reader.delete(try XCTUnwrap(reader.journal.answers(for: second).first))
        reader.showShelf(.liked)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        XCTAssertFalse(try reader.file.load().hasPublishedAnswer(for: second))
    }

    @MainActor
    func testTwoPeopleReactRevisitShowOnlyChosenWorkAndWithdraw() async throws {
        let dir = try folder()
        try XCTSkipUnless(WorldAPI.service.host == "127.0.0.1")
        let author = Notebook(file: JournalFile(directory: dir.appending(path: "one")), api: WorldAPI(account: UUID().uuidString), moderator: CaptionModerator { _ in .allow })
        let reader = Notebook(file: JournalFile(directory: dir.appending(path: "two")), api: WorldAPI(account: UUID().uuidString), moderator: CaptionModerator { _ in .allow })
        let apis = [author.api, reader.api]
        addTeardownBlock {
            for api in apis {
                if await api.hasIdentity() {
                    let receipt: Receipt = try await api.send(Command(action: .erase))
                    XCTAssertTrue(receipt.ok)
                    try await api.clearIdentity()
                }
            }
        }

        author.note { $0.nickname = "以前の名前" }
        let phrase = String(repeating: "絵", count: 59) + "👩‍🚀"
        try await author.save(phrase, for: first, publish: true, pen: "こたつ")
        try await author.save("内緒のひとこと", for: second, publish: false)
        let published = try XCTUnwrap(author.journal.answers(for: first).first)
        let id = try XCTUnwrap(published.publication?.post)
        reader.showWorld(first)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await reader.save("別の答え", for: first, publish: false)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        let before = await reader.api.hasIdentity()
        XCTAssertFalse(before)
        try await reader.publish(try XCTUnwrap(reader.journal.answers(for: first).first))
        await reader.timeline.load(reader.api)
        let post = try XCTUnwrap(reader.timeline.posts.first { $0.id == id })
        XCTAssertEqual(post.message, phrase)
        XCTAssertFalse(post.mine)
        XCTAssertNil(post.pen)
        XCTAssertEqual(post.signature, "こたつ")
        do {
            try await reader.save("書き直さないで済む", for: second, publish: true, pen: "こたつ")
            XCTFail("Duplicate name")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "nameTaken")
        }
        XCTAssertEqual(try reader.file.load().drafts[second.id], "書き直さないで済む")
        XCTAssertTrue(reader.journal.answers(for: second).isEmpty)
        XCTAssertNil(reader.journal.publicName)
        let identity = await reader.api.hasIdentity()
        XCTAssertTrue(identity)
        try await reader.laugh(post)
        reader.showShelf(.liked)
        await reader.timeline.load(reader.api)
        XCTAssertEqual(reader.timeline.posts.map(\.id), [id])
        XCTAssertEqual(reader.timeline.posts[0].laughs, 1)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(reader.journal), as: UTF8.self).contains(phrase))

        await author.feedback.load(author.api)
        let received = try XCTUnwrap(author.feedback.posts.first)
        XCTAssertEqual(received.id, id)
        XCTAssertTrue(received.mine)
        XCTAssertNil(author.journal.seenLaughs)
        XCTAssertEqual(author.unreadLaughs, [published.topic])
        author.markSeen(received)
        XCTAssertTrue(author.unreadLaughs.isEmpty)
        XCTAssertTrue(try author.file.load().seenLaughs?.contains(id) == true)

        try await author.saveShowcase(works: [id], pen: "こたつ")
        reader.showShelf(.portfolio, author: post.author)
        await reader.timeline.load(reader.api)
        XCTAssertEqual(reader.timeline.posts.map(\.id), [id])
        XCTAssertEqual(reader.timeline.posts.first?.pen, "こたつ")
        reader.note { $0.blocked[post.author] = "test" }
        XCTAssertFalse(post.visible(in: reader.journal))
        reader.note { $0.blocked.removeAll() }
        try await author.saveShowcase(works: [], pen: "こたつ")
        await reader.timeline.load(reader.api, force: true)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        try await author.saveShowcase(works: [id], pen: "")
        try await author.makePrivate(published)
        XCTAssertFalse(author.journal.seenLaughs?.contains(id) == true)
        await reader.timeline.load(reader.api, force: true)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        reader.showShelf(.liked)
        await reader.timeline.load(reader.api)
        XCTAssertTrue(reader.timeline.posts.isEmpty)
        XCTAssertTrue(author.feedback.posts.isEmpty)
        XCTAssertEqual(author.journal.answers(for: first).first?.text, phrase)
        XCTAssertNil(author.journal.answers(for: second).first?.publication)

        try await reader.erase(.world)
        XCTAssertFalse(reader.journal.usesWorld)
    }
    #endif
}

#if DEBUG && targetEnvironment(simulator)
private final class CompatibilityServer: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var limited = Set<URL>()
    private static var requests: [String: [String]] = [:]
    private static var delays = [String: (XCTestExpectation, DispatchGroup)]()

    static func pause(_ route: String, until expectation: XCTestExpectation) -> () -> Void {
        let group = DispatchGroup()
        group.enter()
        lock.withLock { delays[route] = (expectation, group) }
        return {
            _ = lock.withLock { delays.removeValue(forKey: route) }
            group.leave()
        }
    }

    static func recorded(_ key: String) -> [String] {
        lock.withLock { requests.removeValue(forKey: key) ?? [] }
    }

    private func record(_ url: URL) {
        let key = url.deletingLastPathComponent().lastPathComponent
        guard key.hasPrefix("store-") else { return }
        var body = request.httpBody ?? Data()
        if body.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 1024)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
        }
        let input = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        let action = input?["action"] as? String ?? "unknown"
        let proof = (input?["appTransaction"] as? String).map { $0 == "fresh" ? "+fresh" : "+proof" } ?? ""
        Self.lock.withLock { Self.requests[key, default: []].append(url.lastPathComponent + "/" + action + proof) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "127.0.0.1", request.httpMethod == "POST" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        if url.path == "/timeout/v3" {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        record(url)
        let status: Int
        let response: String
        var headers = [String: String]()
        switch url.path {
        case let path where path.hasPrefix("/store-stale-") && path.hasSuffix("/v4") &&
            Self.lock.withLock({ Self.limited.insert(url).inserted }):
            status = 403
            response = #"{"error":"store"}"#
        case let path where path.hasPrefix("/store-deny-"):
            status = 403
            response = #"{"error":"suspended"}"#
        case let path where path.hasPrefix("/store-recheck-"):
            status = 403
            response = #"{"error":"storeRequired"}"#
        case let path where path.hasPrefix("/store-absent-") || (path.hasPrefix("/store-legacy-") && path.hasSuffix("/v3")):
            status = 404
            response = #"{"error":"route"}"#
        case let path where (path.hasPrefix("/limited-") || path.hasPrefix("/noheader-")) &&
            Self.lock.withLock({ Self.limited.insert(url).inserted }):
            status = 429
            if path.hasPrefix("/limited-") { headers["Retry-After"] = "1" }
            response = ""
        case "/missing/v3":
            status = 404
            response = #"{"error":"route"}"#
        case "/gone/v3":
            status = 404
            response = #"{"error":"gone"}"#
        case let path where path == "/unavailable/v3" || path.hasPrefix("/store-offline-"):
            status = 503
            response = #"{"error":"unavailable"}"#
        case "/malformed/v3":
            status = 200
            response = "{}"
        case "/unanswered/v3":
            status = 200
            response = #"{"items":[],"locked":[{"day":"2026-12-27","slot":18}],"next":7}"#
        case "/revoked/v3":
            status = 200
            response = #"{"items":[],"locked":[{"day":"2026-12-27","slot":9}],"next":null}"#
        case let path where path.hasPrefix("/reactions-"):
            status = 200
            response = #"{"ok":true,"laughs":2}"#
        case let path where path.hasPrefix("/feed-delay-"):
            status = 200
            response = """
            {"items":[
            {"id":"example","author":"a","day":"2026-12-27","slot":9,"message":"朝","laughs":1,"reacted":false,"best":false},
            {"id":"hidden","author":"b","day":"2026-12-27","slot":9,"message":"別","laughs":0,"reacted":false,"best":false},
            {"id":"own","author":"me","day":"2026-12-27","slot":9,"message":"自分","ticket":"mine","country":"JP","laughs":0,"reacted":false,"best":false}
            ],"locked":[],"next":null}
            """
        case "/same/v3":
            status = 200
            response = #"{"items":[{"id":"example","author":"demo","day":"2026-12-27","slot":9,"message":"朝の答え","laughs":1,"reacted":false,"best":false}],"locked":[],"next":7}"#
        case "/rejected/v3":
            status = 200
            response = #"{"items":[{"id":"example","author":"demo","day":"2026-12-27","slot":9,"message":"非公開一覧に混ぜない","laughs":1,"reacted":false,"best":false}],"locked":[],"next":null}"#
        default:
            status = 200
            response = #"{"state":"public","post":"11111111-1111-1111-1111-111111111111","ok":true,"items":[],"locked":[],"next":null}"#
        }
        guard let result = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let reply: @Sendable () -> Void = { [self] in
            client?.urlProtocol(self, didReceive: result, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(response.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        let route = url.deletingLastPathComponent().lastPathComponent
        if let (started, group) = Self.lock.withLock({ Self.delays[route] }) {
            started.fulfill()
            group.notify(queue: .global(), execute: reply)
        } else {
            reply()
        }
    }

    override func stopLoading() {}
}

extension ParticipationTests {
    private func localAPI(_ route: String, account: String = UUID().uuidString,
                          proof: WorldAPI.DownloadProof? = nil, refresh: WorldAPI.DownloadProof? = nil) -> WorldAPI {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CompatibilityServer.self]
        let api = WorldAPI(account: account, base: URL(string: "http://127.0.0.1:1/" + route)!, configuration: configuration,
                           downloadProof: proof, refreshProof: refresh)
        addTeardownBlock { try await api.clearIdentity() }
        return api
    }

    @MainActor
    func testRetryPrivateCaptionWithRefreshedDownload() async throws {
        let route = "store-" + UUID().uuidString
        let api = localAPI(route, proof: { throw ServerFailure(error: "store") }, refresh: { "fresh" })
        let book = Notebook(file: JournalFile(directory: try folder()), api: api, moderator: CaptionModerator { _ in .allow })
        try await book.save("テスト", for: first, publish: false)
        let saved = try XCTUnwrap(book.journal.answers(for: first).first)
        try await book.publish(saved)
        XCTAssertEqual(try book.file.load().answers(for: first).first?.publication?.state, .visible)
        XCTAssertEqual(CompatibilityServer.recorded(route), ["v4/publish+fresh"])
    }

    func testRejectedDownloadRefreshesOnlyOnTheNextExplicitWrite() async throws {
        let route = "store-stale-" + UUID().uuidString
        let api = localAPI(route, proof: { "old" }, refresh: { "fresh" })
        do {
            _ = try await api.send(Command(action: .publish), as: Receipt.self)
            XCTFail("Expected a rejected proof")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "store")
        }
        _ = try await api.send(Command(action: .status), as: Receipt.self)
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        XCTAssertEqual(CompatibilityServer.recorded(route), ["v4/publish+proof", "v3/status", "v4/publish+fresh", "v4/publish"])
    }

    func testCancelledVerificationNeverPublishes() async throws {
        let route = "store-" + UUID().uuidString
        let api = localAPI(route, proof: { throw CancellationError() }, refresh: { "fresh" })
        do {
            _ = try await api.send(Command(action: .publish), as: Receipt.self)
            XCTFail("Expected cancellation")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "store")
        }
        XCTAssertEqual(CompatibilityServer.recorded(route), [])
    }

    func testDownloadIsCheckedOnlyOnFirstWriteIncludingAfterLocalCredentialDeletion() async throws {
        let account = UUID().uuidString
        let route = "store-" + account
        let original = localAPI(route, account: account, proof: { "sample" })
        let unavailable: WorldAPI.DownloadProof = { throw URLError(.notConnectedToInternet) }
        let reader = localAPI(route, account: account, proof: unavailable)
        do {
            _ = try await reader.send(Command(action: .feed), as: WorldPage.self)
            XCTFail("Reading must not create credentials")
        } catch Problem.credential {}
        let fresh = await reader.hasIdentity()
        XCTAssertFalse(fresh)
        _ = try await original.send(Command(action: .publish), as: Receipt.self)
        let reopened = localAPI(route, account: account, proof: unavailable)
        let needsCheck = await reopened.needsStoreCheck()
        XCTAssertFalse(needsCheck)
        for action in [Command.Action.publish, .status, .erase] {
            _ = try await reopened.send(Command(action: action), as: Receipt.self)
        }
        try await reopened.clearIdentity()
        _ = try await original.send(Command(action: .publish), as: Receipt.self)
        XCTAssertEqual(CompatibilityServer.recorded(route), [
            "v4/publish+proof", "v4/publish", "v3/status", "v3/erase", "v4/publish+proof"
        ])
    }

    func testPreviousWriterMustBindOnceAndAStoreErrorNeverDowngradesTheRequest() async throws {
        let account = UUID().uuidString
        _ = try await localAPI("ready", account: account).send(Command(action: .publish), as: Receipt.self)
        let route = "store-" + account
        let api = localAPI(route, account: account, proof: { "sample" })
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        for (reason, expected) in [("recheck", "storeRequired"), ("absent", "unsupported"), ("deny", "suspended")] {
            let path = "store-" + reason + "-" + account
            let check = localAPI(path, account: account, proof: { "sample" })
            do {
                _ = try await check.send(Command(action: .publish), as: Receipt.self)
                XCTFail("Expected a declined publication")
            } catch let failure as ServerFailure {
                XCTAssertEqual(failure.error, expected)
            }
            XCTAssertEqual(CompatibilityServer.recorded(path), [reason == "recheck" ? "v4/publish" : "v4/publish+proof"])
        }
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        XCTAssertEqual(CompatibilityServer.recorded(route), ["v4/publish+proof", "v4/publish+proof"])
    }

    func testOlderStatusEndpointCannotChangeTheStoreEndpoint() async throws {
        let route = "store-legacy-" + UUID().uuidString
        let api = localAPI(route, proof: { "sample" })
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        _ = try await api.send(Command(action: .status, ticket: UUID().uuidString), as: PublicStatus.self)
        _ = try await api.send(Command(action: .publish), as: Receipt.self)
        XCTAssertEqual(CompatibilityServer.recorded(route), ["v4/publish+proof", "v3/status", "v2/status", "v4/publish"])
    }

    @MainActor
    func testErasingAllResetsTheReadingPathAndPendingDraft() async throws {
        let route = UUID().uuidString
        let book = Notebook(file: JournalFile(directory: try folder()), api: localAPI(route))
        book.showShelf(.latest)
        book.showWorld(first)
        try book.saveDraft("書きかけ", for: first)
        try book.saveDraft("書きかけの文", for: first)
        let interrupted = try Data(contentsOf: book.file.draftURL)
        let previous = book.resetID
        try await book.erase(.all)
        XCTAssertTrue(book.readerPath.isEmpty)
        XCTAssertEqual(book.timeline.shelf, .picks)
        XCTAssertEqual(book.tab, .today)
        XCTAssertNotEqual(book.resetID, previous)
        XCTAssertTrue(try book.file.load().drafts.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: book.file.draftURL.path))
        try interrupted.write(to: book.file.draftURL)
        XCTAssertTrue(try book.file.load().drafts.isEmpty)
        try await book.erase(.all)
        XCTAssertFalse(FileManager.default.fileExists(atPath: book.file.draftURL.path))
        try FileManager.default.createDirectory(at: book.file.draftURL, withIntermediateDirectories: false)
        do {
            try await book.erase(.all)
            XCTFail("Reported successful erasure despite an inaccessible draft")
        } catch Problem.draftDeletion {
            XCTAssertTrue(FileManager.default.fileExists(atPath: book.file.draftURL.path))
        }
        XCTAssertEqual(CompatibilityServer.recorded(route), [])
    }

    @MainActor
    func testOfflineVerificationAndDeniedPostingLeavePrivateNotesAndErasureAvailable() async throws {
        for denied in [false, true] {
            let route = (denied ? "store-deny-" : "store-") + UUID().uuidString
            let api = localAPI(route, proof: {
                if denied { return "sample" }
                throw URLError(.notConnectedToInternet)
            })
            let book = Notebook(file: JournalFile(directory: try folder()), api: api, moderator: CaptionModerator { _ in .allow })
            try await book.save("自分のメモ", for: first, publish: false)
            do {
                try await book.save("ここに置きます", for: second, publish: true)
                XCTFail("Expected a declined publication")
            } catch let failure as ServerFailure {
                XCTAssertEqual(failure.error, denied ? "suspended" : "store")
            }
            let saved = try XCTUnwrap(book.file.load().answers(for: second).first)
            XCTAssertNil(saved.publication)
            XCTAssertEqual(saved.text, "ここに置きます")
            XCTAssertEqual(CompatibilityServer.recorded(route), denied ? ["v4/publish+proof"] : [])
            if !denied {
                try await book.erase(.world)
                XCTAssertEqual(CompatibilityServer.recorded(route), ["v3/erase"])
                XCTAssertEqual(book.journal.answers(for: first).first?.text, "自分のメモ")
            }
        }
    }

    private func localReader(_ route: String) async throws -> WorldAPI {
        let account = UUID().uuidString
        let start = localAPI("ready", account: account)
        let record = Record(id: UUID().uuidString, topic: first, text: "確認用", seconds: 0, saved: first.release, deliveries: [:])
        let status: PublicStatus = try await start.send(.publish(record, ticket: UUID().uuidString))
        XCTAssertEqual(status.state, .published)
        return localAPI(route, account: account)
    }

    @MainActor
    func testRateLimitHoldsRequestsWithoutLosingLocalEntries() async throws {
        let api = localAPI("limited-" + UUID().uuidString)
        let book = Notebook(file: JournalFile(directory: try folder()), api: api, moderator: CaptionModerator { _ in .allow })
        do {
            try await book.save("保存できる", for: first, publish: true)
            XCTFail("Expected a rate limit")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "limit")
        }
        let saved = try XCTUnwrap(book.file.load().answers(for: first).first)
        XCTAssertNil(saved.publication)
        XCTAssertEqual(saved.text, "保存できる")
        do {
            _ = try await api.send(Command(action: .status, ticket: UUID().uuidString), as: PublicStatus.self)
            XCTFail("The next request must wait")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "limit")
        }
        try await book.save("自分だけの記録", for: second, publish: false)
        XCTAssertEqual(try book.file.load().answers(for: second).first?.text, "自分だけの記録")
        try await Task.sleep(for: .milliseconds(1100))
        let status: PublicStatus = try await api.send(Command(action: .status, ticket: UUID().uuidString))
        XCTAssertEqual(status.state, .published)
    }

    @MainActor
    func testMissingRetryHeaderOnlyPausesTheRejectedOperation() async throws {
        let api = try await localReader("noheader-" + UUID().uuidString)
        for _ in 0..<2 {
            do {
                _ = try await api.send(Command(action: .report), as: Receipt.self)
                XCTFail("Report should be limited")
            } catch let failure as ServerFailure {
                XCTAssertEqual(failure.error, "limit")
            }
        }
        let receipt: Receipt = try await api.send(Command(action: .withdraw, ticket: UUID().uuidString))
        XCTAssertTrue(receipt.ok)
    }

    @MainActor
    func testV2OnlyKeepsAllCaptionsLocalAndAllowsWithdrawal() async throws {
        let api = localAPI("missing")
        let book = Notebook(file: JournalFile(directory: try folder()), api: api, moderator: CaptionModerator { _ in .allow })
        for (topic, caption) in [(first, String(repeating: "語", count: 60)), (second, "短い答え")] {
            do {
                try await book.save(caption, for: topic, publish: true)
                XCTFail("An older server must not receive a new publication")
            } catch let failure as ServerFailure {
                XCTAssertEqual(failure.error, "unsupported")
            }
            let retained = try XCTUnwrap(book.file.load().answers(for: topic).first)
            XCTAssertEqual(retained.text, caption)
            XCTAssertNil(retained.publication)
        }
        let receipt: Receipt = try await api.send(Command(action: .withdraw, ticket: UUID().uuidString))
        XCTAssertTrue(receipt.ok)
        let status: PublicStatus = try await api.send(Command(action: .status, ticket: UUID().uuidString))
        XCTAssertEqual(status.state, .published)
        do {
            _ = try await api.send(.page(for: nil, before: nil), as: WorldPage.self)
            XCTFail("The old server does not guarantee publication checks")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "unsupported")
        }
    }

    @MainActor
    func testOnlyExplicitMissingRouteCanRetryOnOlderAPI() async throws {
        for route in ["timeout","unavailable","malformed","gone"] {
            let api = try await localReader(route)
            do {
                _ = try await api.send(Command(action: .status, ticket: UUID().uuidString), as: PublicStatus.self)
                XCTFail("Unexpected fallback \(route)")
            } catch {}
        }
        let api = localAPI("timeout")
        let book = Notebook(file: JournalFile(directory: try folder()), api: api, moderator: CaptionModerator { _ in .allow })
        do {
            try await book.save("送信中の原文", for: second, publish: true)
            XCTFail("A timeout must not replay a publish on v2")
        } catch Problem.unknownPublication {}
        let pending = try XCTUnwrap(book.file.load().answers(for: second).first)
        XCTAssertEqual(pending.text, "送信中の原文")
        XCTAssertEqual(pending.publication?.state, .pending)
    }

    @MainActor
    func testGoingBackPreservesReadingButChoosingTheShelfAgainChecksForWithdrawals() async throws {
        let api = try await localReader("same")
        let book = Notebook(file: JournalFile(directory: try folder()), api: api)
        try book.change {
            let record = try $0.save("朝の文", for: first, at: first.release)
            try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        }
        book.showShelf(.latest)
        await book.loadWorld()
        let list = book.timeline
        let ids = list.posts.map(\.id)
        XCTAssertFalse(ids.isEmpty)
        book.showShelf(.portfolio, author: "demo")
        book.returnToReading()
        XCTAssertTrue(book.timeline === list)
        XCTAssertEqual(book.timeline.posts.map(\.id), ids)
        book.showShelf(.portfolio, author: "demo")
        book.showShelf(.latest)
        XCTAssertTrue(book.readerPath.isEmpty)
        XCTAssertFalse(book.timeline.hasLoadedPage)
        XCTAssertTrue(book.timeline.posts.isEmpty)
    }

    @MainActor
    func testReaderRemovesInaccessibleCaptionsFromEachReturnDestination() async throws {
        let api = try await localReader("revoked")
        let model = Notebook(file: JournalFile(directory: try folder()), api: api)
        try model.change {
            let record = try $0.save("朝の文", for: first, at: first.release)
            try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        }
        model.showShelf(.latest)
        let previous = model.timeline
        await previous.load(try await localReader("same"))
        XCTAssertEqual(previous.posts.count, 1)
        model.showWorld(first)
        XCTAssertTrue(previous !== model.timeline)
        await model.loadWorld()
        XCTAssertEqual(model.timeline.lockedTopics, [first])
        model.returnToReading()
        XCTAssertTrue(previous === model.timeline)
        XCTAssertTrue(previous.posts.isEmpty)
        XCTAssertEqual(previous.lockedTopics, [first])
        model.showWorld(first)
        model.showShelf(.portfolio, author: "demo")
        model.showWorld(first)
        XCTAssertEqual(model.readerPath.count, 1)
        model.returnToReading()
        XCTAssertTrue(model.readerPath.isEmpty)
    }

    @MainActor
    func testReactionsRunIndependentlyAndDoNotResubmitTheSameRow() async throws {
        let route = "reactions-" + UUID().uuidString
        let api = try await localReader(route)
        let model = Notebook(file: JournalFile(directory: try folder()), api: api)
        try model.change {
            let record = try $0.save("投稿", for: first, at: first.release)
            try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        }
        model.showWorld(first)
        await model.timeline.load(try await localReader("same"))
        let one = try XCTUnwrap(model.timeline.posts.first)
        let two = WorldPost(id: "other", author: "second", ticket: nil, day: first.dayKey,
                            slot: first.slot, message: "二つ目", laughs: 0, reacted: false, best: false)
        let received = expectation(description: "Both posts reached the server")
        received.expectedFulfillmentCount = 2
        let release = CompatibilityServer.pause(route, until: received)
        let a = Task { try await model.laugh(one) }
        let b = Task { try await model.laugh(two) }
        await fulfillment(of: [received], timeout: 10)
        XCTAssertEqual(model.pendingLaughs, [one.id, two.id])
        XCTAssertFalse(model.working)
        do {
            try await model.laugh(one)
            XCTFail("Duplicate reaction")
        } catch Problem.busy {}
        release()
        try await a.value
        try await b.value
        XCTAssertTrue(model.pendingLaughs.isEmpty)
        XCTAssertEqual(model.reactionCount, 2)
        XCTAssertEqual(model.timeline.posts.first?.laughs, 2)
        XCTAssertTrue(model.timeline.posts.first?.reacted == true)
        do {
            try await model.laugh(one)
            XCTFail("A stale button must not repeat a completed reaction")
        } catch Problem.changed {}
        let failed = Notebook(file: model.file, api: try await localReader("unavailable"))
        do {
            try await failed.laugh(one)
            XCTFail("An unsuccessful request is not a reaction")
        } catch {}
        XCTAssertTrue(failed.pendingLaughs.isEmpty)
        XCTAssertEqual(failed.reactionCount, 0)
    }

    @MainActor
    func testWithdrawnPostDisappearsFromTheDetailAndReturnListDuringReactionOrReport() async throws {
        let sample = try await localReader("same")
        for reporting in [false, true] {
            let book = Notebook(file: JournalFile(directory: try folder()), api: try await localReader("gone"))
            try book.change {
                let record = try $0.save("朝の文", for: first, at: first.release)
                try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
            }
            book.showShelf(.latest)
            await book.timeline.load(sample)
            XCTAssertEqual(book.timeline.posts.count, 1)
            book.showWorld(first)
            await book.timeline.load(sample)
            let post = try XCTUnwrap(book.timeline.posts.first)
            do {
                if reporting { try await book.report(post, reason: .other) }
                else { try await book.laugh(post) }
                XCTFail("The post is no longer public")
            } catch let failure as ServerFailure {
                XCTAssertEqual(failure.error, "gone")
                XCTAssertEqual(book.confirmation?.text, failure.localizedDescription)
            }
            XCTAssertTrue(book.timeline.posts.isEmpty)
            XCTAssertTrue(book.pendingLaughs.isEmpty)
            XCTAssertEqual(book.reactionCount, 0)
            XCTAssertTrue(book.journal.hidden.isEmpty)
            book.returnToReading()
            XCTAssertTrue(book.timeline.posts.isEmpty)
        }
    }

    @MainActor
    func testRefusedNextPageHidesPostsInEveryReadingDestination() async throws {
        let denied = "store-deny-" + UUID().uuidString
        let model = Notebook(file: JournalFile(directory: try folder()), api: try await localReader(denied))
        try model.change {
            let record = try $0.save("朝の文", for: first, at: first.release)
            try $0.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        }
        let page = try await localReader("same")
        model.showShelf(.latest)
        let previous = model.timeline
        await previous.load(page)
        model.showWorld(first)
        await model.timeline.load(page)
        XCTAssertEqual(previous.posts.count, 1)
        XCTAssertEqual(model.timeline.posts.count, 1)
        XCTAssertNotNil(model.timeline.next)
        await model.loadWorld(more: true)
        XCTAssertTrue(model.timeline.posts.isEmpty)
        XCTAssertNil(model.timeline.next)
        XCTAssertNotNil(model.timeline.error)
        model.returnToReading()
        XCTAssertTrue(model.timeline === previous)
        XCTAssertTrue(previous.posts.isEmpty)
        XCTAssertEqual(previous.lockedTopics, [first])
    }

    @MainActor
    func testShowcaseIgnoresDoubleTapsAndRecoversFromFailure() async throws {
        let route = "store-offline-" + UUID().uuidString
        let model = Notebook(file: JournalFile(directory: try folder()), api: try await localReader(route))
        let post = UUID().uuidString
        try model.change {
            let record = try $0.save("朝の文", for: first, at: first.release)
            try $0.setPublication(Publication(state: .visible, post: post), for: record)
        }
        let started = expectation(description: "showcase")
        let release = CompatibilityServer.pause(route, until: started)
        let firstTap = Task { try await model.saveShowcase(works: [post], pen: "") }
        await fulfillment(of: [started], timeout: 10)
        XCTAssertTrue(model.working)
        do {
            try await model.saveShowcase(works: [post], pen: "")
            XCTFail("A second tap must not submit again")
        } catch Problem.busy {}
        release()
        do {
            try await firstTap.value
            XCTFail("The server is offline")
        } catch {}
        XCTAssertEqual(CompatibilityServer.recorded(route), ["v3/showcase"])
        XCTAssertFalse(model.working)
        XCTAssertEqual(model.successCount, 0)
        XCTAssertEqual(model.journal.published.first?.publication?.post, post)
    }

    @MainActor
    func testLateFeedResponseCannotUndoRowActions() async throws {
        let route = "feed-delay-" + UUID().uuidString
        let api = try await localReader(route)
        let timeline = Timeline()
        timeline.setPublications([first])
        let received = expectation(description: "Reading")
        let release = CompatibilityServer.pause(route, until: received)
        let reading = Task { await timeline.load(api) }
        await fulfillment(of: [received], timeout: 10)
        timeline.reacted("example", count: 2)
        timeline.remove(id: "hidden")
        timeline.removeFlag(ticket: "mine")
        release()
        await reading.value
        XCTAssertEqual(timeline.posts.map(\.id), ["example", "own"])
        XCTAssertTrue(timeline.posts.first?.reacted == true)
        XCTAssertEqual(timeline.posts.first?.laughs, 2)
        XCTAssertNil(timeline.posts.last?.country)
        XCTAssertFalse(timeline.loading)
    }

    @MainActor
    func testMovingAwayCancelsSharingEvenWhenRenderingFinishesLate() async throws {
        let model = Notebook(file: JournalFile(directory: try folder()))
        let photos = try PhotoFixtures.store(self)
        let result = try await SocialPost(prompt: second, now: second.release, photos: photos)
        let ready = expectation(description: "Rendering")
        var continuation: CheckedContinuation<SocialPost, Never>?
        model.prepareShare(.prompt(first)) {
            await withCheckedContinuation {
                continuation = $0
                ready.fulfill()
            }
        }
        await fulfillment(of: [ready], timeout: 10)
        XCTAssertEqual(model.preparingShare, .prompt(first))
        model.prepareShare(.prompt(first)) { XCTFail("Already preparing"); return result }
        model.tab = .history
        XCTAssertNil(model.preparingShare)
        let presented = expectation(description: "Only the current share sheet opens")
        model.prepareShare(.prompt(second), present: { _ in presented.fulfill() }) { result }
        continuation?.resume(returning: result)
        await fulfillment(of: [presented], timeout: 10)
        XCTAssertNil(model.page)
        XCTAssertNil(model.preparingShare)
    }

    @MainActor
    func testSharingReportsFailureAtTheOpenPhotoAndAllowsRetry() async throws {
        let model = Notebook(file: JournalFile(directory: try folder()))
        let photos = try PhotoFixtures.store(self)
        let result = try await SocialPost(prompt: first, now: first.release, photos: photos)
        let failed = expectation(description: "Photo reports its error")
        model.prepareShare(.prompt(first), present: { _ in XCTFail("Failed to prepare") }, onFailure: { message in
            XCTAssertEqual(message, Problem.connection.localizedDescription)
            failed.fulfill()
        }) { throw Problem.connection }
        await fulfillment(of: [failed], timeout: 10)
        XCTAssertNil(model.preparingShare)
        XCTAssertNil(model.message)
        XCTAssertNil(model.page)
        let retry = expectation(description: "Retry succeeds")
        model.prepareShare(.prompt(first), present: { _ in retry.fulfill() }) { result }
        await fulfillment(of: [retry], timeout: 10)
        XCTAssertNil(model.preparingShare)
        XCTAssertNil(model.message)
        XCTAssertNil(model.page)
    }

    @MainActor
    func testLockedPageKeepsItsCursorWithoutKeepingItsCaptions() async throws {
        let timeline = Timeline()
        let unavailable = try await localReader("unavailable")
        await timeline.load(unavailable)
        XCTAssertNil(timeline.error)
        timeline.setPublications([first])
        timeline.select(second)
        await timeline.load(unavailable, force: true)
        XCTAssertNil(timeline.error)
        timeline.select(nil)
        await timeline.load(try await localReader("unanswered"))
        XCTAssertTrue(timeline.posts.isEmpty)
        XCTAssertTrue(timeline.onlyOtherTopics)
        XCTAssertEqual(timeline.lockedTopics, [second])
        XCTAssertEqual(timeline.next, 7)
        await timeline.load(unavailable, more: true)
        XCTAssertNotNil(timeline.error)
        XCTAssertEqual(timeline.next, 7)
        await timeline.load(try await localReader("rejected"), more: true)
        XCTAssertEqual(timeline.posts.map(\.topic), [first])
        XCTAssertNil(timeline.next)
        XCTAssertNil(timeline.error)
        XCTAssertFalse(timeline.onlyOtherTopics)
        XCTAssertEqual(timeline.lockedTopics, [second])
        timeline.select(nil, shelf: .picks)
        await timeline.load(try await localReader("unanswered"))
        XCTAssertTrue(timeline.onlyOtherTopics)
        timeline.setPublications([])
        XCTAssertTrue(timeline.lockedTopics.isEmpty)
        XCTAssertFalse(timeline.onlyOtherTopics)
        XCTAssertNil(timeline.next)
    }

    @MainActor
    func testLaterPageRelocksCaptionsAlreadyReadWhilePublic() async throws {
        let timeline = Timeline()
        timeline.setPublications([first])
        await timeline.load(try await localReader("same"))
        XCTAssertEqual(timeline.posts.map(\.topic), [first])
        XCTAssertEqual(timeline.next, 7)
        await timeline.load(try await localReader("revoked"), more: true)
        XCTAssertNil(timeline.error)
        XCTAssertTrue(timeline.posts.isEmpty)
        XCTAssertEqual(timeline.lockedTopics, [first])
    }

    @MainActor
    func testPersonalShelvesRejectOtherPeoplesResults() async throws {
        let api = try await localReader("rejected")
        for shelf in [Shelf.liked, .responses, .portfolio] {
            let timeline = Timeline()
            timeline.setPublications([first])
            timeline.select(nil, shelf: shelf)
            await timeline.load(api)
            XCTAssertNotNil(timeline.error)
            XCTAssertTrue(timeline.posts.isEmpty)
        }
    }
}
#endif
