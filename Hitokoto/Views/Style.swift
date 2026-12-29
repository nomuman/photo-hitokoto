import SwiftUI

extension Color {
    static let paper = adaptive(0xFDFCF9, 0x151514)
    static let ink = adaptive(0x21201D, 0xF6F4EE)
    static let softInk = adaptive(0x686761, 0xB8B6B1)
    static let surface = adaptive(0xF1F0EB, 0x272726)
    static let mainInk = adaptive(0xB3321E, 0xFF9177)
    static let mainRule = adaptive(0xDA381C, 0xFF866E)
    static let secondaryInk = adaptive(0x08688F, 0x75D1F9)
    static let secondaryRule = adaptive(0x0879AA, 0x47BDF2)
    static let tertiaryInk = adaptive(0x865700, 0xFFCB51)
    static let tertiaryFill = Color(hex: 0xFFBC0E)
    static let faceInk = Color(hex: 0x231F20)
    static let warningInk = adaptive(0xA9183A, 0xFF92A6)

    private init(hex: Int) {
        self.init(uiColor: Self.rgb(hex))
    }

    private static func rgb(_ value: Int) -> UIColor {
        UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { rgb($0.userInterfaceStyle == .dark ? dark : light) })
    }
}

enum LayoutScale {
    static let margin: CGFloat = 20
    static let column: CGFloat = 610
    static let control: CGFloat = 44
    static let action: CGFloat = 54
    static let radius: CGFloat = 12
    static let thumbnail: CGFloat = 8
}

