import Foundation

func L(_ key: String, _ values: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return values.isEmpty ? format : String(format: format, locale: Locale.current, arguments: values)
}

enum DateText {
    static var japaneseClock: Bool {
        Bundle.main.preferredLocalizations.first == "ja" && TimeZone.current.identifier == "Asia/Tokyo"
    }

    static func date(_ date: Date, includeYear: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        formatter.timeZone = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate(includeYear ? "yMMMdEEE" : "MMMdEEE")
        return formatter.string(from: date)
    }
}
