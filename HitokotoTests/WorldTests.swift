import XCTest
import UIKit
import SwiftUI
@testable import Hitokoto

final class WorldTests: XCTestCase {
    private let photo = Topic(day: 0, slot: .evening)

    @MainActor
    func testReadingAnchorCompensatesOnlyForChangesAboveTheReaderWhileAtRest() {
        func row(_ height: CGFloat, top: CGFloat = 70, width: CGFloat = 335,
                 type: DynamicTypeSize = .large, origin: CGFloat = 0) -> ReadingRow {
            ReadingRow(size: CGSize(width: width, height: height), type: type,
                       viewport: CGRect(x: 0, y: -top, width: 375, height: 680), top: origin)
        }
        let anchor = ReadingAnchor()
        XCTAssertNil(anchor.adjust(from: row(90), to: row(140)))
        anchor.offset = 620
        XCTAssertNil(anchor.adjust(from: row(90, top: 300), to: row(140)))
        XCTAssertNil(anchor.adjust(from: row(90, top: -140), to: row(140)))
        XCTAssertNil(anchor.adjust(from: row(90), to: row(140, width: 320)))
        XCTAssertNil(anchor.adjust(from: row(90), to: row(140, type: .accessibility1)))
        anchor.scrolling = true
        XCTAssertNil(anchor.adjust(from: row(90), to: row(140)))
        anchor.scrolling = false
        XCTAssertEqual(anchor.adjust(from: row(90), to: row(250)), 780)
        XCTAssertEqual(anchor.adjust(from: row(90), to: row(135)), 825)
        XCTAssertEqual(anchor.adjust(from: row(135), to: row(90)), 780)
        anchor.offset = 12
        XCTAssertEqual(anchor.adjust(from: row(175), to: row(90)), 0)

        anchor.offset = 620
        XCTAssertNil(anchor.update("translated", row: row(90)))
        XCTAssertNil(anchor.update("reading", row: row(90, top: 300)))
        XCTAssertEqual(anchor.update("translated", row: row(250)), 780)
        XCTAssertNil(anchor.update("above", row: row(112)))
        XCTAssertNil(anchor.keep(["reading", "translated", "above"]))
        XCTAssertEqual(anchor.keep(["reading"]), 418)
        XCTAssertNil(anchor.keep(["reading"]))
        XCTAssertNil(anchor.update("gone", row: row(90)))
        XCTAssertNil(anchor.update("gone", row: row(90, top: -110)))
        XCTAssertNil(anchor.keep(["reading"]))
        XCTAssertNil(anchor.update("dragging", row: row(90)))
        anchor.scrolling = true
        XCTAssertNil(anchor.keep(["reading"]))
        XCTAssertEqual(anchor.offset, 418)

        anchor.scrolling = false
        XCTAssertNil(anchor.update("author", row: row(90, origin: 513)))
        anchor.preserve(from: ["author", "later"], to: ["first", "second", "author"])
        XCTAssertNil(anchor.keep(["first", "second", "author"]))
        XCTAssertEqual(anchor.update("author", row: row(90, origin: 775)), 680)
        XCTAssertNil(anchor.update("author", row: row(90, origin: 776)))
        anchor.preserve(from: ["first", "second", "author"], to: ["first", "author"])
        XCTAssertEqual(anchor.update("author", row: row(90, origin: 620)), 524)
        anchor.preserve(from: ["first", "author"], to: ["new", "first", "author"])
        anchor.scrolling = true
        XCTAssertNil(anchor.update("author", row: row(90, origin: 820)))
        XCTAssertEqual(anchor.offset, 524)
    }

