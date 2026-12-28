import FoundationModels
import XCTest
@testable import Hitokoto

@MainActor
final class CaptionModeratorTests: XCTestCase {
    private let photo = Topic(day: 0, slot: .morning)

    private func notebook(_ moderator: CaptionModerator) -> Notebook {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let api = WorldAPI(account: UUID().uuidString, base: URL(string: "http://127.0.0.1:1")!)
        addTeardownBlock {
            try await api.clearIdentity()
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
        return Notebook(file: JournalFile(directory: directory), api: api, moderator: moderator)
    }

    private func assertUnsent(_ model: Notebook, journal: Journal) async throws {
        let hasKey = await model.api.hasIdentity()
        XCTAssertFalse(hasKey)
        XCTAssertEqual(model.journal, journal)
        XCTAssertEqual(try model.file.load(), journal)
        XCTAssertFalse(model.reviewing)
        XCTAssertFalse(model.working)
    }

    func testRejectedNewCaptionRemainsAnEditableDraft() async throws {
        let original = "　今日の分は明日て\u{3099}す　"
        let model = notebook(CaptionModerator { line in
            XCTAssertEqual(Array(line.utf8), Array("今日の分は明日です".utf8))
            return .block(.inappropriate)
        })
        try model.change { $0.drafts[photo.id] = original }
        let before = model.journal
        do {
            try await model.save(original, for: photo, publish: true)
            XCTFail("A rejected caption must remain local")
        } catch CaptionModerator.Rejection.inappropriate {}
        try await assertUnsent(model, journal: before)
        XCTAssertEqual(model.successCount, 0)
        try await model.save("書き直した一言", for: photo, publish: false)
        XCTAssertEqual(model.journal.answers(for: photo).first?.text, "書き直した一言")
    }

    func testPrivateSaveSkipsReviewButLaterPublicationMustPassIt() async throws {
        let model = notebook(CaptionModerator { _ in .block(.spam) })
        try await model.save("一言", for: photo, publish: false)
        let before = model.journal
        let record = try XCTUnwrap(before.answers(for: photo).first)
        do {
            try await model.publish(record)
            XCTFail("Publishing a saved caption must be checked")
        } catch CaptionModerator.Rejection.spam {}
        try await assertUnsent(model, journal: before)
        XCTAssertNil(record.publication)
        XCTAssertFalse(model.journal.usesWorld)
    }

    func testPublicRulesRunBeforeModelAndNeverApplyToPrivateRecords() async throws {
        let model = notebook(CaptionModerator { _ in
            XCTFail("The local rules already match")
            return .uncertain
        })
        for line in ["@contact", "Ｅｘａｍｐｌｅ．ｊｐ", "090 0000 0000", "去死", "ＫＩＬＬ ＹＯＵＲＳＥＬＦ", "死\u{2060}ね",
                     "住所は桜町一丁目二番三号です", "空町３丁目４番地５号"] {
            do {
                try await model.save(line, for: photo, publish: true)
                XCTFail("A matched rule must stop publication")
            } catch Problem.privateData {}
            try await model.save(line, for: photo, publish: false)
            let record = try XCTUnwrap(model.journal.answers(for: photo).first)
            do {
                try await model.publish(record)
                XCTFail("A matched rule must also stop later publication")
            } catch Problem.privateData {}
            try await model.delete(record)
        }
        try await assertUnsent(model, journal: model.journal)
    }

    func testOnlyExplicitModelFlagsBlock() throws {
        XCTAssertEqual(CaptionLabel(privateData: false, solicitation: false, abusive: false).verdict, .allow)
        XCTAssertEqual(CaptionLabel(privateData: true, solicitation: false, abusive: false).verdict, .block(.personal))
        XCTAssertEqual(CaptionLabel(privateData: false, solicitation: true, abusive: false).verdict, .block(.spam))
        XCTAssertEqual(CaptionLabel(privateData: false, solicitation: false, abusive: true).verdict, .block(.inappropriate))
        for joke in ["一丁目の猫が宇宙に出勤", "代金はどんぐり三個です", "今なら、もう一匹ついてくる", "😺📦"] {
            XCTAssertEqual(try joke.checkedCaption(forPublic: true), joke)
        }
    }

    func testUnsupportedHardwareCannotPublishOrLoseARecord() async throws {
        let model = notebook(CaptionModerator(availability: { .unavailable(.deviceNotEligible) }) { _ in
            XCTFail("No model on this device")
            return .allow
        })
        try model.change { $0.drafts[photo.id] = "猫は液体です" }
        let draft = model.journal
        do {
            try await model.save("猫は液体です", for: photo, publish: true)
            XCTFail("A device that is not eligible must not publish")
        } catch CaptionModerator.Rejection.unsupported {}
        try await assertUnsent(model, journal: draft)
        try await model.save("猫は液体です", for: photo, publish: false)
        let before = model.journal
        do {
            try await model.publish(try XCTUnwrap(before.answers(for: photo).first))
            XCTFail("A device that is not eligible must not publish")
        } catch CaptionModerator.Rejection.unsupported {}
        try await assertUnsent(model, journal: before)
    }

    func testUncertainAndUnavailableModelOnEligibleDevicePermitPublication() async throws {
        for state: SystemLanguageModel.Availability in [.unavailable(.appleIntelligenceNotEnabled), .unavailable(.modelNotReady)] {
            let moderator = CaptionModerator(availability: { state }) { _ in
                XCTFail("No call while the model is unavailable")
                return .block(.inappropriate)
            }
            let verdict = try await moderator.review("会議をおやつに変更します")
            XCTAssertEqual(verdict, .uncertain)
        }
        let unclear = try await CaptionModerator { _ in .uncertain }.review("😺")
        let failed = try await CaptionModerator { _ in throw URLError(.cannotDecodeContentData) }.review("…")
        XCTAssertEqual(unclear, .uncertain)
        XCTAssertEqual(failed, .uncertain)
    }

    func testExplicitSafetyFlagIsDifferentFromARefusalToClassify() async throws {
        let flag = CaptionModerator { _ in
            if #available(iOS 27, *) {
                throw LanguageModelError.guardrailViolation(.init(debugDescription: "flag"))
            } else {
                throw LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: "flag"))
            }
        }
        let flagged = try await flag.review("入力")
        XCTAssertEqual(flagged, .block(.inappropriate))
        if #available(iOS 27, *) {
            let decline = CaptionModerator { _ in
                throw LanguageModelError.refusal(.init(explanation: "no result", debugDescription: "refusal"))
            }
            let declined = try await decline.review("入力")
            XCTAssertEqual(declined, .uncertain)
        }
    }

    func testTimeoutAllowsPublicationAndCancelsSlowInference() async throws {
        let stopped = expectation(description: "Inference cancelled")
        let moderator = CaptionModerator(timeout: .milliseconds(50)) { _ in
            defer { stopped.fulfill() }
            try await Task.sleep(for: .seconds(30))
            return .block(.spam)
        }
        let verdict = try await moderator.review("宇宙から出勤")
        XCTAssertEqual(verdict, .uncertain)
        await fulfillment(of: [stopped], timeout: 3)
    }

    func testCancellationNeverFallsBackToPublishing() async throws {
        let model = notebook(CaptionModerator { _ in throw CancellationError() })
        try model.change { $0.drafts[photo.id] = "保存前" }
        let before = model.journal
        do {
            try await model.save("保存前", for: photo, publish: true)
            XCTFail("A cancelled submission must stay local")
        } catch is CancellationError {}
        try await assertUnsent(model, journal: before)
    }

    func testCancellingTheSubmissionStopsTheCheckAndPreservesTheDraft() async throws {
        let started = expectation(description: "Review started")
        let stopped = expectation(description: "Review stopped")
        let model = notebook(CaptionModerator { _ in
            started.fulfill()
            defer { stopped.fulfill() }
            try await Task.sleep(for: .seconds(30))
            return .allow
        })
        try model.change { $0.drafts[photo.id] = "下書き" }
        let before = model.journal
        let request = Task { try await model.save("下書き", for: photo, publish: true) }
        await fulfillment(of: [started], timeout: 3)
        request.cancel()
        do {
            try await request.value
            XCTFail("Cancelling a check must not approve the draft")
        } catch is CancellationError {}
        await fulfillment(of: [stopped], timeout: 3)
        try await assertUnsent(model, journal: before)
    }

    func testStaleApprovalDoesNotPublishOrOverwriteANewerDraft() async throws {
        let started = expectation(description: "Review started")
        let (results, finish) = AsyncStream<CaptionModerator.Verdict>.makeStream()
        let model = notebook(CaptionModerator { _ in
            started.fulfill()
            for await verdict in results { return verdict }
            throw CancellationError()
        })
        try model.change { $0.drafts[photo.id] = "前の下書き" }
        let request = Task { try await model.save("前の下書き", for: photo, publish: true) }
        await fulfillment(of: [started], timeout: 3)
        XCTAssertTrue(model.reviewing)
        XCTAssertNil(model.journal.answers(for: photo).first)
        do {
            try await model.save("連打", for: photo, publish: true)
            XCTFail("A second request must not start")
        } catch Problem.busy {}
        try model.change { $0.drafts[photo.id] = "新しい下書き" }
        let updated = model.journal
        finish.yield(.allow)
        do {
            try await request.value
            XCTFail("Approval belongs to the earlier text")
        } catch Problem.changed {}
        try await assertUnsent(model, journal: updated)
    }

    func testReplacedRecordCannotInheritAnEarlierApproval() async throws {
        let started = expectation(description: "Reviewing a saved caption")
        let (resume, finish) = AsyncStream<Void>.makeStream()
        let model = notebook(CaptionModerator { _ in
            started.fulfill()
            for await _ in resume { return .allow }
            throw CancellationError()
        })
        try await model.save("元の記録", for: photo, publish: false)
        let saved = try XCTUnwrap(model.journal.answers(for: photo).first)
        let request = Task { try await model.publish(saved) }
        await fulfillment(of: [started], timeout: 3)
        XCTAssertNil(model.journal.answers(for: photo).first?.publication)
        try model.change {
            try $0.delete(saved)
            _ = try $0.save("次の記録", for: photo, at: Date())
        }
        let updated = model.journal
        finish.yield()
        do {
            try await request.value
            XCTFail("Publishing must stop if the saved record changes")
        } catch Problem.changed {}
        try await assertUnsent(model, journal: updated)
    }
}
