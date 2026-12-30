import Foundation
import Observation

@MainActor
@Observable
final class Timeline: Hashable {
    nonisolated static func == (lhs: Timeline, rhs: Timeline) -> Bool { lhs === rhs }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    struct Location: Equatable {
        let photo: Topic?
        let shelf: Shelf
        let author: String?
        let readID: String?
    }

    var location: Location { Location(photo: filter, shelf: shelf, author: author, readID: alreadyRead) }
    private(set) var filter: Topic?
    private(set) var shelf: Shelf = .latest
    private(set) var author: String?
    private(set) var posts: [WorldPost] = []
    private(set) var weekly: [Topic] = []
    private(set) var lockedTopics: [Topic] = []
    private(set) var onlyOtherTopics = false
    private(set) var alreadyRead: String?
    private(set) var next: Int64?
    private(set) var loading = false
    private(set) var error: String?
    private(set) var refreshID = 0
    private var published = Set<Topic>()
    private var fetched: Date?
    private var request = 0
    @ObservationIgnored private var editsDuringLoad = [(inout [WorldPost]) -> Void]()

    func select(_ topic: Topic?, shelf: Shelf = .latest, author: String? = nil, after id: String? = nil,
                reset: Bool = false) {
        let category: Shelf = topic == nil ? shelf : .latest
        let readID = topic == nil ? nil : id
        guard reset || topic != filter || self.shelf != category || self.author != author || alreadyRead != readID else { return }
        alreadyRead = readID
        filter = topic
        self.shelf = category
        self.author = author
        invalidate()
    }

    func setPublications(_ topics: Set<Topic>) {
        guard topics != published else { return }
        published = topics
        invalidate()
    }

    func invalidate() {
        cancelRead()
        fetched = nil
        error = nil
        next = nil
        posts = []
        lockedTopics = []
        onlyOtherTopics = false
        weekly = []
        refreshID += 1
    }

    var hasLoadedPage: Bool { fetched != nil }

    func showsPublished(_ record: Record) -> Bool {
        record.isPublished && !lockedTopics.contains(record.topic)
    }

    func visibilityLabel(for record: Record) -> String {
        record.isPublished && !showsPublished(record) ? L("公開状態を確認") : record.visibility
    }

    private func cancelRead() {
        request += 1
        loading = false
        editsDuringLoad.removeAll()
    }

    func restrictReading(of topics: Set<Topic>) {
        guard !topics.isEmpty, filter.map(topics.contains) ?? true else { return }
        if loading {
            cancelRead()
            refreshID += 1
        }
        let affected = Set(posts.compactMap(\.topic)).union([filter].compactMap { $0 }).intersection(topics)
        guard !affected.isEmpty else { return }
        posts.removeAll { $0.topic.map(affected.contains) ?? true }
        if shelf == .picks || shelf == .latest {
            lockedTopics += affected.subtracting(lockedTopics).sorted { $0.number > $1.number }
        }
    }

    private func edit(_ update: @escaping (inout [WorldPost]) -> Void) {
        update(&posts)
        if loading { editsDuringLoad.append(update) }
    }

    func remove(ticket: String) {
        edit { $0.removeAll { $0.ticket == ticket } }
    }

    func removeFlag(ticket: String) {
        edit { items in
            if let index = items.firstIndex(where: { $0.ticket == ticket }) {
                items[index].country = nil
            }
        }
    }

    func remove(id: String) {
        edit { $0.removeAll { $0.id == id } }
    }

    func reacted(_ id: String, count: Int) {
        edit { items in
            if let i = items.firstIndex(where: { $0.id == id }) {
                items[i].reacted = true
                items[i].laughs = max(items[i].laughs, count)
            }
        }
    }

    func canRead(in journal: Journal) -> Bool {
        if let filter { return journal.hasPublishedAnswer(for: filter) }
        return !journal.publishedTopics.isEmpty
    }

    func load(_ api: WorldAPI, more: Bool = false, force: Bool = false,
              onRestricted: (Set<Topic>) -> Void = { _ in }) async {
        guard !published.isEmpty, filter.map(published.contains) ?? true,
              !loading, !more || next != nil else { return }
        if !more, !force, let fetched, Date().timeIntervalSince(fetched) < 60 { return }
        request += 1
        let version = request
        let cursor = more ? next : nil
        loading = true
        error = nil
        defer {
            if version == request {
                loading = false
                editsDuringLoad.removeAll()
                if Task.isCancelled && !more && fetched == nil { refreshID += 1 }
            }
        }
        do {
            let page: WorldPage = try await api.send(.page(for: filter, before: cursor, shelf: shelf, author: author))
            guard !Task.isCancelled, version == request else { return }
            guard page.items.count + page.locked.count <= 20, page.next.map({ $0 > 0 && $0 < (cursor ?? .max) }) ?? true,
                  page.items.allSatisfy({ post in
                      guard let topic = post.topic, filter == nil || topic == filter else { return false }
                      guard topic.release <= Date(), post.message.count <= CaptionLimit.characters,
                            !post.message.isEmpty, post.laughs >= 0 else { return false }
                      switch shelf {
                      case .liked: return post.reacted && !post.mine
                      case .responses: return post.mine && post.laughs > 0
                      case .portfolio:
                          return post.featured == true && (author.map { $0 == post.author } ?? post.mine)
                      default: return true
                      }
                  }) else { throw Problem.changed }
            let highlights = page.weekly ?? []
            guard highlights.count <= 3,
                  highlights.allSatisfy({ shelf == .picks && $0.count > 0 && ($0.topic?.release ?? .distantFuture) <= Date() })
            else { throw Problem.changed }
            weekly = highlights.compactMap { $0.topic }
            var locked = more ? lockedTopics : []
            var prompts = Set(locked)
            var forbidden = Set<Topic>()
            let showPrompts = shelf == .latest || shelf == .picks
            for item in page.locked {
                guard let topic = Topic(dayKey: item.day, slot: item.slot),
                      topic.release <= Date(), filter == nil || topic == filter else { throw Problem.changed }
                forbidden.insert(topic)
                if showPrompts && prompts.insert(topic).inserted { locked.append(topic) }
            }
            var captions = more ? posts.filter { post in
                guard let topic = post.topic else { return false }
                return published.contains(topic) && !forbidden.contains(topic)
            } : []
            var seen = Set(captions.map(\.id))
            for post in page.items {
                guard let topic = post.topic else { throw Problem.changed }
                if published.contains(topic) && !prompts.contains(topic) && !forbidden.contains(topic) {
                    if seen.insert(post.id).inserted { captions.append(post) }
                } else if showPrompts && prompts.insert(topic).inserted {
                    locked.append(topic)
                }
            }
            for edit in editsDuringLoad { edit(&captions) }
            let restricted = forbidden.intersection(published)
            if !restricted.isEmpty { onRestricted(restricted) }
            posts = captions
            lockedTopics = locked
            onlyOtherTopics = captions.isEmpty && (!page.items.isEmpty || !locked.isEmpty)
            next = page.next
            fetched = Date()
        } catch {
            guard !Task.isCancelled, version == request else { return }
            let denied = (error as? ServerFailure)?.deniesReading == true
            if denied { onRestricted(published) }
            if !more || denied {
                posts = []
                lockedTopics = []
                onlyOtherTopics = false
                weekly = []
                next = nil
                fetched = nil
            }
            self.error = error.localizedDescription
        }
    }
}