    @MainActor
    func testSavedCaptionCanWrapAtEveryTextSize() {
        for width in [CGFloat(280), 335] {
            for size in DynamicTypeSize.allCases {
                func measure<Content: View>(_ view: Content) -> CGSize {
                    UIHostingController(rootView: view.dynamicTypeSize(size))
                        .sizeThatFits(in: CGSize(width: width, height: 10_000))
                }
                for value in ["散歩は経費で落ちますか", "Did you say\nthat every meeting could have been a walk?"] {
                    let full = measure(Text(verbatim: value).font(.seedTitle3).fixedSize(horizontal: false, vertical: true))
                    let answer = measure(AnswerText(value: value))
                    XCTAssertLessThanOrEqual(answer.width, width + 0.5, "\(width) \(size)")
                    XCTAssertGreaterThanOrEqual(answer.height, full.height - 0.5, "\(width) \(size)")
                    let language = Bundle.main.preferredLocalizations.first ?? "en"
                    let writing = !size.isAccessibilitySize && BoardMarker.supports(value, language: language)
                    for compact in [true, false] {
                        let font: Font = writing ? .custom(BoardMarker.name, size: compact ? 28 : 32, relativeTo: .title) : .title2.bold()
                        let text = measure(Text(verbatim: value).font(font).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24))
                        let board = measure(Whiteboard(text: value, compact: compact))
                        XCTAssertLessThanOrEqual(board.width, width + 0.5, "Board \(width) \(size)")
                        XCTAssertGreaterThanOrEqual(board.height, text.height + 82 - 0.5, "Board \(width) \(size) \(compact)")
                    }
                }
            }
        }
    }

    @MainActor
    func testDesignContrastInBothAppearances() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            func luminance(_ color: Color) throws -> Double {
                let resolved = UIColor(color).resolvedColor(with: traits)
                var r = CGFloat.zero, g = CGFloat.zero, b = CGFloat.zero, a = CGFloat.zero
                XCTAssertTrue(resolved.getRed(&r, green: &g, blue: &b, alpha: &a))
                XCTAssertEqual(a, 1)
                func linear(_ component: Double) -> Double {
                    component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
                }
                return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            }
            func ratio(_ foreground: Color, _ background: Color) throws -> Double {
                let f = try luminance(foreground)
                let b = try luminance(background)
                return (max(f, b) + 0.05) / (min(f, b) + 0.05)
            }
            for ink in [Color.ink, .softInk, .mainInk, .secondaryInk, .tertiaryInk, .warningInk] {
                XCTAssertGreaterThanOrEqual(try ratio(ink, .paper), 4.5, "\(ink) on \(style)")
            }
            for rule in [Color.mainRule, .secondaryRule] {
                XCTAssertGreaterThanOrEqual(try ratio(rule, .paper), 3)
            }
            XCTAssertGreaterThanOrEqual(try ratio(.faceInk, .tertiaryFill), 4.5)
            XCTAssertGreaterThanOrEqual(try ratio(.softInk, .surface), 4.5)
        }
    }

    @MainActor
    func testBlenderIconColorsFollowTheDesignSystem() throws {
        let colors: [String: [Color]] = [
            "Gear": [.softInk, .ink, .paper], "Lock": [.softInk],
            "Pencil": [.mainRule, .mainInk], "Morning": [.secondaryRule], "Evening": [.secondaryRule],
            "Photo": [.secondaryRule], "Talk": [.secondaryInk], "Album": [.secondaryInk],
            "PhotoIdle": [.ink], "TalkIdle": [.ink], "AlbumIdle": [.ink],
            "Chosen": [.secondaryInk], "Smile": [.faceInk], "Clear": [.softInk],
            "Laugh": [.faceInk, .tertiaryFill], "LaughMotion": [.faceInk, .tertiaryFill, .tertiaryInk],
            "Medal": [.tertiaryFill, .tertiaryInk, .faceInk],
            "Hint": [.tertiaryFill, .tertiaryInk, .faceInk, .ink, .softInk],
            "Sound": [.secondaryInk, .ink], "Muted": [.softInk, .ink, .warningInk],
            "Trash": [.warningInk], "Alert": [.warningInk], "Offline": [.softInk, .warningInk],
            "Book": [.paper, .secondaryInk], "Copy": [.secondaryInk, .softInk], "Check": [.secondaryInk],
            "Clock": [.softInk], "Stopwatch": [.softInk], "Help": [.secondaryInk],
            "People": [.secondaryInk, .secondaryRule], "Group": [.secondaryInk, .secondaryRule],
            "PhoneLock": [.softInk, .paper], "PhotoError": [.softInk, .paper, .warningInk],
            "Translate": [.secondaryInk, .softInk]
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for (name, expected) in colors {
                let image = try XCTUnwrap(UIImage(named: "Pin" + name, in: .main, compatibleWith: traits))
                let bitmap = try XCTUnwrap(image.cgImage)
                let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
                let context = try XCTUnwrap(CGContext(data: nil, width: bitmap.width, height: bitmap.height,
                                                      bitsPerComponent: 8, bytesPerRow: bitmap.width * 4, space: space,
                                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(bitmap, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height))
                let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
                for color in expected {
                    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
                    XCTAssertTrue(UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: nil))
                    let rgb = [r, g, b].map { Int(($0 * 255).rounded()) }
                    let matches = stride(from: 0, to: bitmap.width * bitmap.height * 4, by: 4).filter { i in
                        bytes[i + 3] == 255 && rgb.indices.allSatisfy { channel in
                            abs(Int(bytes[i + channel]) - rgb[channel]) <= 1
                        }
                    }
                    XCTAssertGreaterThan(matches.count, 2, "\(name) / \(style) / \(rgb)")
                }
            }
        }
    }

    @MainActor
    func testLaughFramesAreIsolatedAndSettleOnTheSelectedFace() throws {
        let edge = 60
        func pixels(_ view: some View, _ direction: LayoutDirection) throws -> [UInt8] {
            let renderer = ImageRenderer(content: view.environment(\.layoutDirection, direction))
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(image.width, edge)
            XCTAssertEqual(image.height, edge)
            let context = try XCTUnwrap(CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8,
                                                   bytesPerRow: edge * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: edge, height: edge))
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return Array(UnsafeBufferPointer(start: bytes, count: edge * edge * 4))
        }

        let rest = try pixels(Image(.pinLaugh).resizable().frame(width: 30, height: 30), .leftToRight)
        for i in 0..<LaughMotion.count {
            let frame = LaughMotion(index: i, edge: 30)
            let rgba = try pixels(frame, .leftToRight)
            XCTAssertEqual(rgba == (try pixels(frame, .rightToLeft)), true, "Frame \(i)")
            let opaque = stride(from: 3, to: rgba.count, by: 4).filter { rgba[$0] > 240 }
            XCTAssertGreaterThan(opaque.count, edge * edge / 2)
            XCTAssertTrue(opaque.allSatisfy { offset in
                let x = (offset / 4) % edge
                let y = (offset / 4) / edge
                return x > 0 && x < edge - 1 && y > 0 && y < edge - 1
            }, "Frame \(i)")
            let difference = zip(rgba, rest).filter { abs(Int($0) - Int($1)) > 25 }.count
            if i == 0 { XCTAssertGreaterThan(difference, 200) }
            if i == LaughMotion.count - 1 { XCTAssertLessThan(difference, 100) }
        }
    }

    @MainActor
    func testWritingAndFeedbackOnlyFollowCompletedActions() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = JournalFile(directory: dir)
        let model = Notebook(file: file)
        model.compose(Topic(day: 364999, slot: .evening))
        XCTAssertFalse(model.isWriting)
        model.compose(photo)
        XCTAssertTrue(model.isWriting)
        model.page = nil
        XCTAssertFalse(model.isWriting)
        XCTAssertEqual(model.successCount, 0)
        try await model.save("Test", for: photo, publish: false)
        XCTAssertEqual(model.successCount, 1)
        XCTAssertEqual(model.reactionCount, 0)
        model.toggleExampleReaction(.tail)
        XCTAssertTrue(try file.load().favoriteExamples?.contains(CaptionExample.tail.key) == true)
        XCTAssertEqual(model.reactionCount, 1)
        model.toggleExampleReaction(.tail)
        XCTAssertTrue(try file.load().favoriteExamples?.isEmpty == true)
        XCTAssertEqual(model.reactionCount, 1)
        model.toggleExampleReaction(.meeting)
        XCTAssertEqual(model.reactionCount, 2)
        XCTAssertEqual(model.successCount, 1)
        let reopened = Notebook(file: file)
        XCTAssertEqual(reopened.reactionCount, 0)
        XCTAssertEqual(reopened.successCount, 0)
        try FileManager.default.removeItem(at: dir)
        try Data().write(to: dir)
        reopened.toggleExampleReaction(.tail)
        XCTAssertNotNil(reopened.message)
        XCTAssertEqual(reopened.reactionCount, 0)
        XCTAssertFalse(reopened.journal.favoriteExamples?.contains(CaptionExample.tail.key) == true)
    }

    @MainActor
    func testLongPublishTitlesFitNarrowScreensWithLargeText() throws {
        for code in ["de", "id"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: code, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let title = bundle.localizedString(forKey: "公開する", value: nil, table: nil)
            XCTAssertNotEqual(title, "公開する", code)
            for size in [DynamicTypeSize.accessibility3, .accessibility4, .accessibility5] {
                func height<Label: View>(_ label: Label) throws -> CGFloat {
                    let button = Button(action: {}) { label }
                        .buttonStyle(ActionStyle(level: .main))
                        .frame(width: 375 - 2 * LayoutScale.margin)
                        .dynamicTypeSize(size)
                        .environment(\.locale, Locale(identifier: code))
                    return try XCTUnwrap(ImageRenderer(content: button).uiImage).size.height
                }

                let actual = try height(PublishTitle(title: title))
                let standard = try height(Text(verbatim: title).fixedSize())
                let compact = try height(Text(verbatim: title).font(.seedFootnoteBold).fixedSize())
                XCTAssertGreaterThanOrEqual(actual, compact, "\(code) \(size)")
                XCTAssertLessThanOrEqual(actual, standard, "\(code) \(size)")
            }
        }
    }

    @MainActor
    func testLaunchArtworkAndLocalizedNames() throws {
        let frames = try XCTUnwrap(LaunchFrames())
        XCTAssertEqual(LaunchFrames.count, 30)
        func pixels(_ view: some View) throws -> Data {
            let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
            XCTAssertEqual(image.width, 384)
            XCTAssertEqual(image.height, 384)
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(data: nil, width: 384, height: 384, bitsPerComponent: 8,
                                                 bytesPerRow: 384 * 4, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 384, height: 384))
            return Data(bytes: try XCTUnwrap(context.data), count: 384 * 384 * 4)
        }
        XCTAssertTrue([CGImageAlphaInfo.premultipliedFirst, .premultipliedLast, .first, .last].contains(frames.sheet.alphaInfo))
        for index in 0..<LaunchFrames.count {
            try autoreleasepool {
                let area = CGRect(x: index % 6 * 384, y: index / 6 * 384, width: 384, height: 384)
                let frame = try XCTUnwrap(frames.sheet.cropping(to: area))
                let original = Image(decorative: frame, scale: 2).resizable().frame(width: 384, height: 384)
                let expected = try pixels(original)
                for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                    let view = frames.frame(at: index, side: 384).environment(\.layoutDirection, direction)
                    let result = try pixels(view)
                    XCTAssertTrue(result == expected, "Frame \(index), \(direction)")
                }
            }
        }
        for (brand, title) in [(Brand.ja, "写真でひとこと"), (.en, "Caption This!")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: brand.rawValue.lowercased(), ofType: "lproj"))
            let localized = try XCTUnwrap(Bundle(path: path))
            for table in ["InfoPlist", "Localizable"] {
                let key = table == "InfoPlist" ? "CFBundleDisplayName" : "写真でひとこと"
                XCTAssertEqual(localized.localizedString(forKey: key, value: "missing", table: table), title)
            }
            let light = UITraitCollection(userInterfaceStyle: .light)
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            let wordmark = "Wordmark" + brand.rawValue
            let day = try XCTUnwrap(UIImage(named: wordmark, in: .main, compatibleWith: light))
            let night = try XCTUnwrap(UIImage(named: wordmark, in: .main, compatibleWith: dark))
            XCTAssertEqual(day.size, night.size)
            XCTAssertNotEqual(day.pngData(), night.pngData())
            XCTAssertEqual(UIImage(named: "ShareLogo" + brand.rawValue)?.cgImage?.width, 358)
        }
    }

    func testLimitAndMalformedRequestDescribeDifferentProblems() {
        XCTAssertEqual(ServerFailure(error: "length").localizedDescription, Problem.length.localizedDescription)
        XCTAssertNotEqual(ServerFailure(error: "invalid").localizedDescription, Problem.invalid.localizedDescription)
        XCTAssertNotEqual(ServerFailure(error: "invalid").localizedDescription, Problem.length.localizedDescription)
    }

    func testOnlyPeopleWithOldGroupsSeeTheExtraWarningOnFullDeletion() {
        let notice = L("以前の「輪」からも抜け、自分の投稿と「笑った」を削除します。自分が作った輪は閉じ、全員の投稿が消えます。")
        XCTAssertFalse(Notebook.Erasure.all.details(hasLegacy: false).contains(notice))
        XCTAssertTrue(Notebook.Erasure.all.details(hasLegacy: true).contains(notice))
        XCTAssertFalse(Notebook.Erasure.world.details(hasLegacy: true).contains(notice))
    }

    func testCanonicalPhotoDatesAndArrivalAcrossTimeZones() {
        for day in [0, 1, 31, 60, 67, 94, 403, 900] {
            for slot in Slot.allCases {
                let target = Topic(day: day, slot: slot)
                XCTAssertEqual(Topic(dayKey: target.dayKey, slot: slot), target)
                XCTAssertEqual(Topic.latest(at: target.release), target)
            }
        }
        for invalid in ["2026-12-25", "2026-12-99", "2027-02-29", "2027-2-02", "0000-00-00"] {
            XCTAssertNil(Topic(dayKey: invalid, slot: .morning))
        }
    }

    func testPostBodyHasOriginalTextAndNoNamesOrMetadata() throws {
        var book = Journal()
        book.nickname = "Private name"
        book.drafts["0.9"] = "Another private draft"
        let record = try book.save("散歩の件、持ち帰ります。", for: photo, at: photo.release)
        let ticket = Publication().ticket
        let data = try JSONEncoder().encode(Command.publish(record, ticket: ticket))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(["action", "ticket", "day", "slot", "message"]))
        XCTAssertEqual(object["message"] as? String, record.text)
        XCTAssertNotEqual(object["ticket"] as? String, record.id)
        let optedIn = try JSONEncoder().encode(Command.publish(record, ticket: ticket, showFlag: true))
        let flagged = try XCTUnwrap(JSONSerialization.jsonObject(with: optedIn) as? [String: Any])
        XCTAssertEqual(Set(flagged.keys), Set(object.keys).union(["showFlag"]))
        XCTAssertEqual(flagged["showFlag"] as? Bool, true)
        let remove = Command(action: .removeFlag, ticket: ticket)
        XCTAssertFalse(remove.compatibleWithV2)
        let removal = try JSONEncoder().encode(remove)
        XCTAssertEqual(try JSONDecoder().decode([String:String].self, from: removal), ["action":"removeFlag", "ticket":ticket])
        let read = try JSONEncoder().encode(Command.page(for: nil, before: nil))
        XCTAssertEqual(try JSONDecoder().decode([String:String].self, from: read), ["action":"feed"])
    }

    func testPostFlagsUseNetworkCodesAndReadersLanguage() throws {
        let japan = try XCTUnwrap(PostFlag("JP"))
        XCTAssertEqual(japan.emoji, "🇯🇵")
        XCTAssertEqual(japan.name(in: .init(identifier: "ja")), "日本")
        XCTAssertEqual(japan.name(in: .init(identifier: "en")), "Japan")
        XCTAssertEqual(japan.name(in: .init(identifier: "vi")), "Nhật Bản")
        XCTAssertEqual(PostFlag("TH")?.emoji, "🇹🇭")
        XCTAssertEqual(PostFlag("VN")?.emoji, "🇻🇳")
        for code in ["", "ZZ", "XX", "T1", "EU", "UN", "UK", "AA", "jp", "JP ", "JP\n", "🇯🇵", "日本", "JPN"] {
            XCTAssertNil(PostFlag(code), code)
        }
        let json = #"{"id":"a","author":"b","day":"2026-12-27","slot":9,"message":"こんにちは","laughs":0,"reacted":false,"best":false}"#
        for suffix in ["", #","country":null"#, #","country":"XX""#, #","country":"JP""#] {
            let post = try JSONDecoder().decode(WorldPost.self, from: Data((json.dropLast() + suffix + "}").utf8))
            XCTAssertEqual(post.flag, suffix.contains("JP") ? japan : nil)
            XCTAssertEqual(post.message, "こんにちは")
        }
    }

    func testOnlyConfirmedPublicationUnlocksTheExactDayAndSlot() throws {
        func post(_ topic: Topic) -> WorldPost {
            WorldPost(id: topic.id, author: "someone", ticket: nil, day: topic.dayKey, slot: topic.slot,
                      message: "Hello", laughs: 2, reacted: false, best: true)
        }
        let morning = photo.other(.morning)
        let nextYear = Topic(day: 365, slot: .evening)
        var book = Journal()
        book.drafts[photo.id] = "Draft"
        XCTAssertFalse(post(photo).visible(in: book))
        let record = try book.save("Private", for: photo, at: photo.release)
        XCTAssertFalse(post(photo).visible(in: book))
        for state in [Publication.State.pending, .held, .removing] {
            try book.setPublication(Publication(state: state, post: UUID().uuidString), for: record)
            XCTAssertFalse(post(photo).visible(in: book))
        }
        for id in [nil, "", "invalid"] {
            try book.setPublication(Publication(state: .visible, post: id), for: record)
            XCTAssertFalse(post(photo).visible(in: book))
            XCTAssertEqual(book.answers(for: photo).first?.visibility, L("公開状態を確認"))
        }
        try book.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        XCTAssertTrue(post(photo).visible(in: book))
        XCTAssertFalse(post(morning).visible(in: book))
        XCTAssertFalse(post(Topic(day: 1, slot: .evening)).visible(in: book))
        XCTAssertFalse(post(nextYear).visible(in: book))
        try book.setPublication(nil, for: record)
        XCTAssertFalse(post(photo).visible(in: book))
        try book.delete(record)
        XCTAssertFalse(post(photo).visible(in: book))
    }

    func testIndividualHidingAndBlockingApplyToWinnersToo() throws {
        let item = WorldPost(id: "post", author: "someone", ticket: nil, day: photo.dayKey, slot: .evening,
                             message: "Hello", laughs: 2, reacted: true, best: true)
        var book = Journal()
        let record = try book.save("Shared", for: photo, at: photo.release)
        try book.setPublication(Publication(state: .visible, post: UUID().uuidString), for: record)
        XCTAssertTrue(item.visible(in: book))
        XCTAssertFalse(item.mine)
        XCTAssertEqual(item.topic, photo)
        book.hidden.insert("post")
        XCTAssertFalse(item.visible(in: book))
        book.hidden.removeAll()
        book.blocked[item.author] = "one"
        XCTAssertFalse(item.visible(in: book))
        book.blocked.removeAll()
        XCTAssertTrue(item.visible(in: book))
    }

    func testLineSeedFontsAreRegistered() throws {
        for face in [LineSeed.regular, .bold] {
            XCTAssertEqual(face.uiFont(size: 17).fontName, face.rawValue)
        }
        let layout = try SocialPost.typeset("写真でひとこと", color: .black)
        let font = try XCTUnwrap(layout.text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        XCTAssertEqual(font.fontName, LineSeed.bold.rawValue)
    }

    @MainActor
    func testArtworkContainsCaptionAndHashtagsAndNoPrivateMetadata() async throws {
        let photos = try PhotoFixtures.store(self)
        for (index, text) in ["散歩の件、持ち帰ります。","This meeting could have been a walk.",
                              String(repeating: "語", count: 60), String(repeating: "👨‍👩‍👧‍👦", count: 60),
                              String(repeating: "W", count: 60), "لا يمكنني حضور الاجتماع، حان وقت المشي.",
                              "การประชุมนี้น่าจะพาไปเดินเล่นมากกว่า", "Tôi chỉ nhận lương bằng bánh quy."].enumerated() {
            var book = Journal()
            book.nickname = "Secret"
            let record = try book.save(text, for: photo, at: photo.release)
            let post = try await SocialPost(record, photos: photos)
            XCTAssertEqual(post.image.size, CGSize(width: 1200, height: 1200))
            XCTAssertEqual(post.image.scale, 1)
            XCTAssertEqual(post.body, text + "\n\n" + SocialPost.hashtags + "\n" + photo.link.absoluteString)
            XCTAssertFalse(post.body.contains(record.id))
            XCTAssertFalse(post.body.contains(book.nickname))
            XCTAssertNil(book.answers(for: photo).first?.publication)
            let layout = try SocialPost.typeset(text, color: .black)
            XCTAssertEqual(layout.text.string, text)
            XCTAssertGreaterThan(layout.frame.minY, 880)
            XCTAssertLessThan(layout.frame.maxY, 1106)
            let attachment = XCTAttachment(image: post.image)
            attachment.lifetime = .keepAlways
            attachment.name = "SNS-\(index)"
            add(attachment)
        }
    }

    @MainActor
    func testOfflineFeedDoesNotCountAsAnEmptyPage() async throws {
        let api = WorldAPI(account: UUID().uuidString, base: URL(string: "http://127.0.0.1:1")!)
        let timeline = Timeline()
        var journal = Journal()
        let saved = try journal.save("Private", for: photo, at: photo.release)
        timeline.setPublications(Set(journal.published.map(\.topic)))
        await timeline.load(api)
        XCTAssertNil(timeline.error)
        XCTAssertFalse(timeline.hasLoadedPage)
        try journal.setPublication(Publication(state: .visible, post: UUID().uuidString), for: saved)
        timeline.setPublications(Set(journal.published.map(\.topic)))
        await timeline.load(api)
        XCTAssertNotNil(timeline.error)
        XCTAssertFalse(timeline.hasLoadedPage)
    }

    @MainActor
    func testOfflinePrivateJournalDoesNotNeedAKeyOrMakeItPublic() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let account = UUID().uuidString
        let api = WorldAPI(account: account, base: URL(string: "http://127.0.0.1:1")!)
        let model = Notebook(file: JournalFile(directory: dir), api: api, moderator: CaptionModerator { _ in .allow })
        try await model.save("Private", for: photo, publish: false)
        let record = try XCTUnwrap(model.journal.answers(for: photo).first)
        let hasIdentity = await api.hasIdentity()
        XCTAssertFalse(hasIdentity)
        XCTAssertNil(record.publication)
        try await model.delete(record)
        XCTAssertTrue(model.journal.records.isEmpty)
        do {
            try await model.save("Public attempt", for: photo, publish: true)
            XCTFail("Offline publish must not confirm delivery")
        } catch Problem.unknownPublication {}
        let reopened = Notebook(file: model.file, api: api)
        let item = try XCTUnwrap(reopened.journal.answers(for: photo).first)
        XCTAssertEqual(item.text, "Public attempt")
        XCTAssertEqual(item.publication?.state, .pending)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        do {
            try await reopened.makePrivate(item)
            XCTFail("Offline withdrawal must not confirm removal")
        } catch Problem.connection {}
        XCTAssertEqual(reopened.journal.answers(for: photo).first?.publication?.state, .removing)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        do {
            try await reopened.delete(item)
            XCTFail("A missing receipt must preserve the local copy")
        } catch Problem.connection {}
        XCTAssertEqual(try model.file.load().answers(for: photo).first?.text, "Public attempt")
        try await api.clearIdentity()
    }

    @MainActor
    func testPrivateSaveStaysLockedOfflineAndAfterRelaunch() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let api = WorldAPI(account: UUID().uuidString, base: URL(string: "http://127.0.0.1:1")!)
        let model = Notebook(file: JournalFile(directory: dir), api: api)
        await model.loadWorld(force: true)
        XCTAssertNil(model.timeline.error)
        try await model.save("Private", for: photo, publish: false)
        let reopened = Notebook(file: model.file, api: api)
        reopened.showWorld(photo.other(.morning))
        await reopened.loadWorld(force: true)
        XCTAssertNil(reopened.timeline.error)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        reopened.showWorld(photo)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        await reopened.loadWorld(force: true)
        XCTAssertNil(reopened.timeline.error)
        reopened.showWorld(nil)
        XCTAssertFalse(reopened.timeline.canRead(in: reopened.journal))
        await reopened.loadWorld(force: true)
        XCTAssertNil(reopened.timeline.error)
        XCTAssertEqual(reopened.journal.answers(for: photo).first?.text, "Private")
        let hasIdentity = await api.hasIdentity()
        XCTAssertFalse(hasIdentity)
    }

    #if HITOKOTO_LOCAL_WORLD && DEBUG && targetEnvironment(simulator)
    @MainActor
    private func localNotebook(moderator: CaptionModerator = CaptionModerator { _ in .allow }) throws -> Notebook {
        guard WorldAPI.service.host == "127.0.0.1" else { throw Problem.connection }
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let api = WorldAPI(account: UUID().uuidString)
        addTeardownBlock {
            defer { try? FileManager.default.removeItem(at: dir) }
            if await api.hasIdentity() {
                let result: Receipt = try await api.send(Command(action: .erase))
                XCTAssertTrue(result.ok)
                try await api.clearIdentity()
            }
        }
        return Notebook(file: JournalFile(directory: dir), api: api, moderator: moderator)
    }

    @MainActor
    func testOnlyTheChosenPostHasAFlagAndRemovingItKeepsTheReaction() async throws {
        let author = try localNotebook()
        let reader = try localNotebook()
        try await author.save("With a flag", for: photo, publish: true, showFlag: true)
        try await author.save("Second answer", for: photo, publish: true)
        try await reader.save("My answer", for: photo, publish: true)
        let records = try author.file.load().answers(for: photo)
        let flaggedID = try XCTUnwrap(records.first { $0.text == "With a flag" }?.publication?.post)
        let plainID = try XCTUnwrap(records.first { $0.text == "Second answer" }?.publication?.post)
        reader.showWorld(photo)
        await reader.loadWorld()
        let post = try XCTUnwrap(reader.timeline.posts.first { $0.id == flaggedID })
        let plain = try XCTUnwrap(reader.timeline.posts.first { $0.id == plainID })
        XCTAssertNil(plain.flag)
        XCTAssertNotNil(post.flag)
        XCTAssertNil(post.ticket)
        let previousSaves = reader.successCount
        XCTAssertEqual(reader.reactionCount, 0)
        try await reader.laugh(post)
        XCTAssertEqual(reader.reactionCount, 1)
        XCTAssertEqual(reader.successCount, previousSaves)
        author.showWorld(photo)
        await author.loadWorld()
        await author.feedback.load(author.api)
        let own = try XCTUnwrap(author.timeline.posts.first { $0.id == flaggedID })
        XCTAssertEqual(own.flag, post.flag)
        XCTAssertEqual(author.feedback.posts.first?.flag, post.flag)
        try await author.removeFlag(own)
        for list in [author.timeline, author.feedback] {
            let updated = try XCTUnwrap(list.posts.first { $0.id == flaggedID })
            XCTAssertNil(updated.country)
            XCTAssertEqual(updated.laughs, 1)
        }
        await reader.loadWorld(force: true)
        let updated = try XCTUnwrap(reader.timeline.posts.first { $0.id == flaggedID })
        XCTAssertNil(updated.country)
        XCTAssertEqual(updated.message, post.message)
        XCTAssertTrue(updated.reacted)
        XCTAssertEqual(try author.file.load().answers(for: photo), records)
    }

    @MainActor
    func testMultiplePostsRemainIndependentAcrossWithdrawalAndDeletion() async throws {
        let author = try localNotebook()
        try await author.save("First", for: photo, publish: true)
        try await author.save("Second", for: photo, publish: true)
        try await author.save("Private", for: photo, publish: false)
        let answers = try author.file.load().answers(for: photo)
        XCTAssertEqual(answers.map(\.text), ["Private", "Second", "First"])
        author.showWorld(photo)
        await author.loadWorld()
        let first = try XCTUnwrap(author.timeline.posts.first { $0.ticket == answers[2].publication?.ticket })
        try await author.withdraw(first)
        XCTAssertNil(author.journal.records[answers[2].id]?.publication)
        XCTAssertEqual(author.journal.records[answers[1].id], answers[1])
        XCTAssertTrue(author.timeline.canRead(in: author.journal))
        try await author.delete(answers[1])
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        XCTAssertTrue(author.timeline.posts.isEmpty)
        XCTAssertEqual(try author.file.load().answers(for: photo).map(\.text), ["Private", "First"])
    }

    @MainActor
    func testWorldLocksOnWithdrawalEvenWhenTheCaptionRemainsOnDevice() async throws {
        let author = try localNotebook()
        let viewer = try localNotebook()
        let morning = photo.other(.morning)
        try await author.save("Earlier", for: morning, publish: true)
        try await author.save("Later", for: photo, publish: true)
        try await viewer.save("Only me", for: morning, publish: false)
        viewer.timeline.select(nil)
        await viewer.loadWorld()
        XCTAssertTrue(viewer.timeline.posts.isEmpty)
        let initial = try XCTUnwrap(viewer.journal.answers(for: morning).first)
        try await viewer.publish(initial)
        await viewer.loadWorld()
        XCTAssertNil(viewer.timeline.error)
        let postID = try XCTUnwrap(author.journal.answers(for: morning).first?.publication?.post)
        let post = try XCTUnwrap(viewer.timeline.posts.first { $0.id == postID })
        XCTAssertEqual(post.message, "Earlier")
        XCTAssertTrue(viewer.timeline.posts.allSatisfy { $0.topic == morning })
        XCTAssertEqual(viewer.timeline.lockedTopics.filter { $0 == photo }.count, 1)
        try await viewer.makePrivate(try XCTUnwrap(viewer.journal.answers(for: morning).first))
        XCTAssertEqual(viewer.journal.answers(for: morning).first?.text, "Only me")
        XCTAssertFalse(viewer.timeline.canRead(in: viewer.journal))
        XCTAssertTrue(viewer.timeline.posts.isEmpty)
        do {
            try await viewer.laugh(post)
            XCTFail("A withdrawn answer must no longer allow reactions")
        } catch Problem.changed {}
        do {
            try await viewer.report(post, reason: .spam)
            XCTFail("A withdrawn answer must no longer allow reports")
        } catch Problem.changed {}
        try await viewer.publish(initial)
        await viewer.loadWorld()
        XCTAssertTrue(viewer.timeline.posts.contains { $0.id == postID })
        try await viewer.delete(try XCTUnwrap(viewer.journal.answers(for: morning).first))
        XCTAssertTrue(viewer.timeline.posts.isEmpty)
        XCTAssertFalse(viewer.timeline.canRead(in: viewer.journal))
    }

    @MainActor
    func testStatusRecheckReplacesADeniedFeedEvenWhenThePostIDHasNotChanged() async throws {
        let author = try localNotebook()
        let restricted = try localNotebook()
        try await author.save("Published", for: photo, publish: true)
        try await restricted.save("Different slot", for: photo.other(.morning), publish: true)
        let record = try XCTUnwrap(author.journal.answers(for: photo).first)
        author.showWorld(photo)
        await author.timeline.load(restricted.api)
        XCTAssertEqual(author.timeline.lockedTopics, [photo])
        XCTAssertTrue(author.timeline.posts.isEmpty)
        XCTAssertFalse(author.timeline.showsPublished(record))
        XCTAssertEqual(author.timeline.visibilityLabel(for: record), L("公開状態を確認"))
        try await author.check(record)
        await author.loadWorld()
        XCTAssertTrue(author.timeline.lockedTopics.isEmpty)
        XCTAssertTrue(author.timeline.showsPublished(record))
        XCTAssertEqual(author.timeline.visibilityLabel(for: record), L("公開中"))
        XCTAssertTrue(author.timeline.posts.contains { $0.id == record.publication?.post && $0.mine })
    }

    @MainActor
    func testTwoReadersPublishLaughRetractReportAndEraseOnLocalWorker() async throws {
        let rejected = "Free gift " + UUID().uuidString.prefix(8)
        let author = try localNotebook(moderator: CaptionModerator { $0 == rejected ? .block(.spam) : .uncertain })
        let reader = try localNotebook()
        author.showWorld(photo)
        try author.change { $0.drafts[photo.id] = rejected }
        do {
            try await author.save(rejected, for: photo, publish: true)
            XCTFail("A rejected post must remain a draft")
        } catch CaptionModerator.Rejection.spam {}
        XCTAssertEqual(author.journal.drafts[photo.id], rejected)
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        let hasWriterIdentity = await author.api.hasIdentity()
        XCTAssertFalse(hasWriterIdentity)
        let message = rejected + " for the cat"
        try await author.save(message, for: photo, publish: false)
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        await author.loadWorld()
        XCTAssertTrue(author.timeline.posts.isEmpty)
        let hasReadIdentity = await author.api.hasIdentity()
        XCTAssertFalse(hasReadIdentity)
        let initial = try XCTUnwrap(author.journal.answers(for: photo).first)
        try await reader.save("Reader", for: photo, publish: true)
        reader.timeline.select(photo)
        XCTAssertFalse(reader.timeline.hasLoadedPage)
        await reader.loadWorld()
        XCTAssertNil(reader.timeline.error)
        let readerIdentity = await reader.api.hasIdentity()
        XCTAssertTrue(readerIdentity)
        XCTAssertTrue(reader.timeline.posts.contains { $0.mine })
        XCTAssertTrue(reader.timeline.hasLoadedPage)
        XCTAssertFalse(reader.timeline.posts.contains { $0.message == rejected || $0.message == message })
        try await author.publish(initial)
        let published = try XCTUnwrap(author.journal.answers(for: photo).first)
        XCTAssertEqual(published.publication?.state, .visible)
        try await author.check(published)
        author.timeline.select(nil)
        await author.loadWorld()
        await reader.loadWorld()
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == published.publication?.post })
        await reader.loadWorld(force: true)
        let post = try XCTUnwrap(reader.timeline.posts.first { $0.id == published.publication?.post })
        XCTAssertEqual(post.message, message)
        XCTAssertFalse(reader.timeline.posts.contains { $0.message == rejected })
        XCTAssertTrue(author.timeline.posts.contains { $0.id == post.id && $0.mine })
        XCTAssertFalse(post.mine)
        let previousSaves = reader.successCount
        XCTAssertEqual(reader.reactionCount, 0)
        try await reader.laugh(post)
        XCTAssertEqual(reader.reactionCount, 1)
        XCTAssertEqual(reader.successCount, previousSaves)
        XCTAssertTrue(reader.timeline.posts.contains { $0.id == post.id && $0.reacted && $0.laughs == 1 })
        try await author.makePrivate(published)
        XCTAssertNil(author.journal.answers(for: photo).first?.publication)
        XCTAssertEqual(author.journal.answers(for: photo).first?.text, message)
        XCTAssertFalse(author.timeline.posts.contains { $0.id == post.id })
        await reader.loadWorld(force: true)
        XCTAssertFalse(reader.timeline.posts.contains { $0.id == post.id })
        try await author.publish(initial)
        await reader.loadWorld(force: true)
        let repost = try XCTUnwrap(reader.timeline.posts.first { $0.id == author.journal.answers(for: photo).first?.publication?.post })
        author.showWorld(photo)
        await author.loadWorld()
        let cached = try XCTUnwrap(author.timeline.posts.first { $0.id == reader.journal.answers(for: photo).first?.publication?.post })
        try await reader.report(repost, reason: .other)
        do {
            try await author.laugh(cached)
            XCTFail("The server must reject stale access after a hold")
        } catch let failure as ServerFailure {
            XCTAssertEqual(failure.error, "locked")
        }
        XCTAssertTrue(author.timeline.posts.isEmpty)
        await author.loadWorld(force: true)
        XCTAssertTrue(author.timeline.posts.isEmpty)
        XCTAssertEqual(author.timeline.lockedTopics, [photo])
        try await author.check(try XCTUnwrap(author.journal.answers(for: photo).first))
        XCTAssertEqual(author.journal.answers(for: photo).first?.publication?.state, .held)
        let held = try XCTUnwrap(author.journal.answers(for: photo).first)
        XCTAssertEqual(author.timeline.visibilityLabel(for: held), L("公開停止中"))
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        XCTAssertTrue(author.timeline.posts.isEmpty)
        try await author.erase(.world)
        XCTAssertEqual(author.journal.answers(for: photo).first?.text, message)
        XCTAssertNil(author.journal.answers(for: photo).first?.publication)
        XCTAssertFalse(author.timeline.canRead(in: author.journal))
        try await reader.erase(.all)
        XCTAssertFalse(reader.timeline.canRead(in: reader.journal))
        XCTAssertTrue(reader.timeline.posts.isEmpty)
    }
    #endif
}
