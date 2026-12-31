import CryptoKit
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

final class TopicPhoto: Sendable {
    let picture: Picture
    let image: UIImage
    fileprivate let stamp: FileStamp?

    init(picture: Picture, image: UIImage, file: URL? = nil) {
        self.picture = picture
        self.image = image
        stamp = file.flatMap(FileStamp.init)
    }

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
            let task = session.dataTask(with: request)
            let (stream, result) = AsyncThrowingStream<Data, Error>.makeStream()
            task.delegate = PhotoTransfer(url: url, mime: mime, maximum: maximum, result: result)
            defer { task.cancel() }
            try Task.checkCancellation()
            task.resume()
            for try await data in stream { return data }
            throw CancellationError()
        }
    }
}

private final class PhotoTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let url: URL
    private let mime: String
    private let maximum: Int
    private let result: AsyncThrowingStream<Data, Error>.Continuation
    private var bytes: Data?

    init(url: URL, mime: String, maximum: Int, result: AsyncThrowingStream<Data, Error>.Continuation) {
        self.url = url
        self.mime = mime
        self.maximum = maximum
        self.result = result
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
              http.mimeType == mime, http.expectedContentLength <= maximum else {
            result.finish(throwing: Problem.changed)
            completionHandler(.cancel)
            return
        }
        bytes = Data(capacity: maximum)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let count = bytes?.count, data.count <= maximum - count else {
            result.finish(throwing: Problem.changed)
            dataTask.cancel()
            return
        }
        bytes?.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { result.finish(throwing: error) }
        else if let bytes {
            result.yield(bytes)
            result.finish()
        } else { result.finish(throwing: Problem.changed) }
    }
}

struct PhotoSize: Equatable, Sendable {
    let pixels: Int
    static let full = PhotoSize(pixels: 0)
    static let tile = PhotoSize(pixels: 224)

    static func row(width: CGFloat, scale: CGFloat) -> Self {
        Self(pixels: max(1, Int((width * scale).rounded(.up))))
    }
}

fileprivate struct FileStamp: Equatable {
    let inode: ino_t
    let bytes: off_t
    let seconds: time_t
    let nanoseconds: Int

    init?(_ url: URL) {
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ path in
            path.map { lstat($0, &info) == 0 } ?? false
        }) else { return nil }
        inode = info.st_ino
        bytes = info.st_size
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
    }
}

private struct ThumbnailFile {
    private static let limit = 512 * 1024
    let url: URL
    let pixels: Int
    let key: Data

    init?(folder: URL, picture: Picture, size: PhotoSize) {
        guard (1...400).contains(size.pixels), let topic = Topic(id: picture.id) else { return nil }
        let slot = size == .tile ? "tile-\(topic.number % 64)" : "row-\(topic.number % 192)"
        url = folder.appending(path: slot)
        pixels = size.pixels
        key = Data("\(picture.sha256)/\(pixels)".utf8)
    }

    private func digest(_ data: Data) -> Data {
        var hash = SHA256()
        hash.update(data: key)
        hash.update(data: data)
        return Data(hash.finalize())
    }

    func load() -> CGImage? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        let count = SHA256.Digest.byteCount
        guard let data = try? file.read(upToCount: Self.limit + 1),
              data.count > count, data.count <= Self.limit else { return nil }
        let content = data.dropLast(count)
        guard digest(content) == data.suffix(count),
              let source = CGImageSourceCreateWithData(content as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              max(image.width, image.height) <= pixels else { return nil }
        return image
    }

