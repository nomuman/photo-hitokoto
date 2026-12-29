import UIKit
import XCTest
@testable import Hitokoto

enum PhotoFixtures {
    static func url(_ picture: Picture) throws -> URL {
        try XCTUnwrap(Bundle(for: PhotoTests.self).url(forResource: picture.file, withExtension: "webp", subdirectory: "1"))
    }

    static func photo(_ topic: Topic) throws -> TopicPhoto {
        let picture = try XCTUnwrap(topic.firstYearPicture)
        let data = try Data(contentsOf: url(picture))
        return TopicPhoto(picture: picture, image: try XCTUnwrap(UIImage(data: data)))
    }

    static func directory(_ test: XCTestCase) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "Application Support " + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        test.addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root.appending(path: "photos")
    }

    static func store(_ test: XCTestCase) throws -> TopicPhotos {
        let folder = try directory(test)
        let root = try XCTUnwrap(Bundle(for: PhotoTests.self).resourceURL)
        return TopicPhotos(folder: folder) { path, _, _ in
            try Data(contentsOf: root.appending(path: path))
        }
    }
}

private actor FetchLog {
    var paths = [String]()
    func record(_ path: String) { paths.append(path) }
}

final class PhotoTests: XCTestCase {
    private let first = Topic(day: 0, slot: .morning)
    private let second = Topic(day: 0, slot: .evening)

    func testConcurrentViewsMakeOneRequestAndReopenWithoutNetworking() async throws {
        let folder = try PhotoFixtures.directory(self)
        let picture = try XCTUnwrap(first.firstYearPicture)
        let data = try Data(contentsOf: PhotoFixtures.url(picture))
        let log = FetchLog()
        let store = TopicPhotos(folder: folder) { path, mime, limit in
            await log.record(path)
            XCTAssertEqual(mime, "image/webp")
            XCTAssertEqual(limit, data.count)
            try await Task.sleep(for: .milliseconds(50))
            return data
        }
        async let one = store.photo(for: first)
        async let two = store.photo(for: first)
        let pair = try await [one, two]
        XCTAssertEqual(pair.map(\.picture), [picture, picture])
        let disk = folder.appending(path: picture.sha256 + ".webp")
        XCTAssertEqual(try Data(contentsOf: disk), data)
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        let reopened = TopicPhotos(folder: folder) { _, _, _ in
            XCTFail("Network during offline open")
            throw URLError(.notConnectedToInternet)
        }
        let photo = try await reopened.photo(for: first)
        XCTAssertEqual(photo.picture, picture)
        let calls = await log.paths
        XCTAssertEqual(calls, ["1/scene-01.webp"])
        let post = try await SocialPost(prompt: first, now: first.release, photos: reopened)
        XCTAssertEqual(post.image.size.width, 1200)
    }

