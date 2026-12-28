import XCTest
import UIKit
@testable import Hitokoto

final class WorldTests: XCTestCase {
    private let photo = Topic(day: 0, slot: .evening)

    func testLimitAndMalformedRequestDescribeDifferentProblems() {
        XCTAssertEqual(ServerFailure(error: "length").localizedDescription, Problem.length.localizedDescription)
        XCTAssertNotEqual(ServerFailure(error: "invalid").localizedDescription, Problem.invalid.localizedDescription)
        XCTAssertNotEqual(ServerFailure(error: "invalid").localizedDescription, Problem.length.localizedDescription)
    }

    func testOnlyPeopleWithOldGroupsSeeTheExtraWarningOnFullDeletion() {
        let notice = L("以前の「輪」からも抜け、自分の投稿と「笑った」を削除します。自分が作った輪は閉じ、全員の投稿が消えます。")
        XCTAssertFalse(Notebook.Erasure.all.details(hasLegacy: false).contains(notice))
        XCTAssertTrue(Notebook.Erasure.all.details(hasLegacy: true).contains(notice))
        XCTAssertFalse(Notebook.Erasure.world.details(hasLegacy: true).contains(notice))
    }

    func testCanonicalPhotoDatesAndArrivalAcrossTimeZones() {
        for day in [0, 1, 31, 60, 67, 94, 403, 900] {
            for slot in Slot.allCases {
                let target = Topic(day: day, slot: slot)
                XCTAssertEqual(Topic(dayKey: target.dayKey, slot: slot), target)
                XCTAssertEqual(Topic.latest(at: target.release), target)
            }
        }
        for invalid in ["2026-12-25", "2026-12-99", "2027-02-29", "2027-2-02", "0000-00-00"] {
            XCTAssertNil(Topic(dayKey: invalid, slot: .morning))
        }
    }

