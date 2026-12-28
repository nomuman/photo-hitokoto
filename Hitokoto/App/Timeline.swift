import Foundation
import Observation

@MainActor
@Observable
final class Timeline {
    private(set) var filter: Topic?
    private(set) var posts: [WorldPost] = []
    private(set) var lockedTopics: [Topic] = []
    private(set) var next: Int64?
    private(set) var loading = false
    private(set) var error: String?
    private(set) var refreshID = 0
    private var fetched: Date?
    private var request = 0

    func select(_ topic: Topic?) {
        guard topic != filter else { return }
        filter = topic
        invalidate()
    }

    func invalidate() {
        cancelRead()
        fetched = nil
        error = nil
        next = nil
        posts = []
        lockedTopics = []
        refreshID += 1
    }

    private func cancelRead() {
        request += 1
        loading = false
    }

    func remove(ticket: String) {
        cancelRead()
        posts.removeAll { $0.ticket == ticket }
    }

    func remove(id: String) {
        cancelRead()
        posts.removeAll { $0.id == id }
    }

    func reacted(_ id: String, count: Int) {
        cancelRead()
        if let i = posts.firstIndex(where: { $0.id == id }) {
            posts[i].reacted = true
            posts[i].laughs = count
        }
    }

    func canRead(in journal: Journal) -> Bool {
        if let filter { return journal.hasPublishedAnswer(for: filter) }
        return journal.records.values.contains(where: \.isPublished)
    }

    func load(_ api: WorldAPI, journal: Journal, more: Bool = false, force: Bool = false) async {
        guard canRead(in: journal), !loading, !more || next != nil else { return }
        if !more, !force, let fetched, Date().timeIntervalSince(fetched) < 60 { return }
        request += 1
        let version = request
        let cursor = more ? next : nil
        loading = true
        error = nil
        defer { if version == request { loading = false } }
        do {
            let page: WorldPage = try await api.send(.page(for: filter, before: cursor))
            guard !Task.isCancelled, version == request else { return }
            let restricted = page.locked ?? []
            guard page.items.count + restricted.count <= 20, page.next.map({ $0 > 0 && $0 < (cursor ?? .max) }) ?? true else {
                throw Problem.changed
            }
            var locked = more ? lockedTopics : []
            var prompts = Set(locked)
            for item in restricted {
                guard let topic = Topic(dayKey: item.day, slot: item.slot), filter == nil || topic == filter else {
                    throw Problem.changed
                }
                if prompts.insert(topic).inserted { locked.append(topic) }
            }
            var captions = more ? posts.filter { post in
                guard let topic = post.topic else { return false }
                return !prompts.contains(topic) && journal.hasPublishedAnswer(for: topic)
            } : []
            var seen = Set(captions.map(\.id))
            for post in page.items {
                guard let topic = post.topic, filter == nil || topic == filter,
                      post.message.count <= 40, !post.message.isEmpty, post.laughs >= 0 else { throw Problem.changed }
                if journal.hasPublishedAnswer(for: topic) && !prompts.contains(topic) {
                    if seen.insert(post.id).inserted { captions.append(post) }
                } else if prompts.insert(topic).inserted {
                    locked.append(topic)
                }
            }
            posts = captions
            lockedTopics = locked
            next = page.next
            fetched = Date()
        } catch {
            guard !Task.isCancelled, version == request else { return }
            if !more {
                posts = []
                lockedTopics = []
                next = nil
                fetched = nil
            }
            self.error = error.localizedDescription
        }
    }
}
