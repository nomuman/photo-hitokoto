import Foundation
import Security

struct WorldPost: Identifiable, Decodable, Equatable, Sendable {
    let id: String
    let author: String
    let ticket: String?
    let day: String
    let slot: Slot
    let message: String
    var laughs: Int
    var reacted: Bool
    let best: Bool
    var slotBest: Bool?
    var featured: Bool?
    var pen: String?
    var country: String?

    var flag: PostFlag? { country.flatMap(PostFlag.init) }
    var mine: Bool { ticket != nil }
    var topic: Topic? { Topic(dayKey: day, slot: slot) }

    func visible(in journal: Journal) -> Bool {
        guard let topic, journal.hasPublishedAnswer(for: topic) else { return false }
        return !journal.hidden.contains(id) && journal.blocked[author] == nil
    }
}

struct WeeklyChoice: Decodable, Identifiable, Equatable, Sendable {
    let day: String
    let slot: Slot
    let count: Int
    let mine: Bool
    var answered: Bool?

    var id: String { day + "." + String(slot.rawValue) }
    var topic: Topic? { Topic(dayKey: day, slot: slot) }
}

struct WeeklyBallot: Decodable, Sendable {
    let choices: [WeeklyChoice]
    let voting: Bool
    var selected: Topic? { choices.first(where: { $0.mine })?.topic }
    func validate(now: Date = Date()) throws {
        if choices.isEmpty && !voting { return }
        let monday = Topic(day: 1, slot: .morning).release
        let start = 1 + Int(floor(now.timeIntervalSince(monday) / (7 * 86400))) * 7
        let expected = [
            Topic(day: start + 4, slot: .morning),
            Topic(day: start + 4, slot: .evening),
            Topic(day: start + 5, slot: .morning)
        ]
        guard now >= monday, choices.count == 3, choices.compactMap({ $0.topic }) == expected,
              voting == (now < expected[0].release), choices.filter({ $0.mine }).count <= 1,
              choices.allSatisfy({ $0.count >= ($0.mine ? 1 : 0) }) else { throw Problem.changed }
    }

    var leaders: [WeeklyChoice] {
        let maximum = choices.map { $0.count }.max() ?? 0
        return choices.filter { maximum > 0 && $0.count == maximum }
    }
}

enum Shelf: String, Encodable, CaseIterable {
    case latest, picks, liked, responses, portfolio
}

struct WorldPage: Decodable {
    struct LockedPrompt: Decodable {
        let day: String
        let slot: Slot
    }

    let items: [WorldPost]
    let next: Int64?
    let locked: [LockedPrompt]
    var weekly: [WeeklyChoice]?
}

struct PublicStatus: Decodable {
    enum State: String, Decodable {
        case published = "public"
        case held, absent
    }
    let state: State
    let post: String?
}

struct Receipt: Decodable {
    let ok: Bool
    let laughs: Int?
}

enum Report: String, CaseIterable, Identifiable, Encodable {
    case abuse, privacy, spam, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .abuse: L("嫌がらせ・不適切な内容")
        case .privacy: L("個人情報")
        case .spam: L("宣伝・スパム")
        case .other: L("その他")
        }
    }
}

struct Command: Encodable {
    enum Action: String, Encodable {
        case feed, publish, removeFlag, withdraw, status, laugh, report, erase, forget, week, choose, showcase
    }
    let action: Action
    var day: String?
    var slot: Slot?
    var ticket: String?
    var message: String?
    var post: String?
    var before: Int64?
    var reason: Report?
    var entry: String?
    var shelf: Shelf?
    var author: String?
    var pen: String?
    var works: [String]?
    var showFlag: Bool?

    static func publish(_ record: Record, ticket: String, showFlag: Bool = false) -> Self {
        Self(action: .publish, day: record.topic.dayKey, slot: record.topic.slot,
             ticket: ticket, message: record.text, showFlag: showFlag ? true : nil)
    }

    static func page(for topic: Topic?, before: Int64?, shelf: Shelf = .latest, author: String? = nil) -> Self {
        Self(action: .feed, day: topic?.dayKey, slot: topic?.slot, before: before,
             shelf: shelf == .latest ? nil : shelf, author: author)
    }

    var compatibleWithV2: Bool {
        switch action {
        case .status, .withdraw, .erase: true
        default: false
        }
    }
}

