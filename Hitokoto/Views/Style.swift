import Combine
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
    static let photoAspect: CGFloat = 4 / 3
    static let action: CGFloat = 54
    static let radius: CGFloat = 12
    static let thumbnail: CGFloat = 10
}

struct PromptLayout {
    let width: CGFloat
    let type: DynamicTypeSize

    var height: CGFloat = 0

    var paired: Bool {
        width >= (type > .xLarge ? 820 : 660) && width >= height * 0.82 && !type.isAccessibilitySize
    }
    var pageWidth: CGFloat { paired ? 1160 : 720 }
    var gap: CGFloat { width >= 900 ? 44 : 24 }
    var pictureWidth: CGFloat? {
        guard paired else { return nil }
        let usable = min(width, pageWidth) - LayoutScale.margin * 2 - gap
        return min(usable * 0.56, usable - 290)
    }

    func stack(spacing: CGFloat = 0, alignment: VerticalAlignment = .center) -> AnyLayout {
        paired ? AnyLayout(HStackLayout(alignment: alignment, spacing: gap))
               : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
    }
}

struct ActionStyle: ButtonStyle {
    enum Level { case main, secondary, tertiary, withdrawal }
    let level: Level
    var pending = false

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
            .opacity(enabled || pending ? (configuration.isPressed ? 0.65 : 1) : 0.56)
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

struct NotebookTextField: View {
    let label: String
    let identifier: String
    @Binding var text: String
    let focus: FocusState<Bool>.Binding
    var returnKey: SubmitLabel = .done
    var hint: String?
    var reservesHintSpace = false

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
            if text.isEmpty || reservesHintSpace {
                TextField(text: .constant(hint ?? label), axis: .vertical) { EmptyView() }
                    .textFieldStyle(.plain)
                    .writingDirection(strategy: .layoutBased)
                    .disabled(true)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.softInk)
                    .opacity(text.isEmpty ? 1 : 0)
                    .layoutPriority(reservesHintSpace ? 0 : 1)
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

struct AnswerText: View {
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: value)
                .font(.seedTitle2)
            Text(verbatim: value)
                .font(.seedTitle3)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

extension SensoryFeedback {
    static let pencilTouch = SensoryFeedback.impact(weight: .light, intensity: 0.22)
    static let captionImpact = SensoryFeedback.impact(weight: .light, intensity: 0.35)
    static let laughImpact = SensoryFeedback.impact(flexibility: .soft, intensity: 0.45)
}

private extension EnvironmentValues {
    @Entry var pressingPin = false
}

struct PinPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.pressingPin, configuration.isPressed)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct Pin: View {
    let image: ImageResource
    let size: CGFloat
    let directional: Bool
    @ScaledMetric private var scale: CGFloat = 1

    init(_ image: ImageResource, size: CGFloat = 20, directional: Bool = false) {
        self.image = image
        self.size = size
        self.directional = directional
    }

    var body: some View {
        let edge = size * min(scale, 1.28)
        Image(image)
            .resizable()
            .flipsForRightToLeftLayoutDirection(directional)
            .frame(width: edge, height: edge)
            .accessibilityHidden(true)
    }
}

struct PencilPin: View {
    let size: CGFloat
    @ScaledMetric private var scale: CGFloat = 1
    @Environment(\.pressingPin) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let edge = size * min(scale, 1.28)
        PencilStroke(progress: pressed && !reduce ? 1 : 0, edge: edge)
            .animation(reduce ? nil : .easeOut(duration: pressed ? 0.12 : 0.19), value: pressed)
            .accessibilityHidden(true)
    }
}

private struct PencilStroke: View, Animatable {
    var progress: CGFloat
    let edge: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let tip = UnitPoint(x: 0.17, y: 0.87)
        let x = edge * tip.x
        let y = edge * tip.y
        let travel = edge * 0.19 * progress
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + travel, y: y - travel * 0.18))
            }
            .stroke(Color.mainRule, style: StrokeStyle(lineWidth: edge * 0.055, lineCap: .round))
            .opacity(min(1, progress * 3))
            Image(.pinPencil)
                .resizable()
                .rotationEffect(.degrees(-11 * progress), anchor: tip)
                .offset(x: travel, y: -travel * 0.18)
        }
        .frame(width: edge, height: edge)
    }
}

private struct GearPin: View {
    @Environment(\.pressingPin) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Pin(.pinGear, size: 26)
            .rotationEffect(.degrees(pressed && !reduce ? 22 : 0))
            .animation(reduce ? nil : pressed ? .easeOut(duration: 0.11) : .spring(duration: 0.24, bounce: 0.12),
                       value: pressed)
    }
}

