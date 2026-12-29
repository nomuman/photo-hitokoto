#if HITOKOTO_LIVE_TESTS && targetEnvironment(simulator)
import XCTest
import UserNotifications
@testable import Hitokoto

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
