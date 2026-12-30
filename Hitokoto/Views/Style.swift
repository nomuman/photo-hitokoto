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
    static let pageTop: CGFloat = 12
    static let tabGap: CGFloat = 12
    static let column: CGFloat = 610
    static let pageBottom: CGFloat = 44
    static let control: CGFloat = 44
    static let edgeControlInset: CGFloat = (control - 24) / 2
    static let fieldInset: CGFloat = 12
    static let fieldGap: CGFloat = 4
    static let ruleThickness: CGFloat = 2
    static let rowGap: CGFloat = 12
    static let rowPhoto: CGFloat = 92
    static let photoHeight: CGFloat = 288
    static let action: CGFloat = 54
    static let radius: CGFloat = 12
    static let thumbnail: CGFloat = 10
}

struct ActionStyle: ButtonStyle {
    enum Level { case main, secondary, tertiary, withdrawal }
    let level: Level

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var prominent: Bool { level == .main }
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
            .frame(minWidth: LayoutScale.control,
                   maxWidth: prominent || level == .withdrawal ? .infinity : nil,
                   minHeight: prominent ? LayoutScale.action : LayoutScale.control)
            .background(level == .main ? Color.ink : .clear, in: RoundedRectangle(cornerRadius: LayoutScale.radius))
            .contentShape(Rectangle())
            .scaleEffect(prominent && !reduce && configuration.isPressed ? 0.985 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.56)
            .animation(reduce ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ReadingToggleStyle: ToggleStyle {
    @Environment(\.dynamicTypeSize) private var type

    func makeBody(configuration: Configuration) -> some View {
        if type >= .accessibility4 {
            VStack(alignment: .leading, spacing: 4) {
                configuration.label
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture { configuration.isOn.toggle() }
                    .accessibilityHidden(true)
                Toggle(configuration)
                    .labelsHidden()
                    .frame(minHeight: LayoutScale.control)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Toggle(configuration)
        }
    }
}

struct WritingField<Content: View>: View {
    let focus: FocusState<Bool>.Binding
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutScale.fieldGap) {
            content()
                .frame(maxWidth: .infinity, minHeight: LayoutScale.control, alignment: .leading)
                .padding(.horizontal, LayoutScale.fieldInset)
            Capsule().fill(Color.mainRule).frame(height: LayoutScale.ruleThickness)
        }
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture { focus.wrappedValue = true }
        }
    }
}

struct CharacterCount: View {
    let count: Int
    let limit: Int

    var body: some View {
        Text(verbatim: "\u{2066}\(count.formatted()) / \(limit.formatted())\u{2069}")
            .monospacedDigit()
            .fixedSize()
            .accessibilityLabel(L("%ld文字、上限%ld文字", count, limit))
    }
}

struct SelectionRule: View {
    var body: some View {
        Capsule().fill(Color.secondaryRule).frame(height: LayoutScale.ruleThickness).padding(.bottom, 1)
    }
}

private struct CaptionCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let reach = min(16, rect.height / 3)
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + reach))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 4))
            path.addQuadCurve(to: CGPoint(x: rect.minX + 4, y: rect.minY),
                              control: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + reach, y: rect.minY))
            path.move(to: CGPoint(x: rect.maxX - reach, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX - 4, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - 4),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - reach))
        }
    }
}

struct NotebookTextField: View {
    let label: String
    let identifier: String
    @Binding var text: String
    let focus: FocusState<Bool>.Binding
    var returnKey: SubmitLabel = .done
    var hint: String?

    private var entry: Binding<String> {
        Binding(get: { text }, set: { value in
            if value.contains("\n"), value.utf8.count == text.utf8.count + 1 {
                let changes = value.difference(from: text)
                if changes.count == 1, case .insert(_, "\n", _) = changes.first {
                    focus.wrappedValue = false
                    return
                }
            }
            text = value
        })
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                TextField(text: .constant(hint ?? label), axis: .vertical) { EmptyView() }
                    .textFieldStyle(.plain)
                    .writingDirection(strategy: .layoutBased)
                    .disabled(true)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.softInk)
                    .layoutPriority(1)
                    .accessibilityRepresentation { EmptyView() }
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            TextField(text: entry, axis: .vertical) { EmptyView() }
                .focused(focus)
                .submitLabel(returnKey)
                .onSubmit(of: [.text, .search]) { focus.wrappedValue = false }
                .textFieldStyle(.plain)
                .multilineTextAlignment(.leading)
                .writingDirection(strategy: text.isEmpty ? .layoutBased : .contentBased)
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityIdentifier(identifier)
        }
    }
}