struct ActionStyle: ButtonStyle {
    enum Level { case main, secondary, tertiary, withdrawal }
    let level: Level

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var prominent: Bool { level == .main || level == .withdrawal }
    private var ink: Color {
        switch level {
        case .main: .paper
        case .secondary: .secondaryInk
        case .tertiary: .softInk
        case .withdrawal: .warningInk
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .seedHeadline : level == .secondary ? .seedSubheadlineBold : .seedSubheadline)
            .multilineTextAlignment(.center)
            .foregroundStyle(ink)
            .padding(.horizontal, prominent ? 16 : 0)
            .padding(.vertical, prominent ? 12 : 0)
            .frame(maxWidth: prominent ? .infinity : nil,
                   minHeight: prominent ? LayoutScale.action : LayoutScale.control)
            .background(level == .main ? Color.ink : .clear, in: RoundedRectangle(cornerRadius: LayoutScale.radius))
            .overlay {
                if level == .withdrawal {
                    RoundedRectangle(cornerRadius: LayoutScale.radius).strokeBorder(Color.warningInk, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
            .scaleEffect(prominent && !reduce && configuration.isPressed ? 0.985 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.40)
            .animation(reduce ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct WritingRule: View {
    var body: some View {
        Capsule().fill(Color.mainRule).frame(height: 2)
    }
}

struct SelectionRule: View {
    var body: some View {
        Capsule().fill(Color.secondaryRule).frame(height: 3).padding(.bottom, 3)
    }
}

struct LaughFace: View {
    let active: Bool
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 24

    var body: some View {
        ZStack {
            Circle().fill(active ? Color.tertiaryFill : .clear)
            Circle().strokeBorder(active ? Color.tertiaryInk : Color.softInk, lineWidth: size / 16)
            Path { path in
                for x: CGFloat in [0.23, 0.57] {
                    path.move(to: CGPoint(x: size * x, y: size * 0.46))
                    path.addLine(to: CGPoint(x: size * (x + 0.10), y: size * 0.35))
                    path.addLine(to: CGPoint(x: size * (x + 0.20), y: size * 0.46))
                }
                path.move(to: CGPoint(x: size * 0.33, y: size * 0.63))
                path.addQuadCurve(to: CGPoint(x: size * 0.67, y: size * 0.63),
                                  control: CGPoint(x: size * 0.5, y: size * 0.81))
            }
            .stroke(active ? Color.faceInk : Color.softInk,
                    style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(active ? -9 : 0))
    }
}

struct PageMenu<Actions: View>: View {
    @Environment(Notebook.self) private var model
    var hasUnread = false
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        Menu {
            actions()
            Button(L("設定"), systemImage: "gearshape") { model.page = .settings }
                .accessibilityIdentifier("settings")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 21))
                .overlay(alignment: .topTrailing) {
                    if hasUnread {
                        Circle().fill(Color.tertiaryFill)
                            .overlay(Circle().strokeBorder(Color.tertiaryInk))
                            .frame(width: 10, height: 10)
                            .offset(x: 3, y: -3)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .tint(Color.ink)
        .accessibilityLabel(L("その他"))
        .accessibilityValue(hasUnread ? L("最初の「笑った」が届きました") : "")
        .accessibilityIdentifier("page-menu")
        .padding(.trailing, -9)
    }
}

struct SettingsButton: View {
    @Environment(Notebook.self) private var model

    var body: some View {
        Button { model.page = .settings } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 20))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("設定"))
        .accessibilityIdentifier("settings")
        .padding(.trailing, -9)
    }
}

struct PageTitle: View {
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: title)
                .font(.seedTitle)
                .tracking(-0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            SettingsButton()
        }
    }
}

struct TopicImage: View {
    let topic: Topic
    var radius: CGFloat = LayoutScale.thumbnail
    @Environment(\.scenePhase) private var phase
    @State private var photo: TopicPhoto?
    @State private var failed: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let photo, photo.picture.id == topic.id {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(photo.description(for: topic))
                    .accessibilityIdentifier("loaded-photo-\(topic.id)")
            } else {
                Color.surface.aspectRatio(4/3, contentMode: .fit)
                    .overlay {
                        if failed == topic.id {
                            ViewThatFits {
                                VStack(spacing: 8) {
                                    Text(L("写真を読み込めません")).font(.seedSubheadline).foregroundStyle(Color.ink)
                                    Label(L("読み直す"), systemImage: "arrow.clockwise").font(.seedSubheadlineBold)
                                }.fixedSize()
                                Image(systemName: "arrow.clockwise")
                            }
                            .foregroundStyle(Color.secondaryInk)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { attempt += 1 }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(L("写真を読み込めません") + " " + L("読み直す"))
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { attempt += 1 }
                        } else {
                            ProgressView()
                        }
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .task(id: "\(topic.id)-\(attempt)") {
            failed = nil
            photo = nil
            do {
                let result = try await TopicPhotos.shared.photo(for: topic)
                guard !Task.isCancelled else { return }
                photo = result
            } catch {
                if !Task.isCancelled { failed = topic.id }
            }
        }
        .onChange(of: phase) { _, state in
            if state == .active, failed == topic.id { attempt += 1 }
        }
    }
}

struct DateLine: View {
    let topic: Topic
    let now: Date
    let select: (Topic) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var underline

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                date.fixedSize()
                Spacer(minLength: 8)
                times.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                date
                times
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var date: some View {
        Text(verbatim: topic.stamp).font(.seedSubheadline).accessibilityAddTraits(.isHeader)
    }

    private var times: some View {
        HStack(spacing: 6) {
            ForEach(Slot.allCases) { slot in
                let other = topic.other(slot)
                let chosen = topic == other
                let ready = other.release <= now
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { select(other) }
                } label: {
                    HStack(spacing: 4) {
                        if !ready { Image(systemName: "lock").font(.caption) }
                        Text(other.choice)
                    }
                    .font(chosen ? .seedSubheadlineBold : .seedSubheadline)
                    .foregroundStyle(chosen ? Color.ink : Color.softInk)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .overlay(alignment: .bottom) {
                        if chosen {
                            SelectionRule()
                                .matchedGeometryEffect(id: "selected", in: underline)
                        }
                    }
                }
                .accessibilityLabel(other.stamp + " " + other.time)
                .accessibilityIdentifier("slot-\(slot.rawValue)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .buttonStyle(.plain)
                .disabled(!ready)
            }
        }
    }
}

struct CaptionPhoto: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var edgeToEdge = false

    var body: some View {
        Button { model.page = .photo(topic) } label: {
            TopicImage(topic: topic, radius: edgeToEdge ? 0 : LayoutScale.thumbnail)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("ダブルタップで拡大"))
        .accessibilityIdentifier("photo-\(topic.id)")
    }
}

struct ErrorNote: View {
    let text: String
    var body: some View {
        Text(verbatim: text)
            .font(.seedSubheadline)
            .foregroundStyle(Color.warningInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("error")
    }
}

struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var disabled = false
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(L("閉じる")) { dismiss() }.disabled(disabled)
        }
    }
}

extension View {
    func canvas() -> some View {
        foregroundStyle(Color.ink).background(Color.paper.ignoresSafeArea())
    }

    func columns() -> some View {
        padding(.horizontal, LayoutScale.margin)
            .padding(.top, 12)
            .padding(.bottom, 30)
            .frame(maxWidth: LayoutScale.column).frame(maxWidth: .infinity)
    }

    func pageScroll() -> some View {
        ScrollView { self.columns() }
            .scrollDismissesKeyboard(.interactively)
            .canvas()
    }
}
