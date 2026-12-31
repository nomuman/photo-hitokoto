import Foundation

struct Record: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let topic: Topic
    let text: String
    let seconds: Int
    let saved: Date
    var deliveries: [String: Delivery]
    var publication: Publication?

    var isPublished: Bool {
        guard publication?.state == .visible, let post = publication?.post else { return false }
        return UUID(uuidString: post) != nil
    }

    var visibility: String {
        switch publication?.state {
        case .visible: return isPublished ? L("公開中") : L("公開状態を確認")
        case .pending, .removing: return L("公開状態を確認")
        case .held: return L("公開停止中")
        case nil: return deliveries.isEmpty ? L("自分だけ") : L("以前の共有あり")
        }
    }

    enum Delivery: String, Codable {
        case unconfirmed, shared
    }
}

struct Publication: Codable, Equatable, Sendable {
    enum State: String, Codable, Sendable {
        case pending, visible, removing, held
    }
    var ticket = UUID().uuidString.lowercased()
    var state = State.pending
    var post: String?
    var nameChoice: NameChoice?
}

struct NameChoice: Codable, Equatable, Sendable {
    let pen: String?
    var submitted = Date()
}

enum Problem: Error, LocalizedError {
    case empty, length, invalid, future, storage, read, changed, busy, privateData, credential, artwork, unknownPublication
    case connection, unsupported, draftDeletion

    var errorDescription: String? {
        switch self {
        case .empty: L("ひとことを入力してください。")
        case .length: L("60文字まで書けます。")
        case .unsupported: L("この機能はまだ使えません。")
        case .invalid: L("改行や特殊な制御文字は使えません。")
        case .future: L("まだ開けないお題です。")
        case .storage: L("保存できません。空き容量を確認してください。")
        case .draftDeletion: L("下書きを削除できませんでした。もう一度お試しください。")
        case .read: L("記録を保護しています。アプリを削除せず、ロックを解除して読み直してください。")
        case .changed: L("記録が変わりました。もう一度開いてください。")
        case .busy: L("処理が終わるまでお待ちください。")
        case .privateData: L("連絡先や人を傷つける言葉は公開できません。")
        case .credential: L("識別情報を読み込めません。端末のロックを解除してお試しください。")
        case .artwork: L("共有画像を作れませんでした。")
        case .unknownPublication: L("端末に保存しました。公開できたか確認してください。")
        case .connection: L("通信できません。接続を確認し、もう一度お試しください。")
        }
    }
}