extension View {
    func captionSpace(verticalInset: CGFloat) -> some View {
        padding(.vertical, verticalInset)
            .padding(.horizontal, LayoutScale.fieldInset)
            .frame(maxWidth: .infinity, minHeight: 72)
            .overlay {
                CaptionCorners()
                    .stroke(Color.mainRule, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .flipsForRightToLeftLayoutDirection(true)
                    .padding(1.5)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }
}

struct AnswerText: View {
    let value: String
    var large = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if large {
                Text(verbatim: value)
                    .font(.seedTitle)
            }
            Text(verbatim: value)
                .font(.seedTitle2)
            Text(verbatim: value)
                .font(.seedTitle3)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }
}

extension SensoryFeedback {
    static let captionImpact = SensoryFeedback.impact(weight: .light, intensity: 0.35)
}

private extension EnvironmentValues {
    @Entry var pressingPin = false
}

struct PinPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.pressingPin, configuration.isPressed)
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct Pin: View {
    let image: ImageResource
    let size: CGFloat
    let directional: Bool
    let turn: Double
    @Environment(\.pressingPin) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ScaledMetric private var scale: CGFloat = 1

    init(_ image: ImageResource, size: CGFloat = 20, directional: Bool = false, turn: Double = 0) {
        self.image = image
        self.size = size
        self.directional = directional
        self.turn = turn
    }

    var body: some View {
        let edge = size * min(scale, 1.28)
        Image(image)
            .resizable()
            .flipsForRightToLeftLayoutDirection(directional)
            .frame(width: edge, height: edge)
            .rotationEffect(.degrees(pressed && !reduce ? turn : 0))
            .scaleEffect(pressed && !reduce ? 0.94 : 1)
            .animation(reduce ? nil : .easeOut(duration: pressed ? 0.09 : 0.18), value: pressed)
            .accessibilityHidden(true)
    }
}

struct LaughFace: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ScaledMetric private var size: CGFloat = 29

    var body: some View {
        let edge = min(size, LayoutScale.control)
        let animate = active && !reduce
        Image(active ? .pinLaugh : .pinSmile)
            .resizable()
            .frame(width: edge, height: edge)
            .keyframeAnimator(initialValue: 0.0, trigger: animate) { face, amount in
                let lift = animate ? amount : 0
                face.scaleEffect(x: 1 + 0.06 * lift, y: 1 - 0.08 * lift)
                    .rotationEffect(.degrees(-5 * lift))
                    .offset(y: -1.5 * lift)
            } keyframes: { _ in
                CubicKeyframe(1, duration: 0.10)
                CubicKeyframe(-0.22, duration: 0.10)
                CubicKeyframe(0, duration: 0.11)
            }
    }
}

struct PageMenu<Actions: View>: View {
    var hasUnread = false
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        Menu {
            actions()
        } label: {
            Pin(.pinMore, size: 23)
                .overlay(alignment: .topTrailing) {
                    if hasUnread {
                        Circle().fill(Color.tertiaryFill)
                            .overlay(Circle().strokeBorder(Color.tertiaryInk))
                            .frame(width: 10, height: 10)
                            .offset(x: 3, y: -3)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
        }
        .tint(Color.ink)
        .accessibilityLabel(L("その他"))
        .accessibilityValue(hasUnread ? L("最初の「笑った」が届きました") : "")
        .accessibilityIdentifier("page-menu")
        .padding(.trailing, -LayoutScale.edgeControlInset)
    }
}

struct SettingsButton: View {
    @Environment(Notebook.self) private var model

