import SwiftUI

enum Screen: Hashable {
    case today, world, history
}

enum Page: Identifiable {
    case settings
    case compose(Topic)
    case visibility(Topic)
    case photo(Topic)
    case sample
    case share(SocialPost)

    var id: String {
        switch self {
        case .settings: "settings"
        case .compose(let topic): "compose" + topic.id
        case .visibility(let topic): "visibility" + topic.id
        case .photo(let topic): "photo" + topic.id
        case .sample: "sample"
        case .share(let post): "share" + post.id
        }
    }
}

enum Incoming {
    case notice(Topic)
}

@MainActor
@Observable
final class Notebook {
    let file: JournalFile
    let api: WorldAPI
    private let moderator: CaptionModerator
    let timeline = Timeline()
    private(set) var journal = Journal() {
        didSet {
            if oldValue.records != journal.records { timeline.invalidate() }
        }
    }
    private(set) var readError = false
    private(set) var current = Date()
    private(set) var working = false
    private(set) var reviewing = false
    var tab = Screen.today
    var topic = Topic.latest(at: Date()) ?? Topic(day: 0, slot: .morning)
    var page: Page?
    var queued: Incoming?
    var message: String?
    var successCount = 0

    init(file: JournalFile = JournalFile(), api: WorldAPI = WorldAPI(), moderator: CaptionModerator = .onDevice) {
        self.file = file
        self.api = api
        self.moderator = moderator
        load()
    }

    func load() {
        do {
            journal = try file.load()
            readError = false
        } catch {
            readError = true
        }
    }

    @discardableResult
    func change<T>(_ transform: (inout Journal) throws -> T) throws -> T {
        guard !readError else { throw Problem.read }
        var next = journal
        let result = try transform(&next)
        if journal != next {
            try file.write(next)
            journal = next
        }
        return result
    }

    func note(_ transform: (inout Journal) -> Void) {
        do { try change(transform) }
        catch { message = error.localizedDescription }
    }

    func appeared(_ topic: Topic, at date: Date = Date()) {
        if journal.opened[topic.id] == nil && !readError {
            note { $0.open(topic, at: date) }
        }
    }

    func tick(_ date: Date = Date()) {
        let was = Topic.latest(at: current)
        let now = Topic.latest(at: date)
        current = date
        guard let now, was != now else { return }
        if page == nil, topic == was || topic.day != now.day { topic = now }
    }

    func receive(_ event: Incoming) {
        guard page == nil, !working, !readError else { queued = event; return }
        queued = nil
        tick()
        switch event {
        case .notice(let target):
            guard target.release <= current else { message = Problem.future.localizedDescription; return }
            note { $0.notificationOpens.insert(target.id) }
            tab = .today
            topic = target
            appeared(target)
        }
    }

    func resumeEvent() {
        if let queued, page == nil, !working, !readError { receive(queued) }
    }

    private func exclusive(_ perform: () async throws -> Void) async throws {
        guard !working, !readError else { throw readError ? Problem.read : .busy }
        working = true
        defer { working = false }
        do { try await perform() }
        catch let failure as ServerFailure where ["locked", "suspended", "retired"].contains(failure.error) {
            timeline.invalidate()
            throw failure
        }
        successCount += 1
    }

    func save(_ text: String, for target: Topic, publish: Bool) async throws {
        try await exclusive {
            let submitted = Date()
            if publish {
                let draft = journal.drafts[target.id]
                try await review(text)
                guard journal.drafts[target.id] == draft else { throw Problem.changed }
            }
            let record = try change { try $0.save(text, for: target, at: submitted, publish: publish) }
            if tab == .world { timeline.select(target) }
            if let link = record.publication {
                try await sendPublic(record, link: link)
            }
        }
    }

    func publish(_ record: Record) async throws {
        try await exclusive {
            guard journal.records[record.topic.id] == record, record.publication == nil,
                  record.deliveries.isEmpty else { throw Problem.changed }
            try await review(record.text)
            guard journal.records[record.topic.id] == record else { throw Problem.changed }
            let link = Publication()
            try change { try $0.setPublication(link, for: record) }
            try await sendPublic(record, link: link)
        }
    }

    private func review(_ text: String) async throws {
        let line = try text.checkedCaption(forPublic: true)
        reviewing = true
        defer { reviewing = false }
        let verdict = try await moderator.review(line)
        try Task.checkCancellation()
        if case .block(let reason) = verdict { throw reason }
    }

    private func sendPublic(_ record: Record, link: Publication) async throws {
        do {
            let result: PublicStatus = try await api.send(.publish(record, ticket: link.ticket))
            guard result.state != .absent else { throw Problem.unknownPublication }
            try apply(result, to: record, link: link)
        } catch let failure as ServerFailure where ["content","invalid","future","length","limit","suspended","conflict","retired"].contains(failure.error) {
            try change { try $0.setPublication(nil, for: record) }
            throw failure
        } catch Problem.credential {
            try change { try $0.setPublication(nil, for: record) }
            throw Problem.credential
        } catch {
            timeline.invalidate()
            throw Problem.unknownPublication
        }
    }