struct LaughMotion: View {
    static let columns = 6
    static let rows = 3
    static let count = columns * rows
    static let duration = 0.36

    let index: Int
    let edge: CGFloat

    var body: some View {
        Image(.pinLaughMotion)
            .resizable()
            .frame(width: edge * CGFloat(Self.columns), height: edge * CGFloat(Self.rows))
            .offset(x: -edge * CGFloat(index % Self.columns), y: -edge * CGFloat(index / Self.columns))
            .frame(width: edge, height: edge, alignment: .topLeading)
            .clipped()
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }
}

struct LaughFace: View {
    let active: Bool
    var interactive = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.pressingPin) private var pressed
    @ScaledMetric private var size: CGFloat = 29

    var body: some View {
        let edge = min(size, LayoutScale.control)
        let end = Double(LaughMotion.count)
        let animate = active && interactive && !reduce
        Image(active ? .pinLaugh : .pinSmile)
            .resizable()
            .frame(width: edge, height: edge)
            .keyframeAnimator(initialValue: end, trigger: active) { face, step in
                if animate && step < end {
                    LaughMotion(index: Int(step), edge: edge)
                        .transition(.identity)
                } else {
                    face.transition(.identity)
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(end, duration: LaughMotion.duration)
            }
            .animation(reduce ? nil : .easeOut(duration: 0.09)) { face in
                face.scaleEffect(pressed && !reduce ? 0.93 : 1, anchor: .bottom)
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
            GearPin()
                .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
        }
        .buttonStyle(PinPressStyle())
        .accessibilityLabel(L("設定"))
        .accessibilityIdentifier("settings")
        .padding(.trailing, -LayoutScale.edgeControlInset)
    }
}

struct TopicThumbnail: View {
    @Environment(\.displayScale) private var scale
    let topic: Topic
    let width: CGFloat

    var body: some View {
        TopicImage(topic: topic, size: .row(width: width, scale: scale))
            .frame(width: width)
    }
}

struct TopicImage: View {
    let topic: Topic
    var radius: CGFloat = LayoutScale.thumbnail
    var size: PhotoSize = .full

