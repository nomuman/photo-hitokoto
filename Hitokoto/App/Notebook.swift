import SwiftUI

enum Screen: Hashable {
    case today, world, history
}

enum Page: Identifiable {
    case settings
    case compose(Topic)
    case visibility(String)
    case weekly, showcase
    case share(SocialPost)

    var id: String {
        switch self {
        case .settings: "settings"
        case .compose(let topic): "compose" + topic.id
        case .visibility(let id): "visibility" + id
        case .weekly: "weekly"
        case .showcase: "showcase"
        case .share(let post): "share" + post.id
        }
    }
}

struct PhotoPresentation: Identifiable {
    let topic: Topic
    let source: Namespace.ID
    var id: String { topic.id }
}

enum ShareSource: Equatable {
    case record(String)
    case example(String)
    case prompt(Topic)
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
    let rootTimeline = Timeline()
    let feedback = Timeline()
    var readerPath = [Timeline]() {
        didSet { if readerPath != oldValue { cancelShare() } }
    }
    var timeline: Timeline { readerPath.last ?? rootTimeline }
    private var timelines: [Timeline] { [rootTimeline] + readerPath }
    var canReturnToReading: Bool { !readerPath.isEmpty }
    private(set) var journal = Journal()
    @ObservationIgnored private var revision: JournalFile.Revision?
    private(set) var readError = false
    private(set) var opening = false
    private(set) var newPrompt: Topic?
    private(set) var resetID = 0
    private(set) var current = Date()
    private(set) var working = false
    private(set) var reviewing = false
    private(set) var pendingLaughs = Set<String>()
    private(set) var preparingShare: ShareSource?
    @ObservationIgnored private var shareTask: Task<Void, Never>?
    var tab = Screen.today {
        didSet { if tab != oldValue { cancelShare() } }
    }
    var topic = Topic.latest(at: Date()) ?? Topic(day: 0, slot: .morning) {
        didSet {
            if topic != oldValue { cancelShare() }
            if topic == newPrompt { newPrompt = nil }
        }
    }
    var page: Page? {
        didSet { if page?.id != oldValue?.id { cancelShare() } }
    }
    var preview: PhotoPresentation? {
        didSet { if preview?.source != oldValue?.source { cancelShare() } }
    }
    var isWriting: Bool {
        if case .compose = page { return true }
        return false
    }
    var queued: Incoming?
    struct Confirmation: Identifiable {
        let id = UUID()
        let text: String
    }

    var message: String?
    var confirmation: Confirmation?

    func confirm(_ text: String) {
        confirmation = Confirmation(text: text)
    }
    private(set) var successCount = 0
    private(set) var reactionCount = 0

    init(file: JournalFile = JournalFile(), api: WorldAPI = WorldAPI(),
         moderator: CaptionModerator = .onDevice, deferred: Bool = false) {
        self.file = file
        self.api = api
        self.moderator = moderator
        opening = deferred
        if !deferred { load() }
        feedback.select(nil, shelf: .responses)
        timeline.select(nil, shelf: .picks)
        if !readError && journal.startsWithReader { tab = .world }
    }

    func finishOpening() async {
        guard opening else { return }
        let result = await Task.detached(priority: .userInitiated) { [file] in
            Result {
                let saved = try file.read()
                _ = saved.journal.publishedTopics
                return saved
            }
        }.value
        guard opening else { return }
        switch result {
        case .success(let saved):
            readError = false
            applyJournal(saved.journal, revision: saved.revision)
            if saved.journal.startsWithReader { tab = .world }
        case .failure:
            readError = true
        }
        opening = false
        resumeEvent()
    }

    func retryOpening() async {
        guard readError, !opening else { return }
        opening = true
        await finishOpening()
    }

    private func load() {
        do {
            let saved = try file.read()
            applyJournal(saved.journal, revision: saved.revision)
            readError = false
        } catch {
            readError = true
        }
    }

    func saveDraft(_ text: String, for topic: Topic) throws {
        guard !opening, !readError else { throw Problem.read }
        let value = text.isEmpty ? nil : text
        guard journal.drafts[topic.id] != value else { return }
        if let revision, revision.editing == nil || revision.editing == topic, let value {
            try file.writeDraft(value, for: topic, revision: revision)
            self.revision?.editing = topic
            journal.drafts[topic.id] = value
        } else {
            try change { $0.drafts[topic.id] = value }
        }
    }

    func finishDraft() throws {
        guard !opening, !readError else { throw Problem.read }
        guard revision?.editing != nil else { return }
        revision = try file.write(journal)
    }