    func save(_ image: CGImage) {
        let content = NSMutableData()
        guard max(image.width, image.height) <= pixels,
              let destination = CGImageDestinationCreateWithData(content, UTType.tiff.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination), content.length + SHA256.Digest.byteCount <= Self.limit else { return }
        let checksum = digest(content as Data)
        content.append(checksum)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (content as Data).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

private final class PreparedPhotoCache: NSCache<NSString, TopicPhoto>, @unchecked Sendable {}

actor TopicPhotos {
    static let shared = TopicPhotos()
    static let didPrepare = Notification.Name("TopicPhotos.didPrepare")
    private let folder: URL
    private let thumbnails: URL
    private let fetch: PhotoClient.Fetch
    private var catalogs: [Int: [Picture]] = [:]
    private var yearLoads: [Int: Task<[Picture], Error>] = [:]

    private struct Loaded {
        let photo: TopicPhoto
        let size: PhotoSize
        let bytes: Data
    }

    private var loads: [Topic: Task<Loaded, Error>] = [:]
    private nonisolated let images = PreparedPhotoCache()
    private var preparations: [String: Task<TopicPhoto, Error>] = [:]
    private var thumbnailWrite: Task<Void, Never>?
    private var pendingWrites = 0
    private static let decoders: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(folder: URL? = nil, fetch: @escaping PhotoClient.Fetch = PhotoClient().fetch) {
        self.folder = folder ?? URL.applicationSupportDirectory.appending(path: "TopicPhotos-v1")
        thumbnails = (folder ?? URL.cachesDirectory).appending(path: "TopicThumbnails-v1")
        self.fetch = fetch
        images.totalCostLimit = 64 * 1024 * 1024
        images.countLimit = 240
    }

    func photo(for topic: Topic, size: PhotoSize = .full) async throws -> TopicPhoto {
        try Task.checkCancellation()
        if let ready = prepared(topic, size) { return ready }
        if let pending = loads[topic] {
            let loaded = try await pending.value
            if loaded.size == size { return loaded.photo }
            if let ready = prepared(topic, size) { return ready }
            return try await prepare(loaded.bytes, loaded.photo.picture, size)
        }
        let pending = Task {
            let picture = try await picture(for: topic)
            try Task.checkCancellation()
            if let bytes = stored(picture) {
                let photo = try await prepare(bytes, picture, size)
                return Loaded(photo: photo, size: size, bytes: bytes)
            }
            let bytes = try await fetch("\(topic.photoYear)/\(picture.file).webp", "image/webp", picture.bytes)
            try Task.checkCancellation()
            guard picture.matches(bytes) else { throw Problem.changed }
            let photo = try await prepare(bytes, picture, size, save: true)
            return Loaded(photo: photo, size: size, bytes: bytes)
        }
        loads[topic] = pending
        defer { loads[topic] = nil }
        let photo = try await pending.value.photo
        if self === Self.shared {
            NotificationCenter.default.post(name: Self.didPrepare, object: photo.picture.id)
        }
        return photo
    }

    func hintDescription(for topic: Topic) -> String? {
        if let picture = topic.firstYearPicture { return L(picture.alt) }
        return localCatalog(topic.photoYear)?[topic.photoIndex].alt
    }

    func cached(_ topic: Topic, size: PhotoSize = .full) async -> TopicPhoto? {
        if let ready = prepared(topic, size) { return ready }
        guard let picture = topic.firstYearPicture ?? localCatalog(topic.photoYear)?[topic.photoIndex],
              let data = stored(picture) else { return nil }
        return try? await prepare(data, picture, size)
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

    private func stored(_ picture: Picture) -> Data? {
        guard let data = read(picture.sha256 + ".webp", limit: picture.bytes), picture.matches(data) else { return nil }
        return data
    }

    nonisolated func prepared(_ topic: Topic, _ size: PhotoSize = .full) -> TopicPhoto? {
        let key = "\(topic.id)/\(size.pixels)" as NSString
        guard let photo = images.object(forKey: key) else { return nil }
        guard isCurrent(photo) else {
            images.removeObject(forKey: key)
            return nil
        }
        return photo
    }

    nonisolated func isCurrent(_ photo: TopicPhoto) -> Bool {
        guard let stamp = photo.stamp else { return false }
        return FileStamp(folder.appending(path: photo.picture.sha256 + ".webp")) == stamp
    }

    private func prepare(_ data: Data, _ picture: Picture, _ size: PhotoSize, save: Bool = false) async throws -> TopicPhoto {
        let key = "\(picture.id)/\(size.pixels)"
        if let pending = preparations[key] { return try await pending.value }
        let pending = Task {
            let preview = ThumbnailFile(folder: thumbnails, picture: picture, size: size)
            let decoded: (bitmap: CGImage?, cached: Bool) = await withCheckedContinuation { result in
                Self.decoders.addOperation {
                    if let bitmap = preview?.load() {
                        result.resume(returning: (bitmap, true))
                    } else {
                        result.resume(returning: (Self.decode(data, size: size), false))
                    }
                }
            }
            guard let bitmap = decoded.bitmap else { throw Problem.changed }
            let name = picture.sha256 + ".webp"
            if save { try persist(data, as: name) }
            let photo = TopicPhoto(picture: picture, image: UIImage(cgImage: bitmap), file: folder.appending(path: name))
            if photo.stamp != nil {
                if !decoded.cached, let preview { saveThumbnail(preview, bitmap) }
                images.setObject(photo, forKey: key as NSString, cost: bitmap.bytesPerRow * bitmap.height)
            }
            return photo
        }
        preparations[key] = pending
        defer { preparations[key] = nil }
        return try await pending.value
    }

    private func saveThumbnail(_ file: ThumbnailFile, _ image: CGImage) {
        guard pendingWrites < 8 else { return }
        pendingWrites += 1
        thumbnailWrite = Task.detached(priority: .utility) { [previous = thumbnailWrite] in
            await previous?.value
            file.save(image)
            await self.didWriteThumbnail()
        }
    }

    private func didWriteThumbnail() {
        pendingWrites -= 1
        if pendingWrites == 0 { thumbnailWrite = nil }
    }

    func finishThumbnailWrites() async {
        await thumbnailWrite?.value
    }

    private static func decode(_ data: Data, size: PhotoSize) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        if size != .full,
           let original = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary) {
            let ratio = min(1, Double(size.pixels) / Double(max(original.width, original.height)))
            let width = max(1, Int((Double(original.width) * ratio).rounded()))
            let height = max(1, Int((Double(original.height) * ratio).rounded()))
            if let space = CGColorSpace(name: CGColorSpace.sRGB),
               let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: space, bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue) {
                context.interpolationQuality = .medium
                context.draw(original, in: CGRect(x: 0, y: 0, width: width, height: height))
                if let image = context.makeImage() { return image }
            }
        }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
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

    func clear() async throws {
        await finishThumbnailWrites()
        guard loads.isEmpty, yearLoads.isEmpty, preparations.isEmpty, thumbnailWrite == nil else { throw Problem.busy }
        images.removeAllObjects()
        catalogs.removeAll()
        for directory in [thumbnails, folder] {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {}
        }
    }
}
