import Foundation

struct HistoryMonth {
    let calendar: Calendar
    let days: [Date]
    let selected: Date
    let records: [Date: [Record]]
    let available: ClosedRange<Date>?
    private let now: Date
    private let month: DateInterval

    init(journal: Journal, selection: Date?, now: Date, timeZone: TimeZone = .autoupdatingCurrent,
         locale: Locale = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        self.calendar = calendar
        self.now = now
        let first = calendar.startOfDay(for: Topic(day: 0, slot: .morning).release)
        let today = calendar.startOfDay(for: now)
        available = first <= today ? first...today : nil
        selected = min(today, max(first, calendar.startOfDay(for: selection ?? now)))
        let interval = calendar.dateInterval(of: .month, for: selected)!
        month = interval
        days = calendar.range(of: .day, in: .month, for: selected)!.compactMap {
            calendar.date(byAdding: .day, value: $0 - 1, to: interval.start).map { calendar.startOfDay(for: $0) }
        }
        let end = min(interval.end, calendar.dateInterval(of: .day, for: now)!.end)
        let saved = journal.records.values.filter {
            $0.saved >= interval.start && $0.saved < end && $0.topic.release <= now
        }
        records = Dictionary(grouping: saved, by: { calendar.startOfDay(for: $0.saved) })
            .mapValues { $0.sorted { ($0.saved, $0.id) > ($1.saved, $1.id) } }
    }

    var leadingSpaces: Int {
        (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
    }

    var previous: Date? {
        guard let available, month.start > available.lowerBound else { return nil }
        return calendar.date(byAdding: .day, value: -1, to: month.start)
    }

    var next: Date? {
        guard let available, available.upperBound >= month.end,
              let following = calendar.dateInterval(of: .month, for: month.end),
              let last = calendar.date(byAdding: .day, value: -1, to: following.end) else { return nil }
        return min(last, available.upperBound)
    }

    var prompts: [Topic] {
        guard let interval = calendar.dateInterval(of: .day, for: selected) else { return [] }
        let first = max(0, Topic.dayIndex(interval.start))
        let last = Topic.dayIndex(interval.end)
        guard first <= last else { return [] }
        return (first...last).reversed().flatMap { day in
            Slot.allCases.reversed().map { Topic(day: day, slot: $0) }
        }.filter { $0.release >= interval.start && $0.release < interval.end && $0.release <= now }
    }
}
