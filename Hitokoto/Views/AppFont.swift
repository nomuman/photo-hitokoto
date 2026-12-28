import SwiftUI
import UIKit

enum LineSeed: String {
    case regular = "LINESeedJPApp_TTF-Regular"
    case bold = "LINESeedJPApp_TTF-Bold"

    func uiFont(size: CGFloat) -> UIFont {
        UIFont(name: rawValue, size: size) ?? .systemFont(ofSize: size, weight: self == .bold ? .bold : .regular)
    }

    @MainActor
    static func configureControls() {
        UINavigationBar.appearance().titleTextAttributes = [.font: bold.uiFont(size: 17)]
        for state in [UIControl.State.normal, .selected] {
            let face: LineSeed = state == .selected ? .bold : .regular
            UISegmentedControl.appearance().setTitleTextAttributes([.font: face.uiFont(size: 13)], for: state)
            UITabBarItem.appearance().setTitleTextAttributes([.font: face.uiFont(size: 11)], for: state)
        }
    }
}

extension Font {
    static let seedTitle = custom(LineSeed.bold.rawValue, size: 28, relativeTo: .title)
    static let seedTitle2 = custom(LineSeed.bold.rawValue, size: 22, relativeTo: .title2)
    static let seedTitle3 = custom(LineSeed.bold.rawValue, size: 20, relativeTo: .title3)
    static let seedHeadline = custom(LineSeed.bold.rawValue, size: 17, relativeTo: .headline)
    static let seedBody = custom(LineSeed.regular.rawValue, size: 17, relativeTo: .body)
    static let seedSubheadline = custom(LineSeed.regular.rawValue, size: 15, relativeTo: .subheadline)
    static let seedSubheadlineBold = custom(LineSeed.bold.rawValue, size: 15, relativeTo: .subheadline)
    static let seedFootnote = custom(LineSeed.regular.rawValue, size: 13, relativeTo: .footnote)
    static let seedFootnoteBold = custom(LineSeed.bold.rawValue, size: 13, relativeTo: .footnote)
    static let seedCaption = custom(LineSeed.regular.rawValue, size: 12, relativeTo: .caption)
    static let seedCaptionBold = custom(LineSeed.bold.rawValue, size: 12, relativeTo: .caption)
}
