import CryptoKit
import Foundation

struct Picture: Decodable, Sendable, Equatable {
    static let yearSize = 730
    static let maxBytes = 256 * 1024
    static let maxCatalogBytes = 512 * 1024

    let id: String
    let code: Int
    let sha256: String
    let bytes: Int
    let alt: String
    var file: String { String(format: "scene-%02d", code) }

    static let deck: [Self] = {
        guard let url = Bundle.main.url(forResource: "year-1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pictures = try? catalog(data, year: 1) else { return [] }
        return pictures
    }()

    static func catalog(_ data: Data, year: Int) throws -> [Self] {
        guard (1...1001).contains(year), data.count <= maxCatalogBytes,
              let items = try? JSONDecoder().decode([Self].self, from: data),
              items.count == yearSize, Set(items.map(\.code)).count == yearSize,
              Set(items.map(\.sha256)).count == yearSize else { throw Problem.changed }
        for (index, item) in items.enumerated() {
            let day = (year - 1) * 365 + index / 2
            let expected = Topic(day: day, slot: index.isMultiple(of: 2) ? .morning : .evening)
            guard item.id == expected.id, (1...999_999).contains(item.code),
                  (30...maxBytes).contains(item.bytes), item.sha256.utf8.count == 64,
                  item.sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  (1...512).contains(item.alt.utf8.count),
                  item.alt.rangeOfCharacter(from: .controlCharacters) == nil else { throw Problem.changed }
        }
        return items
    }

    func matches(_ data: Data) -> Bool {
        guard data.count == bytes, data.prefix(4) == Data("RIFF".utf8),
              data[8..<16] == Data("WEBPVP8 ".utf8), data[23..<26] == Data([0x9d, 0x01, 0x2a]) else { return false }
        func littleEndian(_ offset: Int, _ count: Int) -> Int {
            (0..<count).reduce(0) { $0 | (Int(data[offset + $1]) << ($1 * 8)) }
        }
        guard littleEndian(4, 4) == bytes - 8, (littleEndian(16, 4) + 1) & ~1 == bytes - 20,
              (1...2048).contains(littleEndian(26, 2)), (1...2048).contains(littleEndian(28, 2)) else { return false }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
    }
}

extension Topic {
    var photoYear: Int { (number - 1) / Picture.yearSize + 1 }
    var photoIndex: Int { (number - 1) % Picture.yearSize }

    var firstYearPicture: Picture? {
        guard photoYear == 1, Picture.deck.indices.contains(photoIndex) else { return nil }
        return Picture.deck[photoIndex]
    }

    var photoDescription: String {
        firstYearPicture.map { L($0.alt) } ?? L("お題") + " No. " + cardNumber
    }
}
