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

    func testSavingPrivatelyUnlocksOnlyThatDayAndSlotUntilDeleted() throws {
        func post(_ topic: Topic) -> WorldPost {
            WorldPost(id: topic.id, author: "someone", ticket: nil, day: topic.dayKey, slot: topic.slot,
                      message: "Hello", laughs: 2, reacted: false, best: true)
        }
        let morning = photo.other(.morning)
        let repeatedPhoto = Topic(day: 57, slot: .evening)
        XCTAssertEqual(photo.picture.code, repeatedPhoto.picture.code)
        var book = Journal()
        book.drafts[photo.id] = "Draft"
        XCTAssertFalse(post(photo).visible(in: book))
        let record = try book.save("Private", for: photo, at: photo.release)
        XCTAssertTrue(post(photo).visible(in: book))
        XCTAssertFalse(post(morning).visible(in: book))
        XCTAssertFalse(post(Topic(day: 1, slot: .evening)).visible(in: book))
        XCTAssertFalse(post(repeatedPhoto).visible(in: book))
        try book.delete(record)
        XCTAssertFalse(post(photo).visible(in: book))
    }

    func testIndividualHidingAndBlockingApplyToWinnersToo() throws {
        let item = WorldPost(id: "post", author: "someone", ticket: nil, day: photo.dayKey, slot: .evening,
                             message: "Hello", laughs: 2, reacted: true, best: true)
        var book = Journal()
        _ = try book.save("Private", for: photo, at: photo.release)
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
        let model = Notebook(file: JournalFile(directory: dir), api: api, moderator: CaptionModerator { _ in .allow })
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

    @MainActor
    func testUnansweredFeedsStayOfflineAndPrivateSaveSurvivesRelaunch() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let api = WorldAPI(account: UUID().uuidString, base: URL(string: "http://127.0.0.1:1")!)
        let model = Notebook(file: JournalFile(directory: dir), api: api)
        await model.loadWorld(force: true)
        XCTAssertNil(model.timeline.error)
        try await model.save("Private", for: photo, publish: false)
        let reopened = Notebook(file: model.file, api: api)
        reopened.showWorld(photo.other(.morning))
        await reopened.loadWorld(force: true)
        XCTAssertNil(reopened.timeline.error)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        reopened.showWorld(photo)
        XCTAssertTrue(reopened.timeline.canRead(in: reopened.journal))
        await reopened.loadWorld()
        XCTAssertNotNil(reopened.timeline.error)
        XCTAssertEqual(reopened.journal.records[photo.id]?.text, "Private")
        let hasIdentity = await api.hasIdentity()
        XCTAssertFalse(hasIdentity)
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    @MainActor
    private func localNotebook(moderator: CaptionModerator = CaptionModerator { _ in .allow }) throws -> Notebook {
        guard WorldAPI.service.host == "127.0.0.1" else { throw Problem.connection }
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let api = WorldAPI(account: UUID().uuidString)
        addTeardownBlock {
            defer { try? FileManager.default.removeItem(at: dir) }
            if await api.hasIdentity() {
                let result: Receipt = try await api.send(Command(action: .erase))
                XCTAssertTrue(result.ok)
                try await api.clearIdentity()
            }
        }
        return Notebook(file: JournalFile(directory: dir), api: api, moderator: moderator)
    }

    @MainActor
    func testWorldOnlyKeepsPostsForSavedAnswersAndRelocksOnDeletion() async throws {
        let author = try localNotebook()
        let viewer = try localNotebook()
        let morning = photo.other(.morning)
        try await author.save("Earlier", for: morning, publish: true)
        try await author.save("Later", for: photo, publish: true)
        try await viewer.save("Only me", for: morning, publish: false)
        await viewer.loadWorld()
        XCTAssertNil(viewer.timeline.error)
        let postID = try XCTUnwrap(author.journal.records[morning.id]?.publication?.post)
        let post = try XCTUnwrap(viewer.timeline.posts.first { $0.id == postID })
        XCTAssertEqual(post.message, "Earlier")
        XCTAssertTrue(viewer.timeline.posts.allSatisfy { $0.topic == morning })
        XCTAssertEqual(viewer.timeline.unanswered.filter { $0 == photo }.count, 1)
        try await viewer.delete(try XCTUnwrap(viewer.journal.records[morning.id]))
        XCTAssertTrue(viewer.timeline.posts.isEmpty)
        do {
            try await viewer.laugh(post)
            XCTFail("A removed answer must no longer allow reactions")
        } catch Problem.changed {}
        do {
            try await viewer.report(post, reason: .spam)
            XCTFail("A removed answer must no longer allow reports")
        } catch Problem.changed {}
        let hasIdentity = await viewer.api.hasIdentity()
        XCTAssertFalse(hasIdentity)
    }

    @MainActor
    func testTwoReadersPublishLaughRetractReportAndEraseOnLocalWorker() async throws {
        let rejected = "Free gift " + UUID().uuidString.prefix(8)
        let author = try localNotebook(moderator: CaptionModerator { $0 == rejected ? .block(.spam) : .uncertain })
        let reader = try localNotebook()
        author.showWorld(photo)
        try author.change { $0.drafts[photo.id] = rejected }
        do {
            try await author.save(rejected, for: photo, publish: true)
            XCTFail("A rejected post must remain a draft")
        } catch CaptionModerator.Rejection.spam {}
        XCTAssertEqual(author.journal.drafts[photo.id], rejected)
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        let hasWriterIdentity = await author.api.hasIdentity()
        XCTAssertFalse(hasWriterIdentity)
        let message = rejected + " for the cat"
        try await author.save(message, for: photo, publish: false)
        XCTAssertTrue(author.timeline.canRead(in: author.journal))
        let initial = try XCTUnwrap(author.journal.records[photo.id])
        try await reader.save("Private", for: photo, publish: false)
        reader.timeline.select(photo)
        await reader.loadWorld()
        XCTAssertNil(reader.timeline.error)
        let hasReadIdentity = await reader.api.hasIdentity()
        XCTAssertFalse(hasReadIdentity)
        XCTAssertFalse(reader.timeline.posts.contains { $0.message == rejected || $0.message == message })
        try await author.publish(initial)
        let published = try XCTUnwrap(author.journal.records[photo.id])
        XCTAssertEqual(published.publication?.state, .visible)
        try await author.check(published)
        await author.loadWorld()
        await reader.loadWorld()
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == published.publication?.post })
        await reader.loadWorld(force: true)
        let post = try XCTUnwrap(reader.timeline.posts.first { $0.id == published.publication?.post })
        XCTAssertEqual(post.message, message)
        XCTAssertFalse(reader.timeline.posts.contains { $0.message == rejected })
        XCTAssertTrue(author.timeline.posts.contains { $0.id == post.id && $0.mine })
        XCTAssertFalse(post.mine)
        try await reader.laugh(post)
        XCTAssertTrue(reader.timeline.posts.contains { $0.id == post.id && $0.reacted && $0.laughs == 1 })
        try await author.makePrivate(published)
        XCTAssertNil(author.journal.records[photo.id]?.publication)
        XCTAssertEqual(author.journal.records[photo.id]?.text, message)
        XCTAssertFalse(author.timeline.posts.contains { $0.id == post.id })
        await reader.loadWorld(force: true)
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == post.id })
        try await author.publish(initial)
        await reader.loadWorld(force: true)
        let repost = try XCTUnwrap(reader.timeline.posts.first { $0.id == author.journal.records[photo.id]?.publication?.post })
        try await reader.report(repost, reason: .other)
        try await author.check(try XCTUnwrap(author.journal.records[photo.id]))
        XCTAssertEqual(author.journal.records[photo.id]?.publication?.state, .held)
        try await author.erase(.world)
        XCTAssertEqual(author.journal.records[photo.id]?.text, message)
        XCTAssertNil(author.journal.records[photo.id]?.publication)
        try await reader.erase(.all)
        XCTAssertFalse(reader.timeline.canRead(in: reader.journal))
        XCTAssertTrue(reader.timeline.posts.isEmpty)
    }
    #endif
}