    var body: some View {
        PhotoContent(topic: topic, size: size) { photo in
            Color.clear
                .aspectRatio(LayoutScale.photoAspect, contentMode: .fit)
                .overlay {
                    Image(uiImage: photo.image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel(photo.description(for: topic))
                        .accessibilityIdentifier("loaded-photo-\(topic.id)")
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

struct PendingLabel<Content: View>: View {
    let pending: Bool
    var checking = false
    @ViewBuilder let content: () -> Content
    @State private var showProgress = false

    var body: some View {
        content()
            .opacity(pending ? (showProgress ? 0 : 0.65) : 1)
            .overlay {
                if pending && showProgress {
                    ViewThatFits {
                        if checking {
                            Text(L("この端末で確認中…")).fixedSize()
                        } else {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(L("処理中…"))
                            }
                            .fixedSize()
                        }
                        ProgressView()
                    }
                    .accessibilityHidden(true)
                }
            }
            .accessibilityValue(Text(verbatim: checking ? L("この端末で確認中…") : L("処理中…")), isEnabled: pending)
            .task(id: pending) {
                showProgress = false
                guard pending else { return }
                do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
                showProgress = true
            }
    }
}

struct DelayedProgress: View {
    var onDelay: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var visible = false

    var body: some View {
        ProgressView()
            .opacity(visible ? 1 : 0)
            .task {
                visible = false
                do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
                withAnimation(reduce ? nil : .easeOut(duration: 0.1)) {
                    visible = true
                    onDelay()
                }
            }
    }
}

@MainActor
@Observable
final class PhotoRequest {
    private(set) var topic: Topic?
    private(set) var size: PhotoSize = .full
    private(set) var photo: TopicPhoto?
    private(set) var failed = false
    private(set) var waiting = false
    @ObservationIgnored private(set) var task: Task<Void, Never>?

    deinit { task?.cancel() }

    func fetch(_ target: Topic, size: PhotoSize = .full, from store: TopicPhotos = .shared, animation: Animation? = nil) {
        if topic == target, self.size == size {
            if task != nil { return }
            if let photo, store.isCurrent(photo) { return }
        }
        task?.cancel()
        topic = target
        self.size = size
        failed = false
        waiting = false
        photo = store.prepared(target, size)
        guard photo == nil else { task = nil; return }
        task = Task { [weak self] in
            let progress = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
                if !Task.isCancelled, self?.topic == target, self?.size == size { self?.waiting = true }
            }
            defer {
                progress.cancel()
                if !Task.isCancelled {
                    self?.task = nil
                    self?.waiting = false
                }
            }
            do {
                let result = try await store.photo(for: target, size: size)
                guard !Task.isCancelled else { return }
                guard result.picture.id == target.id else { throw Problem.changed }
                withAnimation(animation) { self?.photo = result }
            } catch {
                if !Task.isCancelled { self?.failed = true }
            }
        }
    }
}

struct PhotoContent<Content: View>: View {
    let topic: Topic
    var size: PhotoSize = .full
    @ViewBuilder var content: (TopicPhoto) -> Content
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var request = PhotoRequest()

    private var matches: Bool { request.topic == topic && request.size == size }
    private var failed: Bool { matches && request.failed }

    private var displayed: TopicPhoto? {
        if matches { return request.photo }
        return TopicPhotos.shared.prepared(topic, size)
    }

    var body: some View {
        ZStack {
            if let displayed {
                content(displayed)
            } else {
                Color.surface.aspectRatio(LayoutScale.photoAspect, contentMode: .fit)
                    .overlay {
                        if failed {
                            retry
                        } else if matches && request.waiting {
                            ProgressView()
                        }
                    }
            }
        }
        .onAppear(perform: fetch)
        .onChange(of: "\(topic.id)-\(size.pixels)") { fetch() }
        .onChange(of: phase) { _, state in
            if state == .active, failed { fetch() }
        }
    }

    private var retry: some View {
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
        .onTapGesture { fetch() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("写真を読み込めません") + " " + L("読み直す"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { fetch() }
        .onReceive(NotificationCenter.default.publisher(for: TopicPhotos.didPrepare).receive(on: RunLoop.main)) { note in
            guard failed, note.object as? String == topic.id else { return }
            withAnimation(reduce ? nil : .easeOut(duration: 0.14)) { fetch() }
        }
    }

    private func fetch() {
        request.fetch(topic, size: size, animation: reduce ? nil : .easeOut(duration: 0.14))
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
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { select(latest) }
                } label: {
                    Pin(.pinBack, size: 20, directional: true)
                        .frame(width: LayoutScale.control, height: LayoutScale.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PinPressStyle())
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
                    guard !chosen else { return }
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { select(other) }
                } label: {
                    HStack(spacing: DateText.japaneseClock ? 6 : 4) {
                        if !ready {
                            Pin(.pinLock, size: 16)
                        } else if DateText.japaneseClock && !compact {
                            let morning = slot == .morning
                            let animate = chosen && !reduce
                            Pin(morning ? .pinMorning : .pinEvening, size: 19)
                                .keyframeAnimator(initialValue: 0.0, trigger: chosen) { sun, amount in
                                    let arc = animate ? amount : 0
                                    sun.rotationEffect(.degrees(morning ? 14 * arc : 0))
                                        .offset(y: (morning ? -2 : 1.4) * arc)
                                } keyframes: { _ in
                                    CubicKeyframe(1, duration: 0.12)
                                    CubicKeyframe(0, duration: 0.18)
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
    @Namespace private var source

    var body: some View {
        Button { model.preview = PhotoPresentation(topic: topic, source: source) } label: {
            TopicImage(topic: topic, radius: edgeToEdge ? 0 : LayoutScale.thumbnail)
                .matchedTransitionSource(id: topic.id, in: source)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("ダブルタップで拡大"))
        .accessibilityIdentifier("photo-\(topic.id)")
    }
}

struct ConfirmationNotice: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let result: Notebook.Confirmation?

    var body: some View {
        ZStack {
            if let result {
                Text(verbatim: result.text)
                    .font(.seedSubheadlineBold)
                    .foregroundStyle(Color.paper)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 10).padding(.horizontal, 16)
                    .background(Color.ink, in: RoundedRectangle(cornerRadius: LayoutScale.radius))
                    .padding(.horizontal, LayoutScale.margin)
                    .accessibilityIdentifier("operation-confirmation")
                    .contentTransition(.opacity)
                    .transition(.opacity)
            }
        }
        .animation(reduce ? nil : .easeOut(duration: 0.14), value: result?.id)
        .allowsHitTesting(false)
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

    func columns(top: CGFloat = LayoutScale.pageTop, bottom: CGFloat = LayoutScale.pageBottom,
                 width: CGFloat = LayoutScale.column) -> some View {
        padding(.horizontal, LayoutScale.margin)
            .padding(.top, top)
            .padding(.bottom, bottom)
            .frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    func pageScroll(bottom: CGFloat = LayoutScale.pageBottom, aboveTabs: Bool = false,
                    width: CGFloat = LayoutScale.column, centered: Bool = false) -> some View {
        ScrollView { self.columns(bottom: bottom, width: width) }
            .defaultScrollAnchor(centered ? .center : .top, for: .alignment)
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