enum CaptionLimit {
    static let characters = 60
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping }

    func checkedCaption(forPublic: Bool = false) throws -> String {
        let line = clean
        guard !line.isEmpty, line.range(of: #"[\p{L}\p{N}\p{P}\p{S}]"#, options: .regularExpression) != nil else { throw Problem.empty }
        guard line.count <= CaptionLimit.characters, line.utf16.count <= CaptionLimit.characters * 16 else { throw Problem.length }
        guard line.range(of: #"[\p{Cc}\u2028\u2029\u202a-\u202e\u2066-\u2069\u200b\ufeff]"#, options: .regularExpression) == nil else { throw Problem.invalid }
        if forPublic {
            let canonical = line.precomposedStringWithCompatibilityMapping.lowercased()
                .replacingOccurrences(of: #"[\s\p{Cf}]"#, with: "", options: .regularExpression)
            let contact = #"https?:|www\.|@|(?:\d[-().ー–−]*){9,}|[都道府県].{1,14}[市区町村].{1,12}\d|(?:[a-z0-9_]+\.)+(?:com|net|org|jp|io|app|dev|co|me|xyz|ru|cn)(?:$|[/?#])"#
            let number = #"[\d〇零一二三四五六七八九十百]{1,5}"#
            let address = "\(number)丁目\(number)番地?\(number)号"
            let abuse = #"死ね|しねよ|殺す|消えろ|自殺しろ|ぶっ殺|自害しろ|くたばれ|(?:kill|hurt)yourself|(?:i[l’']*|iwill)killyou|去死|杀了你|殺了你|죽어라|죽여버|mátate|vamatart[eé]|vaimorrer|tötedich|tue-toi"#
            if [contact, address, abuse].contains(where: { canonical.range(of: $0, options: .regularExpression) != nil }) {
                throw Problem.privateData
            }
        }
        return line
    }
}

@propertyWrapper
struct JournalRecords: Codable, Equatable {
    struct Index {
        let answers: [Topic: [Record]]
        let published: [Record]
        let publishedTopics: Set<Topic>
        let fastest: Record?

        init(_ records: [String: Record]) {
            answers = Dictionary(grouping: records.values, by: \.topic).mapValues {
                $0.sorted { ($0.saved, $0.id) > ($1.saved, $1.id) }
            }
            published = records.values.filter(\.isPublished).sorted { $0.saved > $1.saved }
            publishedTopics = Set(published.map(\.topic))
            fastest = records.values.min { ($0.seconds, $0.saved) < ($1.seconds, $1.saved) }
        }
    }

    private final class Cache {
        let lock = NSLock()
        var index: Index?
        var encoded: Data?
    }

    private var cache = Cache()
    var wrappedValue: [String: Record] {
        didSet { cache = Cache() }
    }

    init(wrappedValue: [String: Record]) { self.wrappedValue = wrappedValue }

    init(from decoder: Decoder) throws {
        wrappedValue = try [String: Record](from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        try wrappedValue.encode(to: encoder)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.cache === rhs.cache || lhs.wrappedValue == rhs.wrappedValue
    }

    var index: Index {
        cache.lock.withLock {
            if let index = cache.index { return index }
            let index = Index(wrappedValue)
            cache.index = index
            return index
        }
    }

    func encoded() throws -> Data {
        try cache.lock.withLock {
            if let data = cache.encoded { return data }
            let data = try JSONEncoder().encode(wrappedValue)
            cache.encoded = data
            return data
        }
    }
}

struct Journal: Codable, Equatable {
    var version = 2
    @JournalRecords var records: [String: Record] = [:]
    var drafts: [String: String] = [:]
    var opened: [String: Date] = [:]
    var notifications: Set<Slot> = []
    var notificationOpens: Set<String> = []
    var laughed: Set<String> = []
    var viewedFeed: Set<String> = []
    var reviewDays: Set<Int> = []
    var hidden: Set<String> = []
    var blocked: [String: String] = [:]
    var nickname = ""
    var publicName: String?
    var lastNameChoice: NameChoice?
    var hasJoined = false
    var worldActivity: Bool?
    var opensReader: Bool?
    var seenLaughs: Set<String>?
    var askedForReminders = false

    var startsWithReader: Bool {
        opensReader == true && !publishedTopics.isEmpty
    }

    func answers(for topic: Topic) -> [Record] {
        answersByTopic[topic] ?? []
    }

    func hasPublishedAnswer(for topic: Topic, excluding ticket: String? = nil) -> Bool {
        guard let ticket else { return publishedTopics.contains(topic) }
        return answers(for: topic).contains { $0.isPublished && $0.publication?.ticket != ticket }
    }

    func isLastPublished(_ record: Record) -> Bool {
        record.isPublished && !hasPublishedAnswer(for: record.topic, excluding: record.publication?.ticket)
    }

    func record(for post: WorldPost) -> Record? {
        guard let ticket = post.ticket, let topic = post.topic else { return nil }
        return answers(for: topic).first { $0.publication?.ticket == ticket }
    }

    var answersByTopic: [Topic: [Record]] { _records.index.answers }
    var published: [Record] { _records.index.published }
    var publishedTopics: Set<Topic> { _records.index.publishedTopics }

    var hasLegacy: Bool {
        hasJoined || records.values.contains { !$0.deliveries.isEmpty }
    }

    var usesWorld: Bool {
        worldActivity == true || records.values.contains { $0.publication != nil }
    }

    var fastest: Record? { _records.index.fastest }

    fileprivate func encodedRecords() throws -> Data { try _records.encoded() }

    mutating func open(_ topic: Topic, at now: Date) {
        guard topic.release <= now else { return }
        if opened[topic.id] == nil || opened[topic.id]! > now {
            opened[topic.id] = now
        }
    }

    mutating func save(_ text: String, for topic: Topic, at now: Date, publish: Bool = false, pen: String? = nil,
                       id: String = UUID().uuidString.lowercased()) throws -> Record {
        guard topic.release <= now, topic.day >= 0 else { throw Problem.future }
        guard records[id] == nil else { throw Problem.changed }
        let line = try text.checkedCaption(forPublic: publish)
        open(topic, at: now)
        let elapsed = max(1, Int(now.timeIntervalSince(opened[topic.id] ?? now)))
        let record = Record(id: id, topic: topic, text: line, seconds: elapsed, saved: now,
                            deliveries: [:], publication: publish ? Publication(nameChoice: NameChoice(pen: pen, submitted: now)) : nil)
        records[id] = record
        opened[topic.id] = nil
        drafts[topic.id] = nil
        return record
    }

    mutating func setPublication(_ value: Publication?, for record: Record) throws {
        guard records[record.id]?.topic == record.topic else { throw Problem.changed }
        if let old = records[record.id]?.publication?.post, old != value?.post {
            seenLaughs?.remove(old)
        }
        if value?.state == .visible, let choice = value?.nameChoice {
            if choice.submitted > (lastNameChoice?.submitted ?? .distantPast) { lastNameChoice = choice }
            if let pen = choice.pen { publicName = pen }
        }
        records[record.id]?.publication = value
        if value?.state == .visible { records[record.id]?.publication?.nameChoice = nil }
        if value != nil { worldActivity = true }
    }

    mutating func clearLegacy() {
        for key in Array(records.keys) { records[key]?.deliveries.removeAll() }
        nickname = ""
        hasJoined = false
    }

    mutating func clearWorld() {
        for key in Array(records.keys) { records[key]?.publication = nil }
        worldActivity = nil
        publicName = nil
        lastNameChoice = nil
        laughed = []
        seenLaughs = nil
        blocked = [:]
        hidden = []
    }

    mutating func delete(_ record: Record) throws {
        guard let current = records[record.id], current.topic == record.topic else { throw Problem.changed }
        if let post = current.publication?.post { seenLaughs?.remove(post) }
        records[record.id] = nil
    }
}

struct JournalFile {
    struct Revision: Sendable {
        let id: UUID
        var editing: Topic?
    }

    private struct Draft: Codable {
        let revision: UUID
        let topic: Topic
        let text: String
    }

    private struct Snapshot: Codable {
        private enum CodingKeys: String, CodingKey { case draftRevision }
        var journal: Journal
        let draftRevision: UUID?

        init(_ journal: Journal, revision: UUID) {
            self.journal = journal
            draftRevision = revision
        }

        init(from decoder: Decoder) throws {
            journal = try Journal(from: decoder)
            let values = try decoder.container(keyedBy: CodingKeys.self)
            draftRevision = try values.decodeIfPresent(UUID.self, forKey: .draftRevision)
        }

        func encode(to encoder: Encoder) throws {
            try journal.encode(to: encoder)
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encodeIfPresent(draftRevision, forKey: .draftRevision)
        }

        func data() throws -> Data {
            let encoder = JSONEncoder()
            guard !journal.records.isEmpty else { return try encoder.encode(self) }
            var metadata = self
            metadata.journal.records = [:]
            var data = try encoder.encode(metadata)
            let empty = Data(#""records":{}"#.utf8)
            guard let field = data.range(of: empty),
                  data.range(of: empty, options: .backwards) == field else { return try encoder.encode(self) }
            data.replaceSubrange((field.upperBound - 2)..<field.upperBound, with: try journal.encodedRecords())
            return data
        }
    }

    let url: URL
    var draftURL: URL { url.deletingLastPathComponent().appending(path: "hitokoto-draft.json") }

    init(directory: URL = .applicationSupportDirectory) {
        url = directory.appending(path: "hitokoto-v1.json")
    }

    func load() throws -> Journal { try read().journal }

    func read() throws -> (journal: Journal, revision: Revision?) {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return (Journal(), nil)
        } catch {
            throw Problem.read
        }
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { throw Problem.read }
        var result = snapshot.journal
        guard [1, 2].contains(result.version),
              result.records.allSatisfy({ key, value in
                  value.topic.day >= 0 && value.topic.day < 365000 &&
                  key == (result.version == 1 ? value.topic.id : value.id)
              }) else { throw Problem.read }
        if result.version == 1 {
            var migrated: [String: Record] = [:]
            for record in result.records.values {
                guard migrated[record.id] == nil else { throw Problem.read }
                migrated[record.id] = record
                if result.drafts[record.topic.id] == nil { result.opened[record.topic.id] = nil }
            }
            result.records = migrated
            result.version = 2
        }
        guard let id = snapshot.draftRevision else { return (result, nil) }
        var revision = Revision(id: id)
        do {
            let draft = try JSONDecoder().decode(Draft.self, from: Data(contentsOf: draftURL))
            if draft.revision == id {
                guard (0..<365000).contains(draft.topic.day) else { throw Problem.read }
                result.drafts[draft.topic.id] = draft.text
                revision.editing = draft.topic
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
        } catch {
            throw Problem.read
        }
        return (result, revision)
    }

    func writeDraft(_ text: String, for topic: Topic, revision: Revision) throws {
        guard revision.editing == nil || revision.editing == topic else { throw Problem.changed }
        do {
            let data = try JSONEncoder().encode(Draft(revision: revision.id, topic: topic, text: text))
            try data.write(to: draftURL, options: [.atomic, .completeFileProtection])
        } catch {
            throw Problem.storage
        }
    }

    func removeDraft() throws {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: draftURL.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { throw Problem.draftDeletion }
            try FileManager.default.removeItem(at: draftURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
        } catch {
            throw Problem.draftDeletion
        }
    }

    @discardableResult
    func write(_ snapshot: Journal) throws -> Revision {
        let revision = Revision(id: UUID())
        do {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try Snapshot(snapshot, revision: revision.id).data()
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            try? removeDraft()
            return revision
        } catch {
            throw Problem.storage
        }
    }
}