    func testPostBodyHasOriginalTextAndNoNamesOrMetadata() throws {
        var book = Journal()
        book.nickname = "Private name"
        book.drafts["0.9"] = "Another private draft"
        let record = try book.save("散歩の件、持ち帰ります。", for: photo, at: photo.release)
        let ticket = Publication().ticket
        let data = try JSONEncoder().encode(Command.publish(record, ticket: ticket))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(["action", "ticket", "day", "slot", "message"]))
        XCTAssertEqual(object["message"] as? String, record.text)
        XCTAssertNotEqual(object["ticket"] as? String, record.id)
        let read = try JSONEncoder().encode(Command.page(for: nil, before: nil))
        XCTAssertEqual(try JSONDecoder().decode([String:String].self, from: read), ["action":"feed"])
    }

    func testIndividualHidingAndBlockingApplyToWinnersToo() throws {
        let item = WorldPost(id: "post", author: "someone", ticket: nil, day: photo.dayKey, slot: .evening,
                             message: "Hello", laughs: 2, reacted: true, best: true)
        var book = Journal()
        XCTAssertTrue(item.visible(in: book))
        XCTAssertFalse(item.mine)
        XCTAssertEqual(item.topic, photo)
        book.hidden.insert("post")
        XCTAssertFalse(item.visible(in: book))
        book.hidden.removeAll()
        book.blocked[item.author] = "one"
        XCTAssertFalse(item.visible(in: book))
        book.blocked.removeAll()
        XCTAssertTrue(item.visible(in: book))
    }

    @MainActor
    func testArtworkContainsCaptionAndHashtagsAndNoPrivateMetadata() throws {
        for (index, text) in ["散歩の件、持ち帰ります。","This meeting could have been a walk.",
                              String(repeating: "語", count: 40), String(repeating: "👨‍👩‍👧‍👦", count: 40),
                              String(repeating: "W", count: 40), "لا يمكنني حضور الاجتماع، حان وقت المشي."].enumerated() {
            var book = Journal()
            book.nickname = "Secret"
            let record = try book.save(text, for: photo, at: photo.release)
            let post = try SocialPost(record)
            XCTAssertEqual(post.image.size, CGSize(width: 1200, height: 1200))
            XCTAssertEqual(post.image.scale, 1)
            XCTAssertEqual(post.body, text + "\n\n#写真でひとこと #PhotoHitokoto")
            XCTAssertFalse(post.body.contains(record.id))
            XCTAssertFalse(post.body.contains(book.nickname))
            XCTAssertNil(book.records[photo.id]?.publication)
            let layout = try SocialPost.typeset(text, color: .black)
            XCTAssertEqual(layout.text.string, text)
            XCTAssertGreaterThan(layout.frame.minY, 880)
            XCTAssertLessThan(layout.frame.maxY, 1106)
            let attachment = XCTAttachment(image: post.image)
            attachment.lifetime = .keepAlways
            attachment.name = "SNS-\(index)"
            add(attachment)
        }
    }

    @MainActor
    func testOfflinePrivateJournalDoesNotNeedAKeyOrMakeItPublic() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let account = UUID().uuidString
        let api = WorldAPI(account: account, base: URL(string: "http://127.0.0.1:1")!)
        let model = Notebook(file: JournalFile(directory: dir), api: api)
        try await model.save("Private", for: photo, publish: false)
        let record = try XCTUnwrap(model.journal.records[photo.id])
        let hasIdentity = await api.hasIdentity()
        XCTAssertFalse(hasIdentity)
        XCTAssertNil(record.publication)
        try await model.delete(record)
        XCTAssertTrue(model.journal.records.isEmpty)
        do {
            try await model.save("Public attempt", for: photo, publish: true)
            XCTFail("Offline publish must not confirm delivery")
        } catch Problem.unknownPublication {}
        let reopened = Notebook(file: model.file, api: api)
        let item = try XCTUnwrap(reopened.journal.records[photo.id])
        XCTAssertEqual(item.text, "Public attempt")
        XCTAssertEqual(item.publication?.state, .pending)
        do {
            try await reopened.makePrivate(item)
            XCTFail("Offline withdrawal must not confirm removal")
        } catch Problem.connection {}
        XCTAssertEqual(reopened.journal.records[photo.id]?.publication?.state, .removing)
        do {
            try await reopened.delete(item)
            XCTFail("A missing receipt must preserve the local copy")
        } catch Problem.connection {}
        XCTAssertEqual(try model.file.load().records[photo.id]?.text, "Public attempt")
        try await api.clearIdentity()
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    @MainActor
    func testTwoReadersPublishLaughRetractReportAndEraseOnLocalWorker() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let a = WorldAPI(account: UUID().uuidString)
        let b = WorldAPI(account: UUID().uuidString)
        XCTAssertEqual(WorldAPI.service.host, "127.0.0.1")
        guard WorldAPI.service.host == "127.0.0.1" else { return }
        let author = Notebook(file: JournalFile(directory: dir.appending(path: "author")), api: a)
        let reader = Notebook(file: JournalFile(directory: dir.appending(path: "reader")), api: b)
        addTeardownBlock {
            for api in [a, b] {
                if await api.hasIdentity() {
                    let done: Receipt = try await api.send(Command(action: .erase))
                    XCTAssertTrue(done.ok)
                    try await api.clearIdentity()
                }
            }
            try? FileManager.default.removeItem(at: dir)
        }
        let message = "This walk " + UUID().uuidString.prefix(8)
        try await author.save(message, for: photo, publish: false)
        let initial = try XCTUnwrap(author.journal.records[photo.id])
        reader.timeline.select(photo)
        await reader.timeline.load(b)
        XCTAssertNil(reader.timeline.error)
        let hasReadIdentity = await b.hasIdentity()
        XCTAssertFalse(hasReadIdentity)
        XCTAssertFalse(reader.timeline.posts.contains { $0.message == message })
        try await author.publish(initial)
        let published = try XCTUnwrap(author.journal.records[photo.id])
        XCTAssertEqual(published.publication?.state, .visible)
        try await author.check(published)
        await author.timeline.load(a)
        await reader.timeline.load(b)
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == published.publication?.post })
        await reader.timeline.load(b, force: true)
        let post = try XCTUnwrap(reader.timeline.posts.first { $0.id == published.publication?.post })
        XCTAssertTrue(author.timeline.posts.contains { $0.id == post.id && $0.mine })
        XCTAssertFalse(post.mine)
        try await reader.laugh(post)
        XCTAssertTrue(reader.timeline.posts.contains { $0.id == post.id && $0.reacted && $0.laughs == 1 })
        try await author.makePrivate(published)
        XCTAssertNil(author.journal.records[photo.id]?.publication)
        XCTAssertEqual(author.journal.records[photo.id]?.text, message)
        XCTAssertFalse(author.timeline.posts.contains { $0.id == post.id })
        await reader.timeline.load(b, force: true)
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == post.id })
        try await author.publish(initial)
        await reader.timeline.load(b, force: true)
        let repost = try XCTUnwrap(reader.timeline.posts.first { $0.id == author.journal.records[photo.id]?.publication?.post })
        try await reader.report(repost, reason: .other)
        try await author.check(try XCTUnwrap(author.journal.records[photo.id]))
        XCTAssertEqual(author.journal.records[photo.id]?.publication?.state, .held)
        try await author.erase(.world)
        XCTAssertEqual(author.journal.records[photo.id]?.text, message)
        XCTAssertNil(author.journal.records[photo.id]?.publication)
        try await reader.erase(.all)
    }
    #endif
}
