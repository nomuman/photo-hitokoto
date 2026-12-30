#if HITOKOTO_LIVE_TESTS && targetEnvironment(simulator)
import XCTest
import UserNotifications
@testable import Hitokoto

#if HITOKOTO_LOCAL_WORLD && DEBUG
@MainActor
final class StreakReservationTests: XCTestCase {
    func testSaveAndDeleteReplaceOnlyTheExpectedPhotoTitles() async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized else { return XCTFail("先に通知予約テストを実行してください。") }
        let now = Date()
        let calendar = Calendar.current
        let previous = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: now))
        let first = Topic(day: 0, slot: .morning)
        try XCTSkipIf(previous < first.release)
        let reminders = Reminders()
        var journal = Journal()
        journal.notifications = [.morning, .evening]
        _ = try journal.save("Private fixture", for: first, at: previous)
        let topics = Topic.scheduled(at: now, count: 56, enabled: journal.notifications)
        func titles() async throws -> [String: String] {
            let pending = await center.pendingNotificationRequests()
            let streak = ReminderStreak(journal: journal)
            var values = [String: String]()
            for topic in topics {
                let entry = try XCTUnwrap(pending.first { $0.identifier == "photo.topic." + topic.id })
                XCTAssertEqual(entry.content.title, streak.title(for: topic))
                XCTAssertEqual(entry.content.body, topic.photoDescription)
                XCTAssertEqual(entry.content.attachments.count, 1)
                XCTAssertEqual(entry.content.userInfo["topic"] as? String, topic.id)
                values[topic.id] = entry.content.title
            }
            return values
        }
        defer { center.removePendingNotificationRequests(withIdentifiers: topics.map { "photo.topic." + $0.id }) }
        await reminders.update(journal)
        let before = try await titles()
        let saved = try journal.save("Another private fixture", for: first, at: now)
        await reminders.update(journal, titlesOnly: true)
        let after = try await titles()
        XCTAssertNotEqual(before, after)
        try journal.delete(saved)
        await reminders.update(journal, titlesOnly: true)
        let restored = try await titles()
        XCTAssertEqual(restored, before)
    }
}
#endif

#if HITOKOTO_TAP_TEST
@MainActor
final class ScheduleBannerTests: XCTestCase {
    func testSchedulePhoto() async throws {
        let requestID = "ui-test-morning"
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized else { return XCTFail("先に通知予約テストを実行してください。") }
        center.removeDeliveredNotifications(withIdentifiers: [requestID])
        let topic = Topic(day: 0, slot: .morning)
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let content = try Reminders.content(for: topic, photo: try await TopicPhotos.shared.photo(for: topic), temporaryFile: temporary)
        XCTAssertEqual(content.attachments.count, 1)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 35, repeats: false)
        try await center.add(UNNotificationRequest(identifier: requestID, content: content, trigger: trigger))
    }
}
#endif

#endif