struct ServerFailure: Decodable, LocalizedError, Equatable {
    let error: String
    var errorDescription: String? {
        switch error {
        case "gone": L("このひとことは公開されていません。")
        case "self": L("自分の投稿には使えません。")
        case "locked": L("公開状態を確認")
        case "content": Problem.privateData.localizedDescription
        case "future": Problem.future.localizedDescription
        case "length": Problem.length.localizedDescription
        case "invalid", "conflict": L("操作を受け付けられませんでした。画面を開き直してください。")
        case "unsupported": Problem.unsupported.localizedDescription
        case "closed": L("今週の投票は終わりました。")
        case "limit": L("しばらく待ってからお試しください。")
        case "suspended": L("現在、公開を停止しています。")
        case "retired": L("この操作は取り消されました。")
        default: Problem.connection.localizedDescription
        }
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor WorldAPI {
    private enum Limit: Hashable {
        case world, legacy, operation(Command.Action)
    }

    private var retryAfter: [Limit: ContinuousClock.Instant] = [:]
    static let origin = URL(string: "https://photo-hitokoto.nomuman625.workers.dev")!
    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    static let service = URL(string: "http://127.0.0.1:8797")!
    #else
    static let service = origin
    #endif
    private let session: URLSession
    private let account: String
    private let endpoint: URL
    private var usePrevious = false

    init(account: String = "world-installation", base: URL = service, configuration config: URLSessionConfiguration = .ephemeral) {
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        endpoint = base
        self.account = account
    }

    private func identity(_ legacy: Bool) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "jp.nomuman.photo-hitokoto",
            kSecAttrAccount as String: legacy ? "circle-installation" : account
        ]
    }

    private func token(for action: Command.Action, legacy: Bool) throws -> String {
        var query = identity(legacy)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        let data: Data
        if status == errSecSuccess, let value = result as? Data, value.count == 32 {
            data = value
        } else if status == errSecItemNotFound, !legacy, [.week, .publish, .choose].contains(action) {
            var bytes = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw Problem.credential }
            data = Data(bytes)
            if action != .week {
                var item = identity(legacy)
                item[kSecValueData as String] = data
                item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Problem.credential }
            }
        } else {
            throw Problem.credential
        }
        return data.map { String(format: "%02x", $0) }.joined()
    }

    func hasIdentity(legacy: Bool = false) -> Bool {
        SecItemCopyMatching(identity(legacy) as CFDictionary, nil) == errSecSuccess
    }

    func clearIdentity(legacy: Bool = false) throws {
        let status = SecItemDelete(identity(legacy) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Problem.credential }
    }

    func send<T: Decodable>(_ command: Command, legacy: Bool = false, as type: T.Type = T.self) async throws -> T {
        guard !legacy || command.action == .forget || command.action == .erase else { throw Problem.changed }
        let scope: Limit = legacy ? .legacy : .world
        let now = ContinuousClock.now
        if let deadline = retryAfter[scope], deadline > now { throw ServerFailure(error: "limit") }
        if !legacy, let deadline = retryAfter[.operation(command.action)], deadline > now {
            throw ServerFailure(error: "limit")
        }
        let route = legacy ? "v1" : (usePrevious ? "v2" : "v3")
        if route == "v2", !command.compatibleWithV2 { throw ServerFailure(error: "unsupported") }
        var request = URLRequest(url: endpoint.appending(path: route))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + (try token(for: command.action, legacy: legacy)), forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(command)
        do {
            let (data, response) = try await session.data(for: request)
            guard let result = response as? HTTPURLResponse else { throw Problem.connection }
            if result.statusCode == 429 {
                let seconds = result.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
                let limit: Limit = legacy || seconds != nil ? scope : .operation(command.action)
                let deadline = ContinuousClock.now.advanced(by: .seconds(min(3600, max(1, seconds ?? 60))))
                retryAfter[limit] = max(retryAfter[limit] ?? deadline, deadline)
                throw ServerFailure(error: "limit")
            }
            if route == "v3", result.statusCode == 404,
               (try? JSONDecoder().decode(ServerFailure.self, from: data))?.error == "route" {
                usePrevious = true
                return try await send(command, as: type)
            }
            guard result.statusCode == 200 else {
                throw (try? JSONDecoder().decode(ServerFailure.self, from: data)) ?? ServerFailure(error: "server")
            }
            return try JSONDecoder().decode(type, from: data)
        } catch let error as ServerFailure {
            throw error
        } catch {
            throw Problem.connection
        }
    }

    func clearLegacy() async throws {
        struct Previous: Decodable { let circles: [String] }
        let result: Previous = try await send(Command(action: .erase), legacy: true)
        guard result.circles.isEmpty else { throw Problem.changed }
    }
}