    private func applyJournal(_ next: Journal, revision: JournalFile.Revision?) {
        self.revision = revision
        if journal.records != next.records {
            let allowed = next.publishedTopics
            timelines.forEach { $0.setPublications(allowed) }
            feedback.setPublications(allowed)
        }
        journal = next
    }

    @discardableResult
    func change<T>(_ transform: (inout Journal) throws -> T) throws -> T {
        guard !opening, !readError else { throw Problem.read }
        var next = journal
        let result = try transform(&next)
        if journal != next {
            let revision = try file.write(next)
            applyJournal(next, revision: revision)
        }
        return result
    }

    func note(_ result: String? = nil, _ transform: (inout Journal) -> Void) {
        do {
            try change(transform)
            if let result { confirm(result) }
        }
        catch { message = error.localizedDescription }
    }

    func appeared(_ topic: Topic, at date: Date = Date()) {
        if !readError, journal.opened[topic.id] == nil, journal.answers(for: topic).isEmpty {
            note { $0.open(topic, at: date) }
        }
    }

    func tick(_ date: Date = Date()) {
        let was = Topic.latest(at: current)
        let now = Topic.latest(at: date)
        current = date
        if let newPrompt, newPrompt.release > date { self.newPrompt = nil }
        guard let now, was != now else { return }
        if was == nil || topic.release > date {
            topic = now
        } else if topic != now {
            newPrompt = now
        }
    }

    func receive(_ event: Incoming) {
        guard page == nil, preview == nil, !working, !opening, !readError else { queued = event; return }
        queued = nil
        tick()
        switch event {
        case .notice(let target), .prompt(let target):
            guard target.release <= current else { message = Problem.future.localizedDescription; return }
            if case .notice = event { note { $0.notificationOpens.insert(target.id) } }
            topic = target
            tab = .today
            appeared(target)
        }
    }

    func resumeEvent() {
        if let queued, page == nil, preview == nil, !working, !opening, !readError { receive(queued) }
    }

