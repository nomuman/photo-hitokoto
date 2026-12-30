import SwiftUI

enum Screen: Hashable {
    case today, world, history
}

enum Page: Identifiable {
    case settings
    case compose(Topic)
    case visibility(String)
    case photo(Topic)
    case weekly, showcase
    case share(SocialPost)

    var id: String {
        switch self {
        case .settings: "settings"
        case .compose(let topic): "compose" + topic.id
        case .visibility(let id): "visibility" + id
        case .photo(let topic): "photo" + topic.id
        case .weekly: "weekly"
        case .showcase: "showcase"
        case .share(let post): "share" + post.id
        }
    }
}

enum Incoming {
    case notice(Topic), prompt(Topic)
}

@MainActor
@Observable
final class Notebook {
    let file: JournalFile
    let api: WorldAPI
    private let moderator: CaptionModerator
    let timeline = Timeline()
    let feedback = Timeline()
    private var readerPath = [Timeline.Location]()
    var canReturnToReading: Bool { !readerPath.isEmpty }
    private(set) var journal = Journal()
    private(set) var readError = false
    private(set) var current = Date()
    private(set) var working = false
    private(set) var reviewing = false
    var tab = Screen.today
    var topic = Topic.latest(at: Date()) ?? Topic(day: 0, slot: .morning)
    var page: Page?
    var isWriting: Bool {
        if case .compose = page { return true }
        return false
    }
    var queued: Incoming?
    var message: String?
    private(set) var successCount = 0
    private(set) var reactionCount = 0

    init(file: JournalFile = JournalFile(), api: WorldAPI = WorldAPI(), moderator: CaptionModerator = .onDevice) {
        self.file = file
        self.api = api
        self.moderator = moderator
        load()
        feedback.select(nil, shelf: .responses)
        timeline.select(nil, shelf: .picks)
        if !readError && journal.startsWithReader { tab = .world }
    }

    func load() {
        do {
            applyJournal(try file.load())
            readError = false
        } catch {
            readError = true
        }
    }

    private func applyJournal(_ next: Journal) {
        if journal.records != next.records {
            let allowed = Set(next.records.values.lazy.filter(\.isPublished).map(\.topic))
            timeline.setPublications(allowed)
            feedback.setPublications(allowed)
        }
        journal = next
    }

    @discardableResult
    func change<T>(_ transform: (inout Journal) throws -> T) throws -> T {
        guard !readError else { throw Problem.read }
        var next = journal
        let result = try transform(&next)
        if journal != next {
            try file.write(next)
            applyJournal(next)
        }
        return result
    }

    func note(_ transform: (inout Journal) -> Void) {
        do { try change(transform) }
        catch { message = error.localizedDescription }
    }

    func appeared(_ topic: Topic, at date: Date = Date()) {
        if !readError, journal.opened[topic.id] == nil, !journal.records.values.contains(where: { $0.topic == topic }) {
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
        case .notice(let target), .prompt(let target):
            guard target.release <= current else { message = Problem.future.localizedDescription; return }
            if case .notice = event { note { $0.notificationOpens.insert(target.id) } }
            tab = .today
            topic = target
            appeared(target)
        }
    }

    func resumeEvent() {
        if let queued, page == nil, !working, !readError { receive(queued) }
    }

    private func exclusive(reacting: Bool = false, _ perform: () async throws -> Void) async throws {
        guard !working, !readError else { throw readError ? Problem.read : .busy }
        working = true
        defer { working = false }
        do { try await perform() }
        catch let failure as ServerFailure where ["locked", "suspended", "retired"].contains(failure.error) {
            timeline.invalidate()
            feedback.invalidate()
            throw failure
        }
        if reacting { reactionCount += 1 }
        else { successCount += 1 }
    }

    func save(_ text: String, for target: Topic, publish: Bool, showFlag: Bool = false,
              id: String = UUID().uuidString.lowercased()) async throws {
        try await exclusive {
            let submitted = Date()
            if publish {
                let draft = journal.drafts[target.id]
                try await review(text)
                guard journal.drafts[target.id] == draft else { throw Problem.changed }
            }
            let record = try change { try $0.save(text, for: target, at: submitted, publish: publish, id: id) }
            if tab == .world, timeline.filter != target { showWorld(target) }
            if let link = record.publication {
                try await sendPublic(record, link: link, showFlag: showFlag)
            }
        }
    }