    var body: some View {
        Button { model.page = .settings } label: {
            Pin(.pinGear, size: 26, turn: 15)
                .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
        }
        .buttonStyle(PinPressStyle())
        .accessibilityLabel(L("設定"))
        .accessibilityIdentifier("settings")
        .padding(.trailing, -LayoutScale.edgeControlInset)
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
                                    Pin(.pinPhotoError, size: 32)
                                    Text(L("写真を読み込めません")).font(.seedBody).foregroundStyle(Color.ink)
                                    Label(L("読み直す"), image: .pinRetry).font(.seedSubheadlineBold)
                                }.fixedSize()
                                Image(.pinRetry)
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
    var allowsReturn = false
    let select: (Topic) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 4) {
            if allowsReturn, let latest = Topic.latest(at: now), latest.day != topic.day {
                Button { select(latest) } label: {
                    Pin(.pinBack, size: 20, directional: true)
                        .frame(width: LayoutScale.control, height: LayoutScale.control)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("最新のお題に戻る"))
                .accessibilityIdentifier("latest")
                .padding(.leading, -LayoutScale.edgeControlInset)
            }
            dateAndTimes
        }
    }

    private var dateAndTimes: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                date.fixedSize()
                Spacer(minLength: 8)
                times.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    date.fixedSize()
                    Text(verbatim: topic.stamp)
                        .font(.seedSubheadlineBold)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                times
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var date: some View {
        Text(verbatim: topic.stamp).font(.seedHeadline).accessibilityAddTraits(.isHeader)
    }

    private var times: some View {
        ViewThatFits(in: .horizontal) {
            choices(compact: false).fixedSize()
            choices(compact: true)
        }
    }

    private func choices(compact: Bool) -> some View {
        HStack(spacing: LayoutScale.rowGap) {
            ForEach(Slot.allCases) { slot in
                let other = topic.other(slot)
                let chosen = topic == other
                let ready = other.release <= now
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { select(other) }
                } label: {
                    HStack(spacing: DateText.japaneseClock ? 6 : 4) {
                        if !ready {
                            Pin(.pinLock, size: 16)
                        } else if DateText.japaneseClock && !compact {
                            let animate = chosen && !reduce
                            Pin(slot == .morning ? .pinMorning : .pinEvening, size: 19)
                                .keyframeAnimator(initialValue: 0.0, trigger: animate) { sun, lift in
                                    sun.offset(y: animate ? -2 * lift : 0)
                                } keyframes: { _ in
                                    CubicKeyframe(1, duration: 0.10)
                                    CubicKeyframe(0, duration: 0.16)
                                }
                        }
                        let label = other.choice
                        Text(verbatim: compact ? label.split(whereSeparator: \.isWhitespace).joined(separator: "\n") : label)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(chosen ? .seedSubheadlineBold : .seedSubheadline)
                    .foregroundStyle(chosen ? Color.secondaryInk : Color.softInk)
                    .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                    .contentShape(Rectangle())
                    .overlay(alignment: .bottom) {
                        if chosen {
                            SelectionRule()
                                .matchedGeometryEffect(id: "selected", in: underline)
                        }
                    }
                }
                .accessibilityLabel(Text(verbatim: other.stamp + " " + other.time))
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
            .lineSpacing(2)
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
            Button { dismiss() } label: {
                Image(.pinClose)
            }
            .accessibilityLabel(L("閉じる"))
            .disabled(disabled)
        }
    }
}

extension View {
    func canvas() -> some View {
        foregroundStyle(Color.ink).background(Color.paper.ignoresSafeArea())
    }

    func columns(bottom: CGFloat = LayoutScale.pageBottom) -> some View {
        padding(.horizontal, LayoutScale.margin)
            .padding(.top, LayoutScale.pageTop)
            .padding(.bottom, bottom)
            .frame(maxWidth: LayoutScale.column).frame(maxWidth: .infinity)
    }

    func pageScroll(bottom: CGFloat = LayoutScale.pageBottom, aboveTabs: Bool = false) -> some View {
        ScrollView { self.columns(bottom: bottom) }
            .scrollDismissesKeyboard(.interactively)
            .padding(.bottom, aboveTabs ? LayoutScale.tabGap : 0)
            .canvas()
    }
}

struct RetryView: View {
    let message: String
    var identifier = "retry-page"
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if message == Problem.connection.localizedDescription {
                Pin(.pinOffline, size: 40)
            }
            Text(verbatim: message)
                .font(.seedBody)
                .lineSpacing(2)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("error")
            Button(action: retry) {
                Label(L("もう一度読む"), image: .pinRetry)
            }
            .buttonStyle(ActionStyle(level: .secondary))
            .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, LayoutScale.fieldInset)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
