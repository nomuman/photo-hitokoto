import Foundation
import Security
import StoreKit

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
    var signature: String?
    var country: String?

    var flag: PostFlag? { country.flatMap(PostFlag.init) }
    var mine: Bool { ticket != nil }
    var topic: Topic? { Topic(dayKey: day, slot: slot) }

    func visible(in journal: Journal) -> Bool {
        guard let topic, journal.hasPublishedAnswer(for: topic) else { return false }
        return !journal.hidden.contains(id) && journal.blocked[author] == nil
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
        case feed, publish, removeFlag, removeName, withdraw, status, laugh, report, erase, showcase
    }
    let action: Action
    var day: String?
    var slot: Slot?
    var ticket: String?
    var message: String?
    var post: String?
    var before: Int64?
    var reason: Report?
    var shelf: Shelf?
    var author: String?
    var pen: String?
    var works: [String]?
    var showFlag: Bool?
    var appTransaction: String?

    static func publish(_ record: Record, ticket: String, showFlag: Bool = false, pen: String? = nil) -> Self {
        Self(action: .publish, day: record.topic.dayKey, slot: record.topic.slot,
             ticket: ticket, message: record.text, pen: pen, showFlag: showFlag ? true : nil)
    }

    static func page(for topic: Topic?, before: Int64?, shelf: Shelf = .latest, author: String? = nil) -> Self {
        Self(action: .feed, day: topic?.dayKey, slot: topic?.slot, before: before,
             shelf: shelf == .latest ? nil : shelf, author: author)
    }
}

struct ServerFailure: Decodable, LocalizedError, Equatable {
    let error: String

    var deniesReading: Bool { ["locked", "suspended", "retired"].contains(error) }
    var errorDescription: String? {
        switch error {
        case "gone": L("このひとことは公開されていません。")
        case "self": L("自分の投稿には使えません。")
        case "locked": L("公開状態を確認")
        case "nameTaken": L("この名前は使われています。別の名前を選んでください。")
        case "nameOwned": L("登録した公開名を使ってください。")
        case "content": Problem.privateData.localizedDescription
        case "future": Problem.future.localizedDescription
        case "length": Problem.length.localizedDescription
        case "invalid", "conflict": L("操作を受け付けられませんでした。画面を開き直してください。")
        case "unsupported": Problem.unsupported.localizedDescription
        case "limit": L("しばらく待ってからお試しください。")
        case "suspended": L("現在、公開を停止しています。")
        case "store", "storeRequired", "storeMismatch": L("App Storeでアプリの入手を確認できません。通信とサインインを確認して、もう一度お試しください。")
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
        case world, operation(Command.Action)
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
    typealias DownloadProof = @Sendable () async throws -> String
    private let downloadProof: DownloadProof?
    private let refreshProof: DownloadProof?
    private var refreshOnNextWrite = false
    private static let verified = Data("store-v1".utf8)

    init(account: String = "world-installation", base: URL = service, configuration config: URLSessionConfiguration = .ephemeral,
         downloadProof: DownloadProof? = nil, refreshProof: DownloadProof? = nil) {
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        endpoint = base.appending(path: "api/v1")
        self.account = account
        #if DEBUG && targetEnvironment(simulator)
        if base.host == "127.0.0.1" {
            if let downloadProof {
                self.downloadProof = downloadProof
            } else if base == Self.service {
                self.downloadProof = { "local-test" }
            } else {
                self.downloadProof = nil
            }
            self.refreshProof = refreshProof
            return
        }
        #endif
        self.downloadProof = { try await Self.proof(AppTransaction.shared) }
        self.refreshProof = { try await Self.proof(AppTransaction.refresh()) }
    }

    private static func proof(_ result: VerificationResult<AppTransaction>) throws -> String {
        guard case .verified(let transaction) = result,
              transaction.bundleID == Bundle.main.bundleIdentifier,
              !transaction.appTransactionID.isEmpty else { throw ServerFailure(error: "store") }
        return result.jwsRepresentation
    }

    private func proofForWrite(_ shared: DownloadProof) async throws -> String {
        try Task.checkCancellation()
        if !refreshOnNextWrite {
            do {
                return try await shared()
            } catch is CancellationError {
                throw CancellationError()
            } catch StoreKitError.userCancelled {
                throw StoreKitError.userCancelled
            } catch {
                try Task.checkCancellation()
            }
        }
        guard let refreshProof else { throw ServerFailure(error: "store") }
        return try await refreshProof()
    }

    private var identity: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "jp.nomuman.photo-hitokoto",
            kSecAttrAccount as String: account
        ]
    }