    func testCorruptCacheIsReplacedAndClearPreservesJournal() async throws {
        let folder = try PhotoFixtures.directory(self)
        let journal = folder.deletingLastPathComponent().appending(path: "journal")
        let privateData = Data("private".utf8)
        try privateData.write(to: journal)
        let picture = try XCTUnwrap(second.firstYearPicture)
        let data = try Data(contentsOf: PhotoFixtures.url(picture))
        let store = TopicPhotos(folder: folder) { _, _, _ in data }
        _ = try await store.photo(for: second)
        let disk = folder.appending(path: picture.sha256 + ".webp")
        var corrupt = data
        corrupt[34] ^= 1
        try corrupt.write(to: disk)
        let local = await store.cached(second)
        XCTAssertNil(local)
        _ = try await store.photo(for: second)
        XCTAssertEqual(try Data(contentsOf: disk), data)
        let photoDirectory = folder.path(percentEncoded: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: photoDirectory))
        try await store.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: photoDirectory))
        try await store.clear()
        XCTAssertNil(try? Data(contentsOf: disk))
        XCTAssertEqual(try Data(contentsOf: journal), privateData)
    }

    func testFailedDownloadDoesNotPersistOrPreventRetry() async throws {
        let folder = try PhotoFixtures.directory(self)
        let data = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(first.firstYearPicture)))
        let log = FetchLog()
        let store = TopicPhotos(folder: folder) { path, _, _ in
            await log.record(path)
            switch await log.paths.count {
            case 1: throw URLError(.notConnectedToInternet)
            case 2: return Data(data.dropLast())
            case 3: return data + Data([0])
            case 4:
                var wrong = data
                wrong[40] ^= 1
                return wrong
            default: return data
            }
        }
        for _ in 0..<4 {
            do {
                _ = try await store.photo(for: first)
                XCTFail("Unexpected success")
            } catch {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
        }
        let result = try await store.photo(for: first)
        XCTAssertEqual(result.picture.id, first.id)
    }

    func testNewYearUsesItsOwnValidatedScheduleAndPersistsAcrossLaunches() async throws {
        let folder = try PhotoFixtures.directory(self)
        let firstURL = try XCTUnwrap(Bundle.main.url(forResource: "year-1", withExtension: "json"))
        let original = try Data(contentsOf: firstURL)
        XCTAssertThrowsError(try Picture.catalog(original, year: 2))
        var entries = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [[String: Any]])
        for index in entries.indices {
            entries[index]["id"] = Topic(day: 365 + index / 2, slot: index.isMultiple(of: 2) ? .morning : .evening).id
        }
        let catalog = try JSONSerialization.data(withJSONObject: entries)
        let data = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(first.firstYearPicture)))
        let log = FetchLog()
        let store = TopicPhotos(folder: folder) { path, _, _ in
            await log.record(path)
            return path == "year-2.json" ? catalog : data
        }
        let next = Topic(day: 365, slot: .morning)
        let result = try await store.photo(for: next)
        XCTAssertEqual(result.picture.id, next.id)
        let paths = await log.paths
        XCTAssertEqual(paths, ["year-2.json", "2/scene-01.webp"])
        let reopened = TopicPhotos(folder: folder) { _, _, _ in throw URLError(.notConnectedToInternet) }
        let restored = try await reopened.photo(for: next)
        XCTAssertEqual(restored.picture, result.picture)
        for (key, value) in [("code", -1 as Any), ("sha256", "../invalid"), ("bytes", 999999), ("id", "366.18"), ("alt", "")] {
            var modified = entries
            modified[0][key] = value
            let invalid = try JSONSerialization.data(withJSONObject: modified)
            XCTAssertThrowsError(try Picture.catalog(invalid, year: 2))
        }
        XCTAssertThrowsError(try Picture.catalog(Data("[]".utf8), year: 2))
    }

    @MainActor
    func testNotificationRejectsAnAttachmentFromAnotherSlot() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let wrong = try PhotoFixtures.photo(second)
        XCTAssertThrowsError(try Reminders.content(for: first, photo: wrong, temporaryFile: url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    func testLiveLocalWorkerReturnsMatchingPhotosAndCatalog() async throws {
        let client = PhotoClient()
        let data = try await client.fetch("year-1.json", "application/json", Picture.maxCatalogBytes)
        XCTAssertEqual(try Picture.catalog(data, year: 1), Picture.deck)
        let folder = try PhotoFixtures.directory(self)
        let store = TopicPhotos(folder: folder)
        for topic in [first, second, Topic(day: 364, slot: .evening)] {
            let result = try await store.photo(for: topic)
            XCTAssertEqual(result.picture, topic.firstYearPicture)
        }
    }
    #endif
}

#if DEBUG && targetEnvironment(simulator)
private final class AssetServer: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(url.host, PhotoClient.service.host)
        XCTAssertEqual(url.port, PhotoClient.service.port)
        XCTAssertTrue(url.path.hasPrefix("/topics/v1/"))
        XCTAssertNil(url.query)
        XCTAssertNil(request.httpBody)
        for field in ["Authorization", "Cookie", "Referer"] {
            XCTAssertNil(request.value(forHTTPHeaderField: field))
        }
        var status = 200
        var headers = ["Content-Type": "image/webp"]
        var target = url
        var data = Data([0, 1])
        switch url.lastPathComponent {
        case "redirect": status = 302
        case "different": target = URL(string: "https://example.org/file")!
        case "missing": status = 404
        case "partial": status = 206
        case "wrong": headers["Content-Type"] = "text/html"
        case "oversize": headers["Content-Length"] = "4000000"
        case "overflow": data = Data(repeating: 42, count: 4)
        default: break
        }
        let response = HTTPURLResponse(url: target, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension PhotoTests {
    func testCredentialFreeClientRejectsUnexpectedResponsesAndStopsAtLimit() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AssetServer.self]
        let client = PhotoClient(configuration: configuration)
        let data = try await client.fetch("ok", "image/webp", 2)
        XCTAssertEqual(data, Data([0, 1]))
        for path in ["redirect", "different", "missing", "partial", "wrong", "oversize", "overflow"] {
            do {
                _ = try await client.fetch(path, "image/webp", 2)
                XCTFail(path)
            } catch {}
        }
    }
}
#endif