    func publish(_ record: Record, showFlag: Bool = false) async throws {
        try await exclusive {
            guard journal.records[record.id] == record, record.publication == nil,
                  record.deliveries.isEmpty else { throw Problem.changed }
            try await review(record.text)
            guard journal.records[record.id] == record else { throw Problem.changed }
            let link = Publication()
            try change { try $0.setPublication(link, for: record) }
            try await sendPublic(record, link: link, showFlag: showFlag)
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

    private func sendPublic(_ record: Record, link: Publication, showFlag: Bool) async throws {
        do {
            let result: PublicStatus = try await api.send(.publish(record, ticket: link.ticket, showFlag: showFlag))
            guard result.state != .absent else { throw Problem.unknownPublication }
            try apply(result, to: record, link: link)
        } catch let failure as ServerFailure where ["content","invalid","future","length","limit","suspended","conflict","retired","unsupported","store","storeRequired","storeMismatch"].contains(failure.error) {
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
        if tab == .world, updated.state == .visible, timeline.filter != record.topic {
            showWorld(record.topic)
        }
        timeline.invalidate()
        feedback.invalidate()
    }

    func check(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.id], current.topic == record.topic,
                  let link = current.publication else { throw Problem.changed }
            let result: PublicStatus = try await api.send(Command(action: .status, ticket: link.ticket))
            if result.state == .absent {
                if link.state == .pending { try await retract(ticket: link.ticket) }
                try change { try $0.setPublication(nil, for: current) }
                timeline.remove(ticket: link.ticket)
                feedback.remove(ticket: link.ticket)
            } else {
                try apply(result, to: current, link: link)
            }
        }
    }

    private func retract(ticket: String) async throws {
        let receipt: Receipt = try await api.send(Command(action: .withdraw, ticket: ticket))
        guard receipt.ok else { throw Problem.changed }
        timeline.remove(ticket: ticket)
        feedback.remove(ticket: ticket)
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
        try change { $0.records[record.id]?.deliveries.removeAll() }
    }

    func makePrivate(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.id], current.topic == record.topic else { throw Problem.changed }
            try await withdrawPublic(current)
            try await removeLegacy(current)
        }
    }

    func delete(_ record: Record) async throws {
        try await exclusive {
            guard let current = journal.records[record.id], current.topic == record.topic else { throw Problem.changed }
            try await withdrawPublic(current)
            try await removeLegacy(current)
            try change { try $0.delete(current) }
        }
    }

    private func rememberReader(continuing: Bool) {
        guard tab == .world, continuing else { readerPath = []; return }
        if let earlier = readerPath.firstIndex(of: timeline.location) {
            readerPath.removeSubrange(earlier...)
        }
        readerPath.append(timeline.location)
    }

    func returnToReading() {
        guard let back = readerPath.popLast() else { return }
        timeline.select(back.photo, shelf: back.shelf, author: back.author, after: back.readID)
        tab = .world
    }

    func showShelf(_ shelf: Shelf, author: String? = nil) {
        rememberReader(continuing: shelf == .portfolio)
        timeline.select(nil, shelf: shelf, author: author)
        tab = .world
    }

    func compose(_ target: Topic) {
        guard page == nil, !working, target.release <= Date() else { return }
        if tab == .world { topic = target }
        note { $0.open(target, at: Date()) }
        page = .compose(target)
    }

    var unreadLaughs: Set<Topic> {
        Set(feedback.posts.compactMap { post in
            guard post.laughs > 0, let topic = post.topic,
                  let record = journal.record(for: post), record.isPublished,
                  record.publication?.post == post.id,
                  journal.seenLaughs?.contains(post.id) != true else { return nil }
            return topic
        })
    }

    func markSeen(_ post: WorldPost) {
        guard post.mine, post.laughs > 0, journal.seenLaughs?.contains(post.id) != true else { return }
        note { $0.seenLaughs = ($0.seenLaughs ?? []).union([post.id]) }
    }

    func saveShowcase(works: Set<String>, pen: String) async throws {
        try await exclusive {
            let published = Set(journal.published.compactMap { $0.publication?.post })
            guard works.count <= 3, works.isSubset(of: published) else { throw Problem.changed }
            let name = works.isEmpty || pen.clean.isEmpty ? nil : try pen.checkedCaption(forPublic: true)
            guard (name?.count ?? 0) <= 16, (name?.utf16.count ?? 0) <= 256 else { throw Problem.invalid }
            let receipt: Receipt = try await api.send(Command(action: .showcase, pen: name, works: works.sorted()))
            guard receipt.ok else { throw Problem.changed }
            timeline.invalidate()
            feedback.invalidate()
        }
    }

    func weeklyChoices() async throws -> WeeklyBallot {
        let ballot: WeeklyBallot = try await api.send(Command(action: .week))
        try ballot.validate()
        return ballot
    }

    func choose(_ topic: Topic) async throws -> WeeklyBallot {
        var result: WeeklyBallot?
        try await exclusive {
            guard topic.release > Date() else { throw ServerFailure(error: "closed") }
            try change { $0.worldActivity = true }
            let ballot: WeeklyBallot = try await api.send(Command(action: .choose, day: topic.dayKey, slot: topic.slot))
            try ballot.validate()
            guard ballot.selected == topic else { throw Problem.changed }
            result = ballot
            try change { $0.weeklyTopic = topic }
        }
        guard let result else { throw Problem.changed }
        return result
    }

    func showWorld(_ target: Topic?, after post: WorldPost? = nil) {
        rememberReader(continuing: target != nil)
        timeline.select(target, after: post?.id)
        tab = .world
    }

    func loadWorld(more: Bool = false, force: Bool = false) async {
        await timeline.load(api, more: more, force: force)
    }

    func withdraw(_ post: WorldPost) async throws {
        guard let ticket = post.ticket else { throw Problem.changed }
        try await exclusive {
            if let record = journal.record(for: post) {
                try await withdrawPublic(record)
            } else {
                try await retract(ticket: ticket)
            }
        }
    }

    func removeFlag(_ post: WorldPost) async throws {
        guard let ticket = post.ticket, post.flag != nil else { throw Problem.changed }
        try await exclusive {
            let receipt: Receipt = try await api.send(Command(action: .removeFlag, ticket: ticket))
            guard receipt.ok else { throw Problem.changed }
            timeline.removeFlag(ticket: ticket)
            feedback.removeFlag(ticket: ticket)
        }
    }

    func toggleExampleReaction(_ example: CaptionExample) {
        do {
            let added = try change { book in
                var favorites = book.favoriteExamples ?? []
                let added = favorites.insert(example.key).inserted
                if !added { favorites.remove(example.key) }
                book.favoriteExamples = favorites
                return added
            }
            if added { reactionCount += 1 }
        } catch { message = error.localizedDescription }
    }

    func laugh(_ post: WorldPost) async throws {
        guard !post.mine, !post.reacted, post.visible(in: journal), let target = post.topic else { throw Problem.changed }
        try await exclusive(reacting: true) {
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
        guard journal.records[record.id]?.topic == record.topic else { return }
        prepareShare {
            let post = try await SocialPost(record)
            guard self.journal.records[record.id]?.text == record.text else { throw Problem.changed }
            return post
        }
    }

    func prepareShare(present: ((SocialPost) -> Void)? = nil,
                      _ prepare: @escaping @MainActor () async throws -> SocialPost) {
        guard !working else { return }
        let originalPage = page?.id
        working = true
        Task {
            defer { working = false }
            do {
                let post = try await prepare()
                guard originalPage == page?.id else { return }
                if let present { present(post) } else { page = .share(post) }
            } catch { message = error.localizedDescription }
        }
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
                readerPath = []
                timeline.select(nil)
                timeline.invalidate()
                feedback.invalidate()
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
