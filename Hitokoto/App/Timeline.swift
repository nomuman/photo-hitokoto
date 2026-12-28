import Foundation
import Observation

@MainActor
@Observable
final class Timeline {
    private(set) var filter: Topic?
    private(set) var posts: [WorldPost] = []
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

    func load(_ api: WorldAPI, more: Bool = false, force: Bool = false) async {
        guard !loading, !more || next != nil else { return }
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
            guard page.items.count <= 20, page.next.map({ $0 > 0 && $0 < (cursor ?? .max) }) ?? true,
                  page.items.allSatisfy({ post in
                      guard let topic = post.topic, filter == nil || topic == filter else { return false }
                      return post.message.count <= 40 && !post.message.isEmpty && post.laughs >= 0
                  }) else { throw Problem.changed }
            var seen = Set<String>()
            posts = ((more ? posts : []) + page.items).filter { seen.insert($0.id).inserted }
            next = page.next
            fetched = Date()
        } catch {
            guard !Task.isCancelled, version == request else { return }
            if !more {
                posts = []
                next = nil
                fetched = nil
            }
            self.error = error.localizedDescription
        }
    }
}
