import SwiftUI
import UIKit

struct SocialPost: Identifiable {
    static var hashtags: String { L("#写真でひとこと #CaptionThis") }
    let id: String
    let image: UIImage
    let body: String

    static func body(for record: Record) -> String {
        record.text + "\n\n" + hashtags + "\n" + record.topic.link.absoluteString
    }

    @MainActor
    init(_ record: Record, photos: TopicPhotos = .shared) async throws {
        try await self.init(photos: photos, topic: record.topic, caption: record.text, id: record.id, body: Self.body(for: record))
    }

    @MainActor
    init(prompt topic: Topic, now: Date = Date(), photos: TopicPhotos = .shared) async throws {
        guard topic.release <= now else { throw Problem.future }
        try await self.init(photos: photos, topic: topic, caption: nil, id: "prompt-" + topic.id, body: topic.link.absoluteString)
    }

    @MainActor
    init(example: CaptionExample, now: Date = Date(), photos: TopicPhotos = .shared) async throws {
        let topic = CaptionExample.topic
        guard topic.release <= now else { throw Problem.future }
        let label = L("作例")
        let body = label + "\n" + example.text + "\n\n" + Self.hashtags + "\n" + topic.link.absoluteString
        try await self.init(photos: photos, topic: topic, caption: example.text, id: example.key, body: body, exampleLabel: label)
    }

    @MainActor
    private init(photos: TopicPhotos, topic: Topic, caption line: String?, id: String, body: String, exampleLabel: String? = nil) async throws {
        self.id = id
        self.body = body
        let photo: UIImage
        do { photo = try await photos.photo(for: topic).image }
        catch { throw Problem.connection }
        try Task.checkCancellation()
        image = try await Task.detached(priority: .userInitiated) {
            try Self.render(photo, topic: topic, line: line, exampleLabel: exampleLabel)
        }.value
        try Task.checkCancellation()
    }

    private static func render(_ photo: UIImage, topic: Topic, line: String?, exampleLabel: String?) throws -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let canvasHeight: CGFloat = line == nil ? 1014 : 1200
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: canvasHeight), format: format)
        let ink = UIColor(white: 0.095, alpha: 1)
        let caption = try line.map { try Self.typeset($0, color: ink) }
        return renderer.image { context in
            UIColor(red: 1, green: 0.994, blue: 0.978, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: canvasHeight))
            let ratio = min(1120 / photo.size.width, 840 / photo.size.height)
            let width = photo.size.width * ratio
            let height = photo.size.height * ratio
            photo.draw(in: CGRect(x: (1200 - width) / 2, y: 460 - height / 2, width: width, height: height))
            if let caption {
                caption.text.draw(with: caption.frame, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
            let ruleY = canvasHeight - 94
            UIColor(white: 0.82, alpha: 1).setFill()
            context.fill(CGRect(x: 40, y: ruleY, width: 1120, height: 2))
            if let brand = Brand.current, let logo = UIImage(named: "ShareLogo" + brand.rawValue) {
                let width: CGFloat = 358
                let height = width * logo.size.height / logo.size.width
                logo.draw(in: CGRect(x: 40, y: ruleY + (94 - height) / 2, width: width, height: height))
            } else {
                let name = L("写真でひとこと") as NSString
                let style: [NSAttributedString.Key: Any] = [.font: LineSeed.bold.uiFont(size: 48), .foregroundColor: ink]
                let height = name.size(withAttributes: style).height
                name.draw(at: CGPoint(x: 40, y: ruleY + (94 - height) / 2), withAttributes: style)
            }
            let mark = (exampleLabel.map { $0 + "   /   " } ?? "") + "No. " + topic.cardNumber
            let style: [NSAttributedString.Key: Any] = [.font: LineSeed.regular.uiFont(size: 27),
                                                        .foregroundColor: UIColor(white: 0.34, alpha: 1)]
            let size = (mark as NSString).size(withAttributes: style)
            (mark as NSString).draw(at: CGPoint(x: 1160 - size.width, y: ruleY + (94 - size.height) / 2), withAttributes: style)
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
                .font: LineSeed.bold.uiFont(size: CGFloat(size)), .paragraphStyle: paragraph,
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
