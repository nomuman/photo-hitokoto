import CryptoKit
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

    @MainActor
    func testZoomKeepsTheVisiblePointAcrossSizeChangesAndClampsAtTheEdges() throws {
        let view = PhotoScroller(image: try PhotoFixtures.photo(second).image)
        view.animateZoom = false
        func resize(_ size: CGSize) {
            view.frame = CGRect(origin: .zero, size: size)
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
        func center() -> CGPoint {
            let location = view.picture.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
            return CGPoint(x: location.x / view.picture.bounds.width, y: location.y / view.picture.bounds.height)
        }
        let narrow = CGSize(width: 393, height: 852)
        resize(narrow)
        XCTAssertEqual(center().x, 0.5, accuracy: 0.01)
        XCTAssertEqual(center().y, 0.5, accuracy: 0.01)
        view.setZoomScale(3, animated: false)
        view.contentOffset.x = view.contentSize.width * 0.62 - view.bounds.width / 2
        let before = center()
        XCTAssertEqual(before.x, 0.62, accuracy: 0.01)
        resize(CGSize(width: 852, height: 393))
        XCTAssertEqual(center().x, before.x, accuracy: 0.01)
        XCTAssertEqual(center().y, before.y, accuracy: 0.01)
        XCTAssertEqual(view.zoomScale, 3, accuracy: 0.01)
        view.contentOffset = CGPoint(x: view.contentSize.width - view.bounds.width, y: view.contentSize.height - view.bounds.height)
        resize(narrow)
        XCTAssertGreaterThan(center().x, 0.5)
        XCTAssertLessThanOrEqual(view.bounds.maxX, view.contentSize.width + view.contentInset.right + 1)
        XCTAssertLessThanOrEqual(view.bounds.maxY, view.contentSize.height + view.contentInset.bottom + 1)
        view.toggle(at: .zero)
        XCTAssertEqual(view.zoomScale, 1, accuracy: 0.01)
        for x in [CGFloat.zero, view.picture.bounds.width] {
            for y in [CGFloat.zero, view.picture.bounds.height] {
                view.toggle(at: CGPoint(x: x, y: y))
                XCTAssertEqual(view.zoomScale, 2, accuracy: 0.01)
                XCTAssertTrue(x == 0 ? center().x < 0.5 : center().x > 0.5)
                view.toggle(at: .zero)
                XCTAssertEqual(center().x, 0.5, accuracy: 0.01)
                XCTAssertEqual(center().y, 0.5, accuracy: 0.01)
            }
        }
    }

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

    func testSizesShareOneDownloadAndClearDropsEverySize() async throws {
        let folder = try PhotoFixtures.directory(self)
        let data = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(first.firstYearPicture)))
        let log = FetchLog()
        let store = TopicPhotos(folder: folder) { path, _, _ in
            await log.record(path)
            return data
        }
        let missing = await store.cached(first, size: .tile)
        XCTAssertNil(missing)
        let rowSize = PhotoSize.row(width: 92, scale: 3)
        async let full = store.photo(for: first)
        async let row = store.photo(for: first, size: rowSize)
        async let tile = store.photo(for: first, size: .tile)
        async let secondRow = store.photo(for: first, size: rowSize)
        async let secondTile = store.photo(for: first, size: .tile)
        let photos = try await [full, row, tile, secondRow, secondTile]
        XCTAssertTrue(photos[1].image === photos[3].image)
        XCTAssertTrue(photos[2].image === photos[4].image)
        let original = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(photos[0].image.size, original.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: original.size, format: format)
        let reference = renderer.pngData { _ in original.draw(at: .zero) }
        XCTAssertEqual(renderer.pngData { _ in photos[0].image.draw(at: .zero) }, reference)
        for (i, size) in [PhotoSize.full, rowSize, .tile].enumerated() {
            let image = photos[i].image
            if size != .full {
                XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), CGFloat(size.pixels))
            }
            let again = try await store.photo(for: first, size: size)
            XCTAssertTrue(again.image === image)
            XCTAssertEqual(again.picture.id, first.id)
        }
        let initial = await log.paths
        XCTAssertEqual(initial, ["1/scene-01.webp"])
        try await store.clear()
        for size in [PhotoSize.full, rowSize, .tile] {
            let cached = await store.cached(first, size: size)
            XCTAssertNil(cached)
        }
        _ = try await store.photo(for: first, size: rowSize)
        let final = await log.paths
        XCTAssertEqual(final.count, 2)
        try await store.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testClearRejectsAnActiveLoadAndSucceedsOnceItFinishes() async throws {
        let folder = try PhotoFixtures.directory(self)
        let data = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(first.firstYearPicture)))
        let started = AsyncStream<Void>.makeStream()
        let resume = AsyncStream<Void>.makeStream()
        let store = TopicPhotos(folder: folder) { _, _, _ in
            started.continuation.finish()
            for await _ in resume.stream {}
            return data
        }
        async let tile = store.photo(for: first, size: .tile)
        for await _ in started.stream {}
        do {
            try await store.clear()
            XCTFail("Cleared photos during a download")
        } catch Problem.busy {
        } catch {
            XCTFail(error.localizedDescription)
        }
        resume.continuation.finish()
        _ = try await tile
        try await store.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testDiskThumbnailsSurviveRelaunchAndRecoverFromDamageOrSlotReuseOffline() async throws {
        let folder = try PhotoFixtures.directory(self)
        let root = try XCTUnwrap(Bundle(for: PhotoTests.self).resourceURL)
        let store = TopicPhotos(folder: folder) { path, _, _ in
            try Data(contentsOf: root.appending(path: path))
        }
        let size = PhotoSize.row(width: 92, scale: 2)
        let row = try await store.photo(for: first, size: size)
        await store.finishThumbnailWrites()
        let directory = folder.appending(path: "TopicThumbnails-v1")
        let files = FileManager.default
        let url = try XCTUnwrap(files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        let number = try XCTUnwrap(files.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber)
        let original = try Data(contentsOf: url)
        XCTAssertLessThanOrEqual(original.count, 512 * 1024)

        func offline() -> TopicPhotos {
            TopicPhotos(folder: folder) { _, _, _ in
                XCTFail("Unexpected network request")
                throw URLError(.notConnectedToInternet)
            }
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: row.image.size, format: format)
        let expected = renderer.pngData { _ in row.image.draw(at: .zero) }
        func verifyRow() async throws {
            let reopened = offline()
            let result = try await reopened.photo(for: first, size: size)
            await reopened.finishThumbnailWrites()
            XCTAssertEqual(result.picture, row.picture)
            XCTAssertEqual(result.image.size, row.image.size)
            XCTAssertEqual(renderer.pngData { _ in result.image.draw(at: .zero) }, expected)
        }

        try await verifyRow()
        XCTAssertEqual(try files.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber, number)
        for bad in [Data(original.dropLast()), Data(count: 512 * 1024 + 1)] {
            try bad.write(to: url)
            try await verifyRow()
            XCTAssertNotEqual(try Data(contentsOf: url), bad)
        }
        let other = Topic(day: first.day + 96, slot: first.slot)
        let collision = try await store.photo(for: other, size: size)
        await store.finishThumbnailWrites()
        XCTAssertNotEqual(collision.picture, row.picture)
        XCTAssertEqual(try files.contentsOfDirectory(atPath: directory.path).count, 1)
        try await verifyRow()
        let reopened = offline()
        let large = try await reopened.photo(for: first, size: .row(width: 132, scale: 3))
        await reopened.finishThumbnailWrites()
        XCTAssertEqual(large.image.size.width, 396)
        try await verifyRow()
        try files.removeItem(at: directory)
        try Data().write(to: directory)
        try await verifyRow()
        try await store.clear()
        XCTAssertFalse(files.fileExists(atPath: directory.path))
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
        _ = try await store.photo(for: second, size: .tile)
        XCTAssertEqual(store.prepared(second)?.picture.id, second.id)
        XCTAssertNil(store.prepared(first))
        let disk = folder.appending(path: picture.sha256 + ".webp")
        var corrupt = data
        corrupt[34] ^= 1
        try corrupt.write(to: disk)
        let local = await store.cached(second)
        XCTAssertNil(local)
        XCTAssertNil(store.prepared(second))
        XCTAssertNil(store.prepared(second, .tile))
        let tile = await store.cached(second, size: .tile)
        XCTAssertNil(tile)
        _ = try await store.photo(for: second)
        XCTAssertEqual(try Data(contentsOf: disk), data)
        let photoDirectory = folder.path(percentEncoded: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: photoDirectory))
        try await store.clear()
        XCTAssertNil(store.prepared(second))
        XCTAssertFalse(FileManager.default.fileExists(atPath: photoDirectory))
        try await store.clear()
        XCTAssertNil(try? Data(contentsOf: disk))
        XCTAssertEqual(try Data(contentsOf: journal), privateData)
    }

    @MainActor
    func testPhotoRequestRetriesTheSameTopicAndReusesItsPreparedPhoto() async throws {
        let folder = try PhotoFixtures.directory(self)
        let bytes = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(second.firstYearPicture)))
        let log = FetchLog()
        let store = TopicPhotos(folder: folder) { path, _, _ in
            await log.record(path)
            if await log.paths.count == 1 { throw URLError(.notConnectedToInternet) }
            return bytes
        }
        let request = PhotoRequest()
        request.fetch(second, from: store)
        let failedLoad = try XCTUnwrap(request.task)
        request.fetch(second, from: store)
        XCTAssertFalse(failedLoad.isCancelled)
        await failedLoad.value
        XCTAssertTrue(request.failed)
        XCTAssertFalse(request.waiting)
        XCTAssertNil(request.photo)
        request.fetch(second, from: store)
        XCTAssertFalse(request.failed)
        await request.task?.value
        XCTAssertEqual(request.photo?.picture.id, second.id)
        XCTAssertFalse(request.waiting)
        let returning = PhotoRequest()
        returning.fetch(second, from: store)
        XCTAssertNil(returning.task)
        XCTAssertEqual(returning.photo?.picture.id, second.id)
        returning.fetch(second, size: .tile, from: store)
        await returning.task?.value
        XCTAssertEqual(returning.size, .tile)
        XCTAssertEqual(returning.photo?.picture.id, second.id)
        XCTAssertLessThanOrEqual(returning.photo?.image.cgImage?.width ?? .max, PhotoSize.tile.pixels)
        returning.fetch(second, from: store)
        XCTAssertNil(returning.task)
        XCTAssertEqual(returning.size, .full)
        XCTAssertEqual(returning.photo?.image.size, request.photo?.image.size)
        let attempts = await log.paths.count
        XCTAssertEqual(attempts, 2)
    }

    @MainActor
    func testReturningToAPhotoAfterCacheEvictionKeepsOnlyTheUnchangedFile() async throws {
        let folder = try PhotoFixtures.directory(self)
        let bytes = try Data(contentsOf: PhotoFixtures.url(XCTUnwrap(second.firstYearPicture)))
        let original = TopicPhotos(folder: folder) { _, _, _ in bytes }
        let request = PhotoRequest()
        request.fetch(second, from: original)
        await request.task?.value
        let held = try XCTUnwrap(request.photo)
        let emptyCache = TopicPhotos(folder: folder) { _, _, _ in throw URLError(.notConnectedToInternet) }
        XCTAssertNil(emptyCache.prepared(second))
        request.fetch(second, from: emptyCache)
        XCTAssertTrue(request.photo === held)
        XCTAssertNil(request.task)

        let url = folder.appending(path: held.picture.sha256 + ".webp")
        try Data("broken".utf8).write(to: url, options: .atomic)
        request.fetch(second, from: emptyCache)
        XCTAssertNil(request.photo)
        await request.task?.value
        XCTAssertTrue(request.failed)

        request.fetch(second, from: original)
        await request.task?.value
        XCTAssertNotNil(request.photo)
        try await original.clear()
        request.fetch(second, from: emptyCache)
        XCTAssertNil(request.photo)
        await request.task?.value
        XCTAssertTrue(request.failed)
    }

    @MainActor
    func testPhotoRequestCancelsReplacedAndReleasedWork() async throws {
        let store = try PhotoFixtures.store(self)
        let request = PhotoRequest()
        request.fetch(first, from: store)
        let replaced = try XCTUnwrap(request.task)
        request.fetch(second, from: store)
        XCTAssertTrue(replaced.isCancelled)
        await request.task?.value
        await replaced.value
        XCTAssertFalse(request.failed)
        XCTAssertEqual(request.photo?.picture.id, second.id)

        var removed: PhotoRequest? = PhotoRequest()
        removed?.fetch(first, from: store)
        let abandoned = try XCTUnwrap(removed?.task)
        removed = nil
        XCTAssertTrue(abandoned.isCancelled)
        await abandoned.value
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
        #if HITOKOTO_LOCAL_WORLD && HITOKOTO_PERFORMANCE_TESTS
        case "synthetic": data = Data(repeating: 42, count: 65536)
        #endif
        case "redirect": status = 302
        case "different": target = URL(string: "https://example.org/file")!
        case "missing": status = 404
        case "partial": status = 206
        case "wrong": headers["Content-Type"] = "text/html"
        case "oversize": headers["Content-Length"] = "4000000"
        case "overflow": data = Data(repeating: 42, count: 4)
        case "chunks", "chunkOverflow": data = Data([0])
        default: break
        }
        let response = HTTPURLResponse(url: target, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        if url.lastPathComponent == "chunks" || url.lastPathComponent == "chunkOverflow" {
            client?.urlProtocol(self, didLoad: Data([1]))
        }
        if url.lastPathComponent == "chunkOverflow" { client?.urlProtocol(self, didLoad: Data([2])) }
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
        let chunks = try await client.fetch("chunks", "image/webp", 2)
        XCTAssertEqual(chunks, data)
        for path in ["chunkOverflow", "redirect", "different", "missing", "partial", "wrong", "oversize", "overflow"] {
            do {
                _ = try await client.fetch(path, "image/webp", 2)
                XCTFail(path)
            } catch {}
        }
    }

    #if HITOKOTO_LOCAL_WORLD && HITOKOTO_PERFORMANCE_TESTS
    @MainActor
    func testLocalPerformance() async throws {
        let initial = try await performanceSamples()
        let samples = try await performanceSamples()
        for (name, values) in samples.sorted(by: { $0.key < $1.key }) {
            if let first = initial[name] {
                print("INITIAL \(name) median \(first.sorted()[first.count / 2]) ms, samples \(first)")
            }
            print("LOCAL \(name) median \(values.sorted()[values.count / 2]) ms, samples \(values)")
        }
    }

    @MainActor
    private func performanceSamples() async throws -> [String: [Double]] {
        let folder = try PhotoFixtures.directory(self)
        let root = try XCTUnwrap(Bundle(for: PhotoTests.self).resourceURL)
        let store = TopicPhotos(folder: folder) { path, _, _ in try Data(contentsOf: root.appending(path: path)) }
        let topics = (0..<24).map { Topic(day: $0, slot: .morning) }
        let size = PhotoSize.row(width: 92, scale: 2)
        let frame = CGRect(x: 0, y: 0, width: 92, height: 69)
        let renderer = UIGraphicsImageRenderer(size: frame.size)
        func draw(_ photo: TopicPhoto) {
            autoreleasepool { _ = renderer.image { _ in photo.image.draw(in: frame) } }
        }
        let book = Notebook(file: JournalFile(directory: try PhotoFixtures.directory(self)))
        try book.change { journal in
            for n in 0..<2000 {
                let topic = Topic(day: n / 2, slot: n.isMultiple(of: 2) ? .morning : .evening)
                journal.records["\(n)"] = Record(id: "\(n)", topic: topic, text: "test \(n)", seconds: n + 1,
                                                 saved: topic.release, deliveries: [:])
            }
        }
        for topic in topics { _ = try await store.photo(for: topic, size: size) }
        await store.finishThumbnailWrites()
        let clock = ContinuousClock()
        var samples = [String: [Double]]()
        func record(_ name: String, from start: ContinuousClock.Instant) {
            samples[name, default: []].append(start.duration(to: clock.now) / .milliseconds(1))
        }
        for _ in 0..<5 {
            var start = clock.now
            for topic in topics { draw(try await store.photo(for: topic, size: size)) }
            record("draw24", from: start)
            start = clock.now
            var count = 0
            for day in 0..<365 {
                for slot in Slot.allCases { count += Topic(day: day, slot: slot).fullStamp.utf8.count }
            }
            record("date730", from: start)
            XCTAssertGreaterThan(count, 0)
            start = clock.now
            for n in 0..<10 { try book.change { $0.drafts[self.first.id] = "abcdef\(n)" } }
            record("draft10", from: start)
            count = 0
            start = clock.now
            for topic in topics {
                count += book.journal.answers(for: topic).count
                if book.journal.hasPublishedAnswer(for: topic) { count += 1 }
            }
            record("lookup24", from: start)
            XCTAssertEqual(count, 24)
        }
        let thumbnailFolder = folder.appending(path: "TopicThumbnails-v1")
        for (name, visible) in [("disk24", 0), ("fresh24", 0), ("grid4", 4), ("grid24", 24)] {
            for _ in 0..<5 {
                if name != "disk24" { try FileManager.default.removeItem(at: thumbnailFolder) }
                let reopened = TopicPhotos(folder: folder) { _, _, _ in throw Problem.connection }
                let start = clock.now
                if visible == 0 {
                    for topic in topics { draw(try await reopened.photo(for: topic, size: size)) }
                } else {
                    try await withThrowingTaskGroup(of: TopicPhoto.self) { group in
                        for topic in topics.prefix(visible) {
                            group.addTask { try await reopened.photo(for: topic, size: size) }
                        }
                        for try await photo in group { draw(photo) }
                    }
                }
                record(name, from: start)
                await reopened.finishThumbnailWrites()
            }
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AssetServer.self]
        let client = PhotoClient(configuration: configuration)
        for _ in 0..<5 {
            let start = clock.now
            for _ in 0..<10 {
                let data = try await client.fetch("synthetic", "image/webp", 65536)
                XCTAssertEqual(data.count, 65536)
            }
            record("receive10", from: start)
        }
        return samples
    }

    @MainActor
    func testFullLibraryCache() async throws {
        let files = FileManager.default
        let root = try XCTUnwrap(Bundle(for: PhotoTests.self).resourceURL)
        let directory = try PhotoFixtures.directory(self)
        let log = FetchLog()
        let store = TopicPhotos(folder: directory) { path, _, _ in
            await log.record(path)
            return try Data(contentsOf: root.appending(path: path))
        }
        let row = PhotoSize.row(width: 92, scale: 3)
        let topics = (0..<365).flatMap { day in Slot.allCases.map { Topic(day: day, slot: $0) } }
        var reference = [Topic: [Data]]()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func checksum(_ photo: TopicPhoto) -> Data {
            autoreleasepool {
                let renderer = UIGraphicsImageRenderer(size: photo.image.size, format: format)
                let png = renderer.pngData { _ in photo.image.draw(at: .zero) }
                return Data(SHA256.hash(data: png))
            }
        }
        for topic in topics {
            let small = try await store.photo(for: topic, size: row)
            let calendar = await store.cached(topic, size: .tile)
            let tile = try XCTUnwrap(calendar)
            XCTAssertEqual(small.picture.id, topic.id)
            XCTAssertEqual(tile.picture.id, topic.id)
            XCTAssertEqual(small.image.size.width, 276)
            XCTAssertEqual(tile.image.size.width, 224)
            reference[topic] = [checksum(small), checksum(tile)]
        }
        let paths = await log.paths
        XCTAssertEqual(paths.count, 730)
        XCTAssertEqual(Set(paths).count, 730)
        let cache = directory.appending(path: "TopicThumbnails-v1")
        func checkSize() throws {
            let contents = try files.contentsOfDirectory(at: cache, includingPropertiesForKeys: [.fileSizeKey])
            XCTAssertEqual(contents.count, 256)
            let total = try contents.reduce(0) { $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
            XCTAssertLessThanOrEqual(total, 128 * 1024 * 1024)
            print("LIBRARY slots", contents.count, "bytes", total)
        }
        await store.finishThumbnailWrites()
        try checkSize()
        let offline = TopicPhotos(folder: directory) { _, _, _ in
            XCTFail("Network request while offline")
            throw URLError(.notConnectedToInternet)
        }
        for topic in topics.reversed() {
            let small = try await offline.photo(for: topic, size: row)
            let tile = try await offline.photo(for: topic, size: .tile)
            XCTAssertEqual([checksum(small), checksum(tile)], reference[topic], topic.id)
        }
        await offline.finishThumbnailWrites()
        try checkSize()
        try await offline.clear()
        XCTAssertFalse(files.fileExists(atPath: cache.path))
        XCTAssertFalse(files.fileExists(atPath: directory.path))
        print("LIBRARY compared", topics.count, "topics, 2 sizes, fixture reads", paths.count)
    }
    #endif
}
#endif
