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
    case off, checking, scheduling, preparingPhotos, denied, unavailable
    case scheduled, missingPhotos
    case incomplete(Int, Int)

    var detail: String? {
        switch self {
        case .checking: return L("通知の許可を確認中…")
        case .scheduling: return L("通知の予約を更新中…")
        case .preparingPhotos: return L("通知の写真を準備中…")
        case .scheduled: return L("通知を予約しました")
        default: return warning
        }
    }

    var warning: String? {
        switch self {
        case .off, .checking, .scheduling, .preparingPhotos, .scheduled: return nil
        case .denied: return L("端末の設定で通知を許可してください。")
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

struct ReminderStreak {
    private let calendar: Calendar
    private let last: Date?
    private let following: Date?
    private let count: Int

    init(journal: Journal, now: Date = Date(), timeZone: TimeZone = .current) {
        self.init(records: journal.records, now: now, timeZone: timeZone)
    }

    init(records: [String: Record], now: Date = Date(), timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
        let days = Set(records.values.compactMap { record in
            record.saved <= now && record.topic.release <= now ? calendar.startOfDay(for: record.saved) : nil
        })
        let latest = days.max()
        last = latest
        following = latest.flatMap { calendar.dateInterval(of: .day, for: $0)?.end }
        var day = latest
        var length = 0
        while let current = day, days.contains(current) {
            length += 1
            day = calendar.date(byAdding: .day, value: -1, to: current).map { calendar.startOfDay(for: $0) }
        }
        count = length
    }

    func title(for topic: Topic) -> String {
        let day = calendar.startOfDay(for: topic.release)
        if day == last, count >= 2 {
            switch (count + (topic.slot == .morning ? 1 : 0)) % 3 {
            case 1: return L("🎉 %ld日連続達成！", count)
            case 2: return L("👏 %ld日連続で書けた！", count)
            default: return L("今日も書いて%ld日連続！", count)
            }
        }
        guard day == following else { return L("お題が届きました") }
        if count >= 2, calendar.component(.hour, from: topic.release) < 12 {
            switch count % 3 {
            case 0: return L("🔥 昨日まで%ld日連続！", count)
            case 1: return L("昨日まで%ld日連続。今日はどう書く？", count)
            default: return L("昨日まで%ld日連続。今日の一枚は？", count)
            }
        }
        switch (count + (topic.slot == .morning ? 1 : 0)) % 3 {
        case 0: return L("あとひとことで%ld日連続！", count + 1)
        case 1: return L("今日も書けば%ld日連続！", count + 1)
        default: return L("この一枚で%ld日連続に挑戦！", count + 1)
        }
    }
}

@MainActor
final class Reminders: ObservableObject {
    @Published private(set) var status: ReminderStatus = .off
    @Published private(set) var busy = false
    private let center = UNUserNotificationCenter.current()
    private static let prefix = "photo.topic."
    private var requested: (slots: Set<Slot>, records: [String: Record], ask: Bool, titlesOnly: Bool)?

    func update(_ journal: Journal, ask: Bool = false, titlesOnly: Bool = false) async {
        let slots = journal.notifications
        if slots.isEmpty && titlesOnly { return }
        requested = (slots, journal.records, ask || requested?.ask == true, titlesOnly && !busy)
        guard !busy else { return }
        busy = true
        defer { busy = false }
        while let (slots, records, prompt, localOnly) = requested {
            requested = nil
            status = .checking
            let streak = await Task.detached(priority: .utility) {
                ReminderStreak(records: slots.isEmpty ? [:] : records)
            }.value
            status = await apply(slots, streak: streak, ask: prompt, titlesOnly: localOnly)
        }
    }

    private func apply(_ slots: Set<Slot>, streak: ReminderStreak, ask: Bool, titlesOnly: Bool) async -> ReminderStatus {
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
        status = .scheduling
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
            let title = streak.title(for: topic)
            let previous = old[topic.id]
            if titlesOnly && (previous == nil || previous?.title == title) { continue }
            if let previous, Self.isCurrent(previous, for: topic, title: title) { continue }
            let photo = await TopicPhotos.shared.cached(topic)
            if photo == nil && !titlesOnly { missing.append(topic) }
            if photo == nil, previous?.attachments.isEmpty == false, previous?.title == title,
               topic.photoYear == 1 { continue }
            do {
                try await register(topic, photo: photo, title: title)
            } catch {
                do {
                    try await register(topic, photo: nil, title: title)
                } catch {
                    if let previous, previous.title != title {
                        center.removePendingNotificationRequests(withIdentifiers: [Self.prefix + topic.id])
                    }
                }
            }
        }
        if !missing.isEmpty { status = .preparingPhotos }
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
                try? await register(topic, photo: photo, title: streak.title(for: topic))
            }
        }
        var result = await pending()
        for _ in 0..<3 where result.count != desired.count && requested == nil {
            try? await Task.sleep(for: .milliseconds(220))
            result = await pending()
        }
        if desired.contains(where: { topic in
            guard let content = result[topic.id] else { return false }
            return content.title != streak.title(for: topic)
        }) { return .unavailable }
        return .verify(desired, pending: result.mapValues { !$0.attachments.isEmpty })
    }

    static func isCurrent(_ content: UNNotificationContent, for topic: Topic, title: String = L("お題が届きました")) -> Bool {
        !content.attachments.isEmpty &&
        content.userInfo["language"] as? String == (Bundle.main.preferredLocalizations.first ?? "en") &&
        content.title == title &&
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

    nonisolated static func content(for topic: Topic, photo: TopicPhoto?, temporaryFile: URL) throws -> UNMutableNotificationContent {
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

    private func register(_ topic: Topic, photo: TopicPhoto?, title: String) async throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: temp) }
        let content = try await Task.detached(priority: .utility) {
            try Self.content(for: topic, photo: photo, temporaryFile: temp)
        }.value
        content.title = title
        var when = Topic.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: topic.release)
        when.calendar = Topic.calendar
        when.timeZone = Topic.calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        guard let next = trigger.nextTriggerDate(), abs(next.timeIntervalSince(topic.release)) < 1 else { throw Problem.future }
        try await center.add(UNNotificationRequest(identifier: Self.prefix + topic.id, content: content, trigger: trigger))
    }
}
