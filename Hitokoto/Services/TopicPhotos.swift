import Foundation
import UIKit

struct TopicPhoto: Sendable {
    let picture: Picture
    let image: UIImage

    func description(for topic: Topic) -> String {
        topic.photoYear == 1 ? L(picture.alt) : picture.alt
    }
}

struct PhotoClient: Sendable {
    static let origin = URL(string: "https://photo-hitokoto-images.nomuman625.workers.dev")!
    static var privacyURL: URL { page("privacy.html") }
    static var supportURL: URL { page("support.html") }

    private static func page(_ name: String) -> URL {
        let url = origin.appending(path: name)
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.fragment = Bundle.main.preferredLocalizations.first ?? "en"
        return parts?.url ?? url
    }
    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    static let service = URL(string: "http://127.0.0.1:8798")!
    #else
    static let service = origin
    #endif

    typealias Fetch = @Sendable (_ path: String, _ mime: String, _ maximum: Int) async throws -> Data
    let fetch: Fetch

    init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        configuration.httpMaximumConnectionsPerHost = 4
        let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        fetch = { path, mime, maximum in
            let url = Self.service.appending(path: "topics/v1/" + path)
            var request = URLRequest(url: url)
            request.setValue(mime, forHTTPHeaderField: "Accept")
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            let (stream, response) = try await session.bytes(for: request)
            defer { stream.task.cancel() }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url == url, http.mimeType == mime, http.expectedContentLength <= maximum
            else { throw Problem.changed }
            var data = Data()
            data.reserveCapacity(maximum)
            for try await byte in stream {
                guard data.count < maximum else { throw Problem.changed }
                data.append(byte)
            }
            return data
        }
    }
}

actor TopicPhotos {
    static let shared = TopicPhotos()
    private let folder: URL
    private let fetch: PhotoClient.Fetch
    private var catalogs: [Int: [Picture]] = [:]
    private var yearLoads: [Int: Task<[Picture], Error>] = [:]
    private var loads: [String: Task<TopicPhoto, Error>] = [:]

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "TopicPhotos-v1"),
         fetch: @escaping PhotoClient.Fetch = PhotoClient().fetch) {
        self.folder = folder
        self.fetch = fetch
    }

    func photo(for topic: Topic) async throws -> TopicPhoto {
        try Task.checkCancellation()
        if let pending = loads[topic.id] { return try await pending.value }
        let pending = Task {
            let picture = try await picture(for: topic)
            try Task.checkCancellation()
            if let local = stored(picture) { return local }
            let bytes = try await fetch("\(topic.photoYear)/\(picture.file).webp", "image/webp", picture.bytes)
            try Task.checkCancellation()
            guard let result = decode(bytes, picture) else { throw Problem.changed }
            try persist(bytes, as: picture.sha256 + ".webp")
            return result
        }
        loads[topic.id] = pending
        defer { loads[topic.id] = nil }
        return try await pending.value
    }

    func cached(_ topic: Topic) -> TopicPhoto? {
        guard let picture = topic.firstYearPicture ?? localCatalog(topic.photoYear)?[topic.photoIndex] else { return nil }
        return stored(picture)
    }

    private func picture(for topic: Topic) async throws -> Picture {
        let year = topic.photoYear
        guard (1...1001).contains(year), topic.day >= 0 else { throw Problem.invalid }
        if let picture = topic.firstYearPicture { return picture }
        guard year != 1 else { throw Problem.changed }
        if let local = localCatalog(year) { return local[topic.photoIndex] }
        if let pending = yearLoads[year] { return try await pending.value[topic.photoIndex] }
        let pending = Task {
            let name = "year-\(year).json"
            let data = try await fetch(name, "application/json", Picture.maxCatalogBytes)
            try Task.checkCancellation()
            let items = try Picture.catalog(data, year: year)
            try persist(data, as: name)
            catalogs[year] = items
            return items
        }
        yearLoads[year] = pending
        defer { yearLoads[year] = nil }
        return try await pending.value[topic.photoIndex]
    }

    private func localCatalog(_ year: Int) -> [Picture]? {
        guard year > 1 else { return nil }
        if let items = catalogs[year] { return items }
        guard let data = read("year-\(year).json", limit: Picture.maxCatalogBytes),
              let items = try? Picture.catalog(data, year: year) else { return nil }
        catalogs[year] = items
        return items
    }

    private func read(_ name: String, limit: Int) -> Data? {
        guard let file = try? FileHandle(forReadingFrom: folder.appending(path: name)) else { return nil }
        defer { try? file.close() }
        return try? file.read(upToCount: limit + 1)
    }

    private func stored(_ picture: Picture) -> TopicPhoto? {
        guard let data = read(picture.sha256 + ".webp", limit: picture.bytes) else { return nil }
        return decode(data, picture)
    }

    private func decode(_ data: Data, _ picture: Picture) -> TopicPhoto? {
        guard picture.matches(data), let image = UIImage(data: data), image.cgImage != nil else { return nil }
        return TopicPhoto(picture: picture, image: image)
    }

    private func persist(_ data: Data, as name: String) throws {
        let files = FileManager.default
        var directory = folder
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try data.write(to: directory.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() throws {
        guard loads.isEmpty, yearLoads.isEmpty else { throw Problem.busy }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {}
        catalogs.removeAll()
    }
}
