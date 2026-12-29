import Foundation

enum Slot: Int, Codable, CaseIterable, Identifiable, Sendable {
    case morning = 9, evening = 18

    var id: Int { rawValue }
    var title: String { self == .morning ? L("朝") : L("夕") }
    var time: String { self == .morning ? "9:00" : "18:00" }
    var nextRelease: Date { Topic.scheduled(at: Date(), count: 1, enabled: [self]).first?.release ?? Date() }
    var localTime: String { nextRelease.formatted(date: .omitted, time: .shortened) }
    var label: String { DateText.japaneseClock ? title : localTime }

}

struct Topic: Hashable, Codable, Identifiable, Sendable {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.locale = Locale(identifier: "ja_JP")
        return calendar
    }()
    static let origin = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27))!

    let day: Int
    let slot: Slot

    init(day: Int, slot: Slot) {
        self.day = day
        self.slot = slot
    }

    init?(id: String) {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let day = Int(parts[0]), (0...365_000).contains(day),
              let hour = Int(parts[1]), let slot = Slot(rawValue: hour) else { return nil }
        self.init(day: day, slot: slot)
        guard self.id == id else { return nil }
    }

    var id: String { "\(day).\(slot.rawValue)" }
    var number: Int { day * 2 + (slot == .morning ? 1 : 2) }
    var midnight: Date { Self.origin.addingTimeInterval(Double(day) * 86400) }
    var release: Date { midnight.addingTimeInterval(Double(slot.rawValue) * 3600) }
    var cutoff: Date { midnight.addingTimeInterval(21 * 3600) }
    var dayKey: String {
        let fields = Self.calendar.dateComponents([.year, .month, .day], from: midnight)
        return String(format: "%04d-%02d-%02d", fields.year!, fields.month!, fields.day!)
    }
    init?(dayKey: String, slot: Slot) {
        let parts = dayKey.split(separator: "-").compactMap { Int($0) }
        guard dayKey.utf8.count == 10, parts.count == 3,
              let date = Self.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        self.init(day: Self.dayIndex(date), slot: slot)
        guard day >= 0, day < 365000, self.dayKey == dayKey else { return nil }
    }

    var stamp: String { DateText.date(release, includeYear: false) }
    var fullStamp: String { DateText.date(release, includeYear: true) }
    var time: String { release.formatted(date: .omitted, time: .shortened) }
    var title: String { stamp + "  " + (DateText.japaneseClock ? slot.title : time) }
    var choice: String { DateText.japaneseClock ? slot.title : time }
    var cardNumber: String { String(format: "%03d", number) }
    var repeated: Bool { number > Picture.deck.count }
    var link: URL { WorldAPI.origin.appending(path: "photo/" + id) }

    init?(link: URL) {
        guard let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              components.user == nil, components.password == nil, components.port == nil,
              components.query == nil, components.fragment == nil else { return nil }
        let path = components.percentEncodedPath
        let id: String
        if components.scheme == "hitokoto", components.host == "photo", path.hasPrefix("/") {
            id = String(path.dropFirst())
        } else if components.scheme == "https", components.host == WorldAPI.origin.host, path.hasPrefix("/photo/") {
            id = String(path.dropFirst(7))
        } else { return nil }
        self.init(id: id)
    }

    var picture: Picture { Picture.forNumber(number) }
    var imageURL: URL? {
        Bundle.main.url(forResource: picture.file, withExtension: "webp", subdirectory: "Topics")
    }
    func other(_ newSlot: Slot) -> Self { Self(day: day, slot: newSlot) }

    static func dayIndex(_ date: Date) -> Int {
        Int(floor(date.timeIntervalSince(origin) / 86400))
    }

    static func latest(at now: Date) -> Self? {
        let day = dayIndex(now)
        let hour = calendar.component(.hour, from: now)
        let selected = hour < 9 ? day - 1 : day
        guard selected >= 0 else { return nil }
        return Self(day: selected, slot: hour >= 9 && hour < 18 ? .morning : .evening)
    }

    static func next(at now: Date) -> Self {
        guard let latest = latest(at: now) else { return Self(day: 0, slot: .morning) }
        if latest.slot == .morning { return latest.other(.evening) }
        return Self(day: latest.day + 1, slot: .morning)
    }

    static func scheduled(at now: Date, count: Int, enabled: Set<Slot>) -> [Self] {
        guard !enabled.isEmpty, count > 0 else { return [] }
        var next = next(at: now)
        var result: [Self] = []
        while result.count < count {
            if enabled.contains(next.slot) { result.append(next) }
            next = Self.next(at: next.release)
        }
        return result
    }
}

enum CaptionExample: Int, CaseIterable {
    case tail, meeting, walk

    static let topic = Topic(day: 0, slot: .evening)
    var key: String { "dog-\(rawValue)" }

    var text: String {
        switch self {
        case .tail: L("社長、しっぽは賛成してます。")
        case .meeting: L("「お手元の資料を」のたびに会議が止まる。")
        case .walk: L("先方が「散歩がてら」と言ったあたりから、商談の内容がまったく頭に入ってこない。")
        }
    }
}

struct Picture: Sendable {
    let code: Int
    let description: String

    var file: String { String(format: "scene-%02d", code) }

    init(_ code: Int, _ description: String) {
        self.code = code
        self.description = description
    }

    static func forNumber(_ number: Int) -> Picture {
        let cycle = (number - 1) / deck.count
        let place = (number - 1) % deck.count
        let shift = cycle * 14
        return deck[(place + shift) % deck.count]
    }
}

extension Int {
    var thinkingTime: String {
        let fmt = DateComponentsFormatter()
        fmt.unitsStyle = .abbreviated
        fmt.allowedUnits = self < 3600 ? [.minute, .second] : self < 86400 ? [.hour, .minute] : [.day, .hour]
        fmt.maximumUnitCount = 2
        fmt.zeroFormattingBehavior = .dropAll
        return fmt.string(from: TimeInterval(self)) ?? String(self)
    }
}
