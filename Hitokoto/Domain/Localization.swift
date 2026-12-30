import Foundation

func L(_ key: String, _ values: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return values.isEmpty ? format : String(format: format, locale: Locale.current, arguments: values)
}

struct PostFlag: Equatable, Sendable {
    private static let regions = Set(Locale.Region.isoRegions.map(\.identifier))
        .subtracting(["AC", "CP", "CQ", "DG", "EA", "EU", "EZ", "IC", "QO", "TA", "UN", "XK"])
    let code: String

    init?(_ code: String) {
        guard code.utf8.count == 2, code.utf8.allSatisfy({ (65...90).contains($0) }),
              Self.regions.contains(code) else { return nil }
        self.code = code
    }

    var emoji: String {
        String(String.UnicodeScalarView(code.unicodeScalars.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }))
    }

    func name(in locale: Locale) -> String {
        locale.localizedString(forRegionCode: code) ?? code
    }
}

enum DateText {
    static var japaneseClock: Bool {
        Bundle.main.preferredLocalizations.first == "ja" && TimeZone.current.identifier == "Asia/Tokyo"
    }

    static func localDay(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dateComponents([.year, .month, .day], from: date)
    }

    private static let formatters = NSCache<NSString, DateFormatter>()

    static func date(_ date: Date, includeYear: Bool, timeZone zone: TimeZone = .current) -> String {
        let template = includeYear ? "yMMMdEEE" : "MMMdEEE"
        let key = "\(zone.identifier)/\(template)" as NSString
        if let formatter = formatters.object(forKey: key) { return formatter.string(from: date) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        formatter.timeZone = zone
        formatter.setLocalizedDateFormatFromTemplate(template)
        formatters.setObject(formatter, forKey: key)
        return formatter.string(from: date)
    }
}