    private struct Access {
        let data: Data
        let verified: Bool
        var token: String { data.map { String(format: "%02x", $0) }.joined() }
    }

    private func stored() throws -> Access? {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let item = result as? [String: Any],
              let data = item[kSecValueData as String] as? Data, data.count == 32 else { throw Problem.credential }
        return Access(data: data, verified: item[kSecAttrGeneric as String] as? Data == Self.verified)
    }

    func needsStoreCheck() -> Bool {
        (try? stored())?.verified != true
    }

    private func setVerified(_ verified: Bool, for access: Access) {
        guard let current = try? stored(), current.data == access.data, current.verified != verified else { return }
        let change = [kSecAttrGeneric as String: verified ? Self.verified : Data()]
        SecItemUpdate(identity as CFDictionary, change as CFDictionary)
    }

    private func access(for action: Command.Action) throws -> Access {
        if let current = try stored() { return current }
        guard action == .publish else { throw Problem.credential }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw Problem.credential }
        let data = Data(bytes)
        var item = identity
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Problem.credential }
        return Access(data: data, verified: false)
    }

    func hasIdentity() -> Bool {
        SecItemCopyMatching(identity as CFDictionary, nil) == errSecSuccess
    }

    func clearIdentity() throws {
        let status = SecItemDelete(identity as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Problem.credential }
    }

    func send<T: Decodable>(_ command: Command, as type: T.Type = T.self) async throws -> T {
        let now = ContinuousClock.now
        if let deadline = retryAfter[.world], deadline > now { throw ServerFailure(error: "limit") }
        if let deadline = retryAfter[.operation(command.action)], deadline > now {
            throw ServerFailure(error: "limit")
        }
        let store = downloadProof != nil && command.action == .publish
        let access = try access(for: command.action)
        var body = command
        body.appTransaction = nil
        if store, !access.verified, let downloadProof {
            do {
                body.appTransaction = try await proofForWrite(downloadProof)
                try Task.checkCancellation()
            } catch {
                throw ServerFailure(error: "store")
            }
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + access.token, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        do {
            let (data, response) = try await session.data(for: request)
            guard let result = response as? HTTPURLResponse else { throw Problem.connection }
            if result.statusCode == 429 {
                let seconds = result.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
                let limit: Limit = seconds != nil ? .world : .operation(command.action)
                let deadline = ContinuousClock.now.advanced(by: .seconds(min(3600, max(1, seconds ?? 60))))
                retryAfter[limit] = max(retryAfter[limit] ?? deadline, deadline)
                throw ServerFailure(error: "limit")
            }
            guard result.statusCode == 200 else {
                let failure = (try? JSONDecoder().decode(ServerFailure.self, from: data)) ?? ServerFailure(error: "server")
                if result.statusCode == 404, failure.error == "route" { throw ServerFailure(error: "unsupported") }
                if result.statusCode == 403, body.appTransaction != nil, failure.error == "store" {
                    refreshOnNextWrite = true
                }
                if store, failure.error == "storeRequired" { setVerified(false, for: access) }
                throw failure
            }
            let value = try JSONDecoder().decode(type, from: data)
            if store, !access.verified {
                refreshOnNextWrite = false
                setVerified(true, for: access)
            }
            return value
        } catch let error as ServerFailure {
            throw error
        } catch {
            throw Problem.connection
        }
    }
}