    private func apply(_ status: PublicStatus, to record: Record, link: Publication) throws {
        guard let post = status.post, UUID(uuidString: post) != nil else { throw Problem.changed }
        var updated = link
        updated.state = status.state == .published ? .visible : .held
        updated.post = post
        try change { try $0.setPublication(updated, for: record) }
        if timeline.lockedTopics.contains(record.topic) { timeline.invalidate() }
        if tab == .world, updated.state == .visible { timeline.select(record.topic) }
    }

    func check(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.topic.id], current.id == record.id,
                  let link = current.publication else { throw Problem.changed }
            let result: PublicStatus = try await api.send(Command(action: .status, ticket: link.ticket))
            if result.state == .absent {
                if link.state == .pending { try await retract(ticket: link.ticket) }
                try change { try $0.setPublication(nil, for: current) }
                timeline.remove(ticket: link.ticket)
            } else {
                try apply(result, to: current, link: link)
            }
        }
    }

    private func retract(ticket: String) async throws {
        let receipt: Receipt = try await api.send(Command(action: .withdraw, ticket: ticket))
        guard receipt.ok else { throw Problem.changed }
        timeline.remove(ticket: ticket)
    }

    private func withdrawPublic(_ record: Record) async throws {
        guard var link = record.publication else { return }
        link.state = .removing
        try change { try $0.setPublication(link, for: record) }
        try await retract(ticket: link.ticket)
        try change { try $0.setPublication(nil, for: record) }
    }

    private func removeLegacy(_ record: Record) async throws {
        guard !record.deliveries.isEmpty else { return }
        let result: Receipt = try await api.send(Command(action: .forget, entry: record.id), legacy: true)
        guard result.ok else { throw Problem.changed }
        try change { $0.records[record.topic.id]?.deliveries.removeAll() }
    }

    func makePrivate(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.topic.id], current.id == record.id else { throw Problem.changed }
            try await withdrawPublic(current)
            try await removeLegacy(current)
        }
    }

    func delete(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.topic.id], current.id == record.id else { throw Problem.changed }
            try await withdrawPublic(current)
            try await removeLegacy(current)
            try change { try $0.delete(current) }
        }
    }

    func showWorld(_ target: Topic?) {
        timeline.select(target)
        tab = .world
    }

    func loadWorld(more: Bool = false, force: Bool = false) async {
        await timeline.load(api, journal: journal, more: more, force: force)
    }

    func withdraw(_ post: WorldPost) async throws {
        guard let ticket = post.ticket else { throw Problem.changed }
        try await exclusive {
            if let topic = post.topic, let record = journal.records[topic.id], record.publication?.ticket == ticket {
                try await withdrawPublic(record)
            } else {
                try await retract(ticket: ticket)
            }
        }
    }

    func laugh(_ post: WorldPost) async throws {
        guard !post.mine, !post.reacted, post.visible(in: journal), let target = post.topic else { throw Problem.changed }
        try await exclusive {
            try change { $0.worldActivity = true }
            let receipt: Receipt = try await api.send(Command(action: .laugh, post: post.id))
            guard receipt.ok, let count = receipt.laughs else { throw Problem.changed }
            timeline.reacted(post.id, count: count)
            note { $0.laughed.insert(target.id) }
        }
    }

    func report(_ post: WorldPost, reason: Report) async throws {
        guard !post.mine, post.visible(in: journal) else { throw Problem.changed }
        try await exclusive {
            try change { $0.worldActivity = true }
            let receipt: Receipt = try await api.send(Command(action: .report, post: post.id, reason: reason))
            guard receipt.ok else { throw Problem.changed }
            timeline.remove(id: post.id)
            note { $0.hidden.insert(post.id) }
        }
    }

    func share(_ record: Record) {
        guard journal.records[record.topic.id]?.id == record.id else { return }
        do { page = .share(try SocialPost(record)) }
        catch { message = error.localizedDescription }
    }

    enum Erasure: String, Identifiable {
        case world, legacy, all
        var id: String { rawValue }
    }

    func erase(_ mode: Erasure) async throws {
        try await exclusive {
            let legacy = await api.hasIdentity(legacy: true)
            let online = await api.hasIdentity()
            if mode != .legacy && (journal.usesWorld || online) {
                let receipt: Receipt = try await api.send(Command(action: .erase))
                guard receipt.ok else { throw Problem.changed }
                timeline.invalidate()
                try change { $0.clearWorld() }
                try await api.clearIdentity()
            }
            if mode != .world && (journal.hasLegacy || legacy) {
                try await api.clearLegacy()
                try change { $0.clearLegacy() }
                try await api.clearIdentity(legacy: true)
            }
            if mode == .all {
                try change { $0 = Journal() }
                tab = .today
            }
        }
    }
}
