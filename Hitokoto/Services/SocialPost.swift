import SwiftUI
import UIKit

struct SocialPost: Identifiable {
    static let hashtags = "#写真でひとこと #PhotoHitokoto"
    let id: String
    let image: UIImage
    let body: String

    static func body(for record: Record) -> String {
        record.text + "\n\n" + hashtags
    }

    @MainActor
    init(_ record: Record) throws {
        id = record.id
        body = Self.body(for: record)
        guard let path = record.topic.imageURL?.path(), let photo = UIImage(contentsOfFile: path) else {
            throw Problem.artwork
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1200), format: format)
        let ink = UIColor(white: 0.095, alpha: 1)
        let vermilion = UIColor(red: 0.87, green: 0.22, blue: 0.10, alpha: 1)
        let caption = try Self.typeset(record.text, color: ink)
        image = renderer.image { context in
            UIColor(red: 1, green: 0.994, blue: 0.978, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1200))
            let ratio = min(1120 / photo.size.width, 840 / photo.size.height)
            let width = photo.size.width * ratio
            let height = photo.size.height * ratio
            photo.draw(in: CGRect(x: (1200 - width) / 2, y: 460 - height / 2, width: width, height: height))
            caption.text.draw(with: caption.frame, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            UIColor(white: 0.82, alpha: 1).setFill()
            context.fill(CGRect(x: 40, y: 1106, width: 1120, height: 2))
            vermilion.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 42, y: 1141, width: 23, height: 23))
            (Self.hashtags as NSString).draw(at: CGPoint(x: 81, y: 1134),
                withAttributes: [.font: UIFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: ink])
            let mark = "No. " + record.topic.cardNumber + "   /   " + L("AI生成写真")
            let style: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedDigitSystemFont(ofSize: 27, weight: .regular),
                                                        .foregroundColor: UIColor(white: 0.34, alpha: 1)]
            let size = (mark as NSString).size(withAttributes: style)
            (mark as NSString).draw(at: CGPoint(x: 1160 - size.width, y: 1136), withAttributes: style)
        }
    }

    static func typeset(_ text: String, color: UIColor) throws -> (text: NSAttributedString, frame: CGRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 4
        let maxWidth: CGFloat = 1100
        for size in stride(from: 72, through: 16, by: -2) {
            let string = NSAttributedString(string: text, attributes: [
                .font: UIFont.systemFont(ofSize: CGFloat(size), weight: .bold), .paragraphStyle: paragraph,
                .foregroundColor: color
            ])
            let bounds = string.boundingRect(with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                                             options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            let h = ceil(bounds.height)
            if h <= 198 && ceil(bounds.width) <= maxWidth {
                return (string, CGRect(x: 50, y: 993 - h / 2, width: maxWidth, height: h + 4))
            }
        }
        throw Problem.artwork
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let post: SocialPost

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [post.image, post.body], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
