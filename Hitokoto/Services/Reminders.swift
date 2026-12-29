import SwiftUI
import UserNotifications

struct DeliveryRoute: Identifiable, Equatable {
    let id = UUID()
    let topic: Topic
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var route: DeliveryRoute?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let opened = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let key = response.notification.request.content.userInfo["topic"] as? String
        Task { @MainActor in
            defer { completionHandler() }
            guard opened, let key, let topic = Topic(id: key) else { return }
            route = DeliveryRoute(topic: topic)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

enum ReminderStatus: Equatable {
    case off, checking, denied, unavailable
    case scheduled, missingPhotos
    case incomplete(Int, Int)

    var warning: String? {
        switch self {
        case .off, .checking, .scheduled: return nil
        case .denied: return L("iPhoneの設定で通知を許可してください。")
        case .unavailable: return L("予約を確認できませんでした。")
        case .missingPhotos: return L("一部は写真なしで届きます。")
        case .incomplete(let actual, let desired):
            if actual == desired { return L("古い通知の予約が残っています。予約を更新してください。") }
            return L("%ld件中%ld件の予約を確認しました。", desired, actual)
        }
    }

    static func verify(_ topics: [Topic], pending: [String: Bool]) -> Self {
        guard !topics.isEmpty else { return pending.isEmpty ? .off : .unavailable }
        let count = topics.filter { pending[$0.id] != nil }.count
        guard count == topics.count, count == pending.count else { return .incomplete(count, topics.count) }
        return pending.values.contains(false) ? .missingPhotos : .scheduled
    }
}

@MainActor
final class Reminders: ObservableObject {
    @Published private(set) var status: ReminderStatus = .off
    @Published private(set) var busy = false
    private let center = UNUserNotificationCenter.current()
    private static let prefix = "photo.topic."
    private var requested: (Set<Slot>, Bool)?

    func update(_ selection: Set<Slot>, ask: Bool = false) async {
        requested = (selection, ask)
        guard !busy else { return }
        busy = true
        defer { busy = false }
        while let (slots, prompt) = requested {
            requested = nil
            status = .checking
            status = await apply(slots, ask: prompt)
        }
    }

    private func apply(_ slots: Set<Slot>, ask: Bool) async -> ReminderStatus {
        var desired = Topic.scheduled(at: Date(), count: 56, enabled: slots)
        var allowed = (await center.notificationSettings()).authorizationStatus
        if !slots.isEmpty && allowed == .notDetermined && ask {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                allowed = (await center.notificationSettings()).authorizationStatus
            } catch {
                return .unavailable
            }
        }
        if allowed == .denied || allowed == .notDetermined { desired = [] }
        let old = await pending()
        let ids = Set(desired.map(\.id))
        let obsolete = old.keys.filter { !ids.contains($0) }
        if !obsolete.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: obsolete.map { Self.prefix + $0 })
        }
        if !slots.isEmpty, allowed == .denied { return .denied }
        if !slots.isEmpty, allowed == .notDetermined { return .unavailable }
        var missing = [Topic]()
        for topic in desired {
            if requested != nil { break }
            if let content = old[topic.id], Self.isCurrent(content, for: topic) { continue }
            let photo = await TopicPhotos.shared.cached(topic)
            if photo == nil { missing.append(topic) }
            if photo == nil, old[topic.id]?.attachments.isEmpty == false, topic.photoYear == 1 { continue }
            do {
                try await register(topic, photo: photo)
            } catch {
                if old[topic.id]?.attachments.isEmpty ?? true {
                    try? await register(topic, photo: nil)
                }
            }
        }
        for start in stride(from: 0, to: missing.count, by: 4) {
            guard requested == nil, !Task.isCancelled else { break }
            let batch = missing[start..<min(start + 4, missing.count)]
            let downloaded = await withTaskGroup(of: (Topic, TopicPhoto?).self) { group in
                for topic in batch {
                    group.addTask { (topic, try? await TopicPhotos.shared.photo(for: topic)) }
                }
                var ready = [(Topic, TopicPhoto)]()
                for await (topic, photo) in group {
                    if let photo { ready.append((topic, photo)) }
                }
                return ready
            }
            guard !downloaded.isEmpty else { break }
            for (topic, photo) in downloaded where requested == nil {
                try? await register(topic, photo: photo)
            }
        }
        var result = await pending()
        for _ in 0..<3 where result.count != desired.count && requested == nil {
            try? await Task.sleep(for: .milliseconds(220))
            result = await pending()
        }
        return .verify(desired, pending: result.mapValues { !$0.attachments.isEmpty })
    }

    static func isCurrent(_ content: UNNotificationContent, for topic: Topic) -> Bool {
        !content.attachments.isEmpty &&
        content.userInfo["language"] as? String == (Bundle.main.preferredLocalizations.first ?? "en") &&
        content.title == L("お題が届きました") &&
        content.userInfo["photoVersion"] as? Int == 1 &&
        (topic.photoYear != 1 || content.body == topic.photoDescription)
    }

    private func pending() async -> [String: UNNotificationContent] {
        var items: [String: UNNotificationContent] = [:]
        for request in await center.pendingNotificationRequests() where request.identifier.hasPrefix(Self.prefix) {
            let key = String(request.identifier.dropFirst(Self.prefix.count))
            guard let topic = Topic(id: key), request.content.userInfo["topic"] as? String == key,
                  let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  let date = trigger.nextTriggerDate(), abs(date.timeIntervalSince(topic.release)) < 1 else {
                center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                continue
            }
            items[key] = request.content
        }
        return items
    }

    static func content(for topic: Topic, photo: TopicPhoto?, temporaryFile: URL) throws -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = L("お題が届きました")
        content.body = photo?.description(for: topic) ?? topic.photoDescription
        content.sound = .default
        content.userInfo = ["topic": topic.id, "photoVersion": 1, "language": Bundle.main.preferredLocalizations.first ?? "en"]
        if let photo {
            guard photo.picture.id == topic.id, let jpeg = photo.image.jpegData(compressionQuality: 0.75) else {
                throw Problem.artwork
            }
            try jpeg.write(to: temporaryFile)
            content.attachments = [try UNNotificationAttachment(identifier: "picture", url: temporaryFile)]
        }
        return content
    }

    private func register(_ topic: Topic, photo: TopicPhoto?) async throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: temp) }
        let content = try Self.content(for: topic, photo: photo, temporaryFile: temp)
        var when = Topic.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: topic.release)
        when.calendar = Topic.calendar
        when.timeZone = Topic.calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        guard let next = trigger.nextTriggerDate(), abs(next.timeIntervalSince(topic.release)) < 1 else { throw Problem.future }
        try await center.add(UNNotificationRequest(identifier: Self.prefix + topic.id, content: content, trigger: trigger))
    }
}