    private func exclusive(_ perform: () async throws -> Void) async throws {
        guard !working, !readError else { throw readError ? Problem.read : .busy }
        working = true
        defer { working = false }
        do { try await perform() }
        catch let failure as ServerFailure where failure.deniesReading {
            timelines.forEach { $0.invalidate() }
            feedback.invalidate()
            throw failure
        }
        successCount += 1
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
            timelines.forEach { $0.invalidate() }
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
        timelines.forEach { $0.invalidate() }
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
                timelines.forEach { $0.remove(ticket: link.ticket) }
                feedback.remove(ticket: link.ticket)
            } else {
                try apply(result, to: current, link: link)
            }
        }
    }

    private func retract(ticket: String) async throws {
        let receipt: Receipt = try await api.send(Command(action: .withdraw, ticket: ticket))
        guard receipt.ok else { throw Problem.changed }
        timelines.forEach { $0.remove(ticket: ticket) }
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
            confirm(L("ひとことを削除しました"))
        }
    }

    private func navigate(to photo: Topic?, shelf: Shelf, author: String? = nil, after id: String? = nil) {
        cancelShare()
        if tab == .world, photo != nil || shelf == .portfolio {
            let destination = Timeline.Location(photo: photo, shelf: shelf, author: author, readID: id)
            if let index = timelines.firstIndex(where: { $0.location == destination }) {
                readerPath.removeSubrange(index...)
            } else {
                let detail = Timeline()
                detail.setPublications(journal.publishedTopics)
                detail.select(photo, shelf: shelf, author: author, after: id)
                readerPath.append(detail)
            }
        } else {
            rootTimeline.select(photo, shelf: shelf, author: author, after: id, reset: !readerPath.isEmpty)
            readerPath.removeAll()
        }
        tab = .world
    }

    func returnToReading() {
        guard readerPath.popLast() != nil else { return }
        tab = .world
    }

    func showShelf(_ shelf: Shelf, author: String? = nil) {
        navigate(to: nil, shelf: shelf, author: author)
    }

    func compose(_ target: Topic) {
        guard page == nil, preview == nil, !working, target.release <= Date() else { return }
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
            timelines.forEach { $0.invalidate() }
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
        navigate(to: target, shelf: .latest, after: post?.id)
    }

    func loadWorld(_ page: Timeline? = nil, more: Bool = false, force: Bool = false) async {
        let source = page ?? timeline
        await source.load(api, more: more, force: force) { restricted in
            for other in timelines + [feedback] where other !== source {
                other.restrictReading(of: restricted)
            }
        }
    }

    func withdraw(_ post: WorldPost) async throws {
        guard let ticket = post.ticket else { throw Problem.changed }
        try await exclusive {
            if let record = journal.record(for: post) {
                try await withdrawPublic(record)
            } else {
                try await retract(ticket: ticket)
            }
            confirm(L("公開を取り消しました"))
        }
    }

    func removeFlag(_ post: WorldPost) async throws {
        guard let ticket = post.ticket, post.flag != nil else { throw Problem.changed }
        try await exclusive {
            let receipt: Receipt = try await api.send(Command(action: .removeFlag, ticket: ticket))
            guard receipt.ok else { throw Problem.changed }
            timelines.forEach { $0.removeFlag(ticket: ticket) }
            feedback.removeFlag(ticket: ticket)
            confirm(L("国旗を外しました"))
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

    private func sendPostAction(_ command: Command) async throws -> Receipt {
        do {
            return try await api.send(command)
        } catch let failure as ServerFailure where failure.error == "gone" {
            if let id = command.post {
                timelines.forEach { $0.remove(id: id) }
                confirm(failure.localizedDescription)
            }
            throw failure
        }
    }

    func laugh(_ post: WorldPost) async throws {
        guard !post.mine, !post.reacted, post.visible(in: journal), let target = post.topic,
              !timelines.contains(where: { $0.posts.contains { $0.id == post.id && $0.reacted } })
        else { throw Problem.changed }
        guard !working, !readError, pendingLaughs.insert(post.id).inserted else { throw Problem.busy }
        defer { pendingLaughs.remove(post.id) }
        do {
            try change { $0.worldActivity = true }
            let receipt = try await sendPostAction(Command(action: .laugh, post: post.id))
            guard receipt.ok, let count = receipt.laughs, count >= 0 else { throw Problem.changed }
            timelines.forEach { $0.reacted(post.id, count: count) }
            if post.visible(in: journal) {
                note { $0.laughed.insert(target.id) }
                reactionCount += 1
            }
        } catch let failure as ServerFailure where failure.deniesReading {
            timelines.forEach { $0.invalidate() }
            feedback.invalidate()
            throw failure
        }
    }

    func report(_ post: WorldPost, reason: Report) async throws {
        guard !post.mine, post.visible(in: journal) else { throw Problem.changed }
        try await exclusive {
            try change { $0.worldActivity = true }
            let receipt = try await sendPostAction(Command(action: .report, post: post.id, reason: reason))
            guard receipt.ok else { throw Problem.changed }
            timelines.forEach { $0.remove(id: post.id) }
            note(L("通報して投稿を隠しました")) { $0.hidden.insert(post.id) }
        }
    }

    func share(_ record: Record) {
        guard journal.records[record.id]?.topic == record.topic else { return }
        prepareShare(.record(record.id)) {
            let post = try await SocialPost(record)
            guard self.journal.records[record.id]?.text == record.text else { throw Problem.changed }
            return post
        }
    }

    func cancelShare() {
        shareTask?.cancel()
        shareTask = nil
        preparingShare = nil
    }

    func prepareShare(_ source: ShareSource, present: ((SocialPost) -> Void)? = nil,
                      onFailure: ((String) -> Void)? = nil, _ prepare: @escaping @MainActor () async throws -> SocialPost) {
        guard !working, preparingShare == nil else { return }
        preparingShare = source
        shareTask = Task {
            defer {
                if !Task.isCancelled {
                    shareTask = nil
                    preparingShare = nil
                }
            }
            do {
                let post = try await prepare()
                guard !Task.isCancelled else { return }
                if let present { present(post) } else { page = .share(post) }
            } catch {
                guard !Task.isCancelled else { return }
                if let onFailure { onFailure(error.localizedDescription) } else { message = error.localizedDescription }
            }
        }
    }

    enum Erasure: String, Identifiable {
        case world, legacy, all
        var id: String { rawValue }
    }

    func erase(_ mode: Erasure) async throws {
        guard pendingLaughs.isEmpty else { throw Problem.busy }
        cancelShare()
        try await exclusive {
            let legacy = await api.hasIdentity(legacy: true)
            let online = await api.hasIdentity()
            if mode != .legacy && (journal.usesWorld || online) {
                let receipt: Receipt = try await api.send(Command(action: .erase))
                guard receipt.ok else { throw Problem.changed }
                readerPath = []
                timeline.select(nil)
                timelines.forEach { $0.invalidate() }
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
                readerPath = []
                rootTimeline.select(nil, shelf: .picks)
                newPrompt = nil
                topic = Topic.latest(at: current) ?? Topic(day: 0, slot: .morning)
                tab = .today
                resetID += 1
                try file.removeDraft()
            }
        }
    }
}
