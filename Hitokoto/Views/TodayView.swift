import SwiftUI

struct TodayView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    @State private var headerHeight: CGFloat = 0

    var body: some View {
        GeometryReader { area in
            content(height: area.size.height, layout: PromptLayout(width: area.size.width, type: type, height: area.size.height))
                .scrollEdgeEffectStyle(.hard, for: .top)
        }
    }

    private func content(height: CGFloat, layout: PromptLayout) -> some View {
        let compact = height < 690
        let gap: CGFloat = compact ? LayoutScale.rowGap : 16
        let space = height - LayoutScale.pageTop - LayoutScale.tabGap - headerHeight - gap
        let available = model.topic.release <= model.current
        return VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: 12) {
                if available {
                    DateLine(topic: model.topic, now: model.current, allowsReturn: model.newPrompt == nil) { model.topic = $0 }
                } else {
                    Spacer()
                }
                SettingsButton()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            if available {
                PlayView(topic: model.topic, layout: layout, compact: compact, availableHeight: space)
                    .id(model.topic)
                    .transition(reduce ? .identity : .opacity)
            } else {
                VStack(spacing: 16) {
                    Pin(.pinClock, size: 38)
                    Text(Problem.future.localizedDescription).font(.seedHeadline)
                    if let latest = Topic.latest(at: model.current) {
                        Button(L("最新のお題に戻る")) { model.topic = latest }
                            .buttonStyle(ActionStyle(level: .secondary))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 72)
            }
        }
        .modifier(PlayScroll(topic: model.topic, layout: layout, aboveTabs: true))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack {
                if let latest = model.newPrompt {
                    Button {
                        withAnimation(reduce ? nil : .easeOut(duration: 0.18)) { model.topic = latest }
                    } label: {
                        Label(L("新しいお題を見る"), image: .pinPhoto)
                    }
                    .buttonStyle(ActionStyle(level: .secondary))
                    .frame(maxWidth: .infinity)
                    .background(Color.paper)
                    .accessibilityIdentifier("new-prompt")
                    .transition(.opacity)
                }
            }
            .animation(reduce ? nil : .easeOut(duration: 0.18), value: model.newPrompt)
        }
        .onChange(of: model.tab) { _, tab in
            if tab == .today { model.appeared(model.topic) }
        }
    }
}

private struct ExampleFrame: PreferenceKey {
    static let defaultValue: CGRect? = nil

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

struct PlayScroll: ViewModifier {
    let topic: Topic
    let layout: PromptLayout
    var aboveTabs = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var position = ScrollPosition(edge: .top)
    @State private var exampleFrame: CGRect?
    @State private var offset: CGFloat = 0
    @State private var beforeExamples: CGFloat?

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: topic)
            .pageScroll(aboveTabs: aboveTabs, width: layout.pageWidth, centered: layout.paired)
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, y in
                offset = y
            }
            .onChange(of: topic) {
                beforeExamples = nil
                position.scrollTo(edge: .top)
            }
            .onPreferenceChange(ExampleFrame.self) { exampleFrame = $0 }
            .onChange(of: exampleFrame) { previous, frame in
                if frame == nil, let y = beforeExamples {
                    beforeExamples = nil
                    withAnimation(reduce ? nil : .easeOut(duration: 0.2)) {
                        position.scrollTo(y: y)
                    }
                }
                guard previous == nil, let frame else { return }
                beforeExamples = offset
                let available = layout.height - LayoutScale.pageBottom - (aboveTabs ? LayoutScale.tabGap : 0)
                withAnimation(reduce ? nil : .easeInOut(duration: 0.26)) {
                    if frame.height + LayoutScale.control <= available {
                        position.scrollTo(edge: .bottom)
                    } else {
                        position.scrollTo(y: max(0, frame.minY))
                    }
                }
            }
    }
}

struct PlayView: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    @Environment(\.dynamicTypeSize) private var type
    let layout: PromptLayout
    var compact = false
    var availableHeight: CGFloat?
    var initialRecordID: String?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var writeHeight: CGFloat = 0
    @State private var selectedID: String?
    @State private var deleting: Record?
    @State private var errorText: String?
    @State private var copied = false
    @State private var readingExamples = false
    @AccessibilityFocusState private var captionFocus: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var draft: String? { model.journal.drafts[topic.id] }
    private var hasDraft: Bool { draft?.clean.isEmpty == false }
    private var writeLabel: String { hasDraft ? L("下書きのつづき") : L("ひとことを書く") }

    var body: some View {
        let answers = model.journal.answers(for: topic)
        let record = answers.first { $0.id == (selectedID ?? initialRecordID) } ?? answers.first
        let stack = layout.stack(alignment: record == nil ? .center : .top)
        stack {
            CaptionPhoto(topic: topic, edgeToEdge: !layout.paired)
                .frame(maxWidth: .infinity, maxHeight: photoHeight(hasAnswer: record != nil))
                .padding(.horizontal, layout.paired ? 0 : -LayoutScale.margin)
                .frame(width: layout.pictureWidth)
            responses(record, answers: answers)
                .frame(maxWidth: .infinity)
        }
        .onAppear { model.appeared(topic) }
        .onChange(of: answers.first?.id) { _, id in selectedID = id }
        .onChange(of: record?.id, initial: true) { previous, id in
            if let previous, model.preparingShare == .record(previous) { model.cancelShare() }
            readingExamples = false
            copied = false
            if let id, let ticket = model.journal.records[id]?.publication?.ticket,
               let post = model.feedback.posts.first(where: { $0.ticket == ticket }) {
                model.markSeen(post)
            }
        }
        .alert(L("このひとことを削除しますか？"), isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { record in
            Button(L("削除する"), role: .destructive) {
                Task {
                    do {
                        try await model.delete(record)
                        errorText = nil
                        if voiceOver { captionFocus = true }
                    }
                    catch { errorText = error.localizedDescription }
                }
            }
            Button(L("キャンセル"), role: .cancel) {}
        } message: { record in
            if record.publication == nil && record.deliveries.isEmpty {
                Text(L("この端末から削除します。元に戻せません。ほかのアプリで共有した画像や文章は残ります。"))
            } else if model.timeline.showsPublished(record) && model.journal.isLastPublished(record) {
                Text(L("この端末のひとことと、アプリ内の投稿を削除します。元に戻せません。このお題の投稿は読めなくなります。ほかのアプリで共有した画像や文章は残ります。"))
            } else {
                Text(L("この端末のひとことと、アプリ内の投稿を削除します。元に戻せません。ほかのアプリで共有した画像や文章は残ります。"))
            }
        }
    }

    private func responses(_ record: Record?, answers: [Record]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let record {
                if answers.count > 1 { recordBar(record, answers: answers) }
                Whiteboard(text: record.text, compact: compact)
                    .accessibilityFocused($captionFocus)
                    .accessibilityIdentifier("answer")
                    .padding(.top, layout.paired ? 0 : 12)
                    .padding(.bottom, 8)
            } else {
                Button { model.compose(topic) } label: {
                    Whiteboard(text: hasDraft ? draft ?? "" : writeLabel,
                               resume: hasDraft ? writeLabel : nil, compact: compact)
                }
                .buttonStyle(PinPressStyle())
                .accessibilityLabel(Text(verbatim: writeLabel))
                .accessibilityValue(Text(verbatim: hasDraft ? (draft ?? "") : ""))
                .accessibilityFocused($captionFocus)
                .accessibilityIdentifier("write")
                .padding(.top, layout.paired ? 0 : (compact ? 12 : 32))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { writeHeight = $0 }
            }
            if let record {
                Divider()
                if answers.count == 1 { recordBar(record, answers: answers) }
                if let errorText { ErrorNote(text: errorText).padding(.vertical, 8) }
                let readable = answers.contains { model.timeline.showsPublished($0) }
                if readable {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            writeAgain.fixedSize()
                            Spacer(minLength: 0)
                            readOthers.fixedSize()
                        }
                        VStack(spacing: 4) {
                            writeAgain
                            readOthers
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    writeAgain.frame(maxWidth: .infinity, alignment: type.isAccessibilitySize ? .center : .leading)
                }
            }
            if topic == CaptionExample.topic, record != nil {
                Button {
                    if readingExamples {
                        withAnimation(reduce ? nil : .easeOut(duration: 0.2)) { readingExamples = false }
                    } else {
                        readingExamples = true
                    }
                } label: {
                    HStack {
                        Text(L("作例を読む"))
                        Pin(readingExamples ? .pinUp : .pinDown, size: 14)
                    }
                    .font(.seedSubheadline)
                    .frame(maxWidth: .infinity, minHeight: LayoutScale.control)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ActionStyle(level: .tertiary))
                .accessibilityIdentifier("practice-read")
                .accessibilityAddTraits(readingExamples ? .isSelected : [])
                if readingExamples {
                    CaptionExamples(journalHeight: layout.height)
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: ExampleFrame.self, value: geometry.frame(in: .named(topic)))
                            }
                        }
                        .transition(.opacity)
                }
            }
        }
    }

    private func photoHeight(hasAnswer: Bool) -> CGFloat? {
        if layout.paired, let availableHeight { return max(156, availableHeight - 16) }
        guard type.isAccessibilitySize else { return nil }
        if hasAnswer { return compact ? 132 : 224 }
        let preferred: CGFloat = compact ? (type >= .accessibility4 ? 160 : 172) : 276
        guard let availableHeight, !hasDraft else { return preferred }
        return max(96, min(preferred, availableHeight - writeHeight - 8))
    }

    private func recordBar(_ record: Record, answers: [Record]) -> some View {
        let multiple = answers.count > 1
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: multiple ? 12 : 6) {
                if multiple { choose(answers, record: record).fixedSize() }
                scope(record).fixedSize()
                Spacer(minLength: 0)
                recordActions(record)
            }
            VStack(alignment: .leading, spacing: 4) {
                if multiple {
                    HStack(spacing: 6) {
                        choose(answers, record: record)
                        Spacer(minLength: 0)
                        recordActions(record)
                    }
                    scope(record)
                } else {
                    scope(record)
                    recordActions(record)
                }
            }
        }
        .padding(.vertical, compact && !multiple ? 0 : 4)
    }

    private func recordActions(_ record: Record) -> some View {
        HStack(spacing: 6) {
            share(record)
            more(record)
        }
    }

    private func choose(_ answers: [Record], record: Record) -> some View {
        AnswerChooser(answers: answers, selected: record) { item in
            withAnimation(reduce ? nil : .easeInOut(duration: 0.2)) { selectedID = item.id }
        }
    }

    private var readOthers: some View {
        Button { model.showWorld(topic) } label: {
            HStack(spacing: 6) {
                Text(L("このお題の投稿を見る"))
                Pin(.pinForward, size: 14, directional: true)
            }
            .frame(minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(ActionStyle(level: .secondary))
        .accessibilityIdentifier("see-world")
    }

    private var writeAgain: some View {
        Button { model.compose(topic) } label: {
            HStack(spacing: 4) {
                PencilPin(size: 22)
                Text(hasDraft ? L("下書きのつづき") : L("もうひとこと書く"))
                    .font(.seedSubheadlineBold)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.mainInk)
            .frame(minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .disabled(model.working)
        .buttonStyle(PinPressStyle())
        .accessibilityIdentifier("write-again")
    }

    private func share(_ record: Record) -> some View {
        Button { model.share(record) } label: {
            PendingLabel(pending: model.preparingShare == .record(record.id)) {
                Label(L("ひとこと付きで共有"), image: .pinShare)
                .labelStyle(.iconOnly)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .foregroundStyle(Color.softInk)
                .frame(width: LayoutScale.control, height: LayoutScale.control)
            }
        }
        .disabled(model.preparingShare != nil)
        .onDisappear { if model.preparingShare == .record(record.id) { model.cancelShare() } }
        .accessibilityIdentifier("share-record")
        .accessibilityHint(L("写真とひとことを1枚にして、共有先を選びます。"))
    }

    private func scope(_ record: Record) -> some View {
        Button { model.page = .visibility(record.id) } label: {
            HStack(spacing: 6) {
                if type < .accessibility4 {
                    Pin(record.publication == nil && record.deliveries.isEmpty ? .pinLock : .pinPeople, size: 18)
                }
                Text(verbatim: model.timeline.visibilityLabel(for: record))
                    .fixedSize(horizontal: false, vertical: true)
                Pin(.pinDown, size: 13).dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            .font(.seedSubheadline)
            .foregroundStyle(model.timeline.showsPublished(record) ? Color.secondaryInk : Color.ink)
            .frame(minHeight: LayoutScale.control).contentShape(Rectangle())
        }
        .disabled(model.working)
        .accessibilityIdentifier("visibility")
        .accessibilityHint(L("公開範囲を確認したり変更したりできます。"))
        .buttonStyle(.plain)
    }

    private func more(_ record: Record) -> some View {
        Menu {
            Text(L("考えた時間 %@", record.seconds.thinkingTime))
            Button {
                UIPasteboard.general.string = SocialPost.body(for: record)
                copied = true
            } label: {
                Label(L("共有文をコピー"), image: .pinCopy)
            }
            Button(role: .destructive) { deleting = record } label: {
                Label(L("ひとことを削除"), image: .pinTrash)
            }.accessibilityIdentifier("delete-record")
        } label: {
            Pin(copied ? .pinCheck : .pinMore, size: 21)
                .foregroundStyle(Color.softInk)
                .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
        }
        .tint(Color.ink)
        .disabled(model.working)
        .accessibilityLabel(L("ひとことの操作"))
        .accessibilityValue(copied ? L("共有文をコピーしました") : "")
        .accessibilityIdentifier("more-record")
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(3))
            copied = false
        }
        .padding(.trailing, -LayoutScale.edgeControlInset)
    }
}

struct PhotoViewer: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let presentation: PhotoPresentation

    var body: some View {
        if reduce {
            BigPhoto(topic: presentation.topic)
        } else {
            BigPhoto(topic: presentation.topic)
                .navigationTransition(.zoom(sourceID: presentation.id, in: presentation.source))
        }
    }
}

private struct PhotoControlStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .frame(width: 52, height: 52)
            .glassEffect(.regular.interactive(), in: Circle())
            .contentShape(Rectangle())
    }
}

private struct BigPhoto: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    let topic: Topic
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var zoomed = false
    @State private var zoomRequest = 0
    @State private var ready = false
    @State private var sharing: SocialPost?
    @State private var shareError: String?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            PhotoContent(topic: topic) { photo in
                ZoomablePhoto(photo: photo, label: photo.description(for: topic), request: zoomRequest,
                              animated: !reduce, zoomed: $zoomed)
                    .onAppear { ready = true }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            HStack {
                if topic.release <= Date() {
                    Button {
                        model.prepareShare(.prompt(topic), present: { sharing = $0 }, onFailure: { shareError = $0 }) {
                            try await SocialPost(prompt: topic)
                        }
                    } label: {
                        PendingLabel(pending: model.preparingShare == .prompt(topic)) { Image(.pinShare) }
                    }
                    .disabled(model.working || model.preparingShare != nil)
                    .accessibilityLabel(L("お題だけを送る"))
                    .accessibilityIdentifier("share-prompt")
                }
                Button { zoomRequest += 1 } label: { Image(zoomed ? .pinZoomOut : .pinZoomIn) }
                    .disabled(!ready)
                    .accessibilityIdentifier("photo-zoom")
                    .accessibilityLabel(zoomed ? L("縮小") : L("拡大"))
                Button { dismiss() } label: { Image(.pinClose) }
                    .accessibilityLabel(L("閉じる"))
            }
            .buttonStyle(PhotoControlStyle())
            .padding()
        }
        .interactiveDismissDisabled(zoomed)
        .preferredColorScheme(.dark)
        .sheet(item: $sharing) { ShareSheet(post: $0) }
        .alert(L("お知らせ"), isPresented: Binding(
            get: { shareError != nil }, set: { if !$0 { shareError = nil } }
        )) { Button(L("閉じる"), role: .cancel) {} } message: { Text(verbatim: shareError ?? "") }
    }
}

private struct ZoomablePhoto: UIViewRepresentable {
    let photo: TopicPhoto
    let label: String
    let request: Int
    let animated: Bool
    @Binding var zoomed: Bool

    func makeUIView(context: Context) -> PhotoScroller {
        let scroller = PhotoScroller(image: photo.image)
        scroller.picture.accessibilityLabel = label
        scroller.changed = { state in
            if zoomed != state { zoomed = state }
        }
        return scroller
    }

    func updateUIView(_ view: PhotoScroller, context: Context) {
        view.animateZoom = animated
        if view.request != request {
            view.request = request
            view.toggle(at: view.picture.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view))
        }
    }
}

final class PhotoScroller: UIScrollView, UIScrollViewDelegate {
    let picture: UIImageView
    var changed: ((Bool) -> Void)?
    var animateZoom = true
    var request = 0
    private var viewport = CGSize.zero
    private var focus = CGPoint(x: 0.5, y: 0.5)
    private var enlarged = false

    init(image: UIImage) {
        picture = UIImageView(image: image)
        super.init(frame: .zero)
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        maximumZoomScale = 4
        decelerationRate = .fast
        delegate = self
        picture.isAccessibilityElement = true
        picture.accessibilityTraits = .image
        addSubview(picture)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let image = picture.image, bounds.width > 0, bounds.height > 0, viewport != bounds.size else { return }
        let scale = min(maximumZoomScale, max(minimumZoomScale, zoomScale))
        setZoomScale(minimumZoomScale, animated: false)
        let factor = min(bounds.width / image.size.width, bounds.height / image.size.height)
        picture.frame = CGRect(origin: .zero, size: CGSize(width: image.size.width * factor, height: image.size.height * factor))
        contentSize = picture.bounds.size
        setZoomScale(scale, animated: false)
        centerPicture()
        func offset(_ fraction: CGFloat, length: CGFloat, visible: CGFloat, inset: CGFloat) -> CGFloat {
            min(max(-inset, fraction * length - visible / 2), length - visible + inset)
        }
        contentOffset = CGPoint(
            x: offset(focus.x, length: contentSize.width, visible: bounds.width, inset: contentInset.left),
            y: offset(focus.y, length: contentSize.height, visible: bounds.height, inset: contentInset.top)
        )
        viewport = bounds.size
        rememberFocus()
    }

    private func rememberFocus() {
        guard viewport == bounds.size, !picture.frame.isEmpty else { return }
        focus = CGPoint(x: (bounds.midX - picture.frame.minX) / picture.frame.width,
                        y: (bounds.midY - picture.frame.minY) / picture.frame.height)
    }

    private func centerPicture() {
        let x = max(0, (bounds.width - picture.frame.width) / 2)
        let y = max(0, (bounds.height - picture.frame.height) / 2)
        let insets = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        if contentInset != insets { contentInset = insets }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        rememberFocus()
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard viewport == bounds.size else { return }
        centerPicture()
        rememberFocus()
        let next = zoomScale > minimumZoomScale + 0.01
        guard enlarged != next else { return }
        enlarged = next
        Task { @MainActor [weak self] in
            guard let self, self.enlarged == next else { return }
            self.changed?(next)
        }
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        toggle(at: gesture.location(in: picture))
    }

    func toggle(at point: CGPoint) {
        guard !picture.bounds.isEmpty else { return }
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: animateZoom)
        } else {
            let width = bounds.width / 2
            let height = bounds.height / 2
            let x = min(max(0, point.x), picture.bounds.width)
            let y = min(max(0, point.y), picture.bounds.height)
            zoom(to: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height), animated: animateZoom)
        }
    }
}

private struct AnswerChooser: View {
    let answers: [Record]
    let selected: Record
    let choose: (Record) -> Void
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: {
            Label(L("%ld件", answers.count), image: .pinList)
                .font(.seedSubheadlineBold)
                .foregroundStyle(Color.secondaryInk)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(PinPressStyle())
        .accessibilityValue(Text(verbatim: selected.text))
        .accessibilityIdentifier("choose-answer")
        .popover(isPresented: $presented) {
            ViewThatFits(in: .vertical) {
                choices.fixedSize(horizontal: false, vertical: true)
                ScrollViewReader { scroll in
                    ScrollView { choices }
                        .onAppear { scroll.scrollTo(selected.id, anchor: .top) }
                }
            }
            .frame(idealWidth: 280)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(answers) { item in
                let current = item.id == selected.id
                Button {
                    presented = false
                    choose(item)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Pin(.pinCheck, size: 18)
                            .foregroundStyle(Color.secondaryInk)
                            .opacity(current ? 1 : 0)
                        Text(verbatim: item.text).font(.seedBody)
                            .foregroundStyle(Color.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: LayoutScale.control, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: item.text))
                .accessibilityAddTraits(current ? .isSelected : [])
                .id(item.id)
                if item.id != answers.last?.id { Divider().padding(.leading, 46) }
            }
        }
        .padding(.vertical, 6)
        .background(Color.paper)
    }
}

enum BoardMarker {
    static let name = "Tanuki-Permanent-Marker"
    private static let characters = UIFont(name: name, size: 28).map {
        CTFontCopyCharacterSet($0 as CTFont) as CharacterSet
    }

    static func supports(_ text: String, language: String) -> Bool {
        guard let characters, ["ja", "en", "es", "fr", "de", "it", "pt", "id"].contains(language) else {
            return false
        }
        return text.unicodeScalars.allSatisfy { $0.properties.isWhitespace || characters.contains($0) }
    }
}

struct Whiteboard: View {
    let text: String
    var resume: String?
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var change: AnyTransition {
        if reduce { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.1).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }

    var body: some View {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let marker = !type.isAccessibilitySize && BoardMarker.supports(text, language: language)
        ZStack {
            Color.clear.aspectRatio(compact ? 1.82 : 1.65, contentMode: .fit)
            VStack(spacing: 8) {
                Text(verbatim: text)
                    .font(marker ? .custom(BoardMarker.name, size: compact ? 28 : 32, relativeTo: .title) : .title2.bold())
                    .lineLimit(resume != nil && !type.isAccessibilitySize ? 3 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .rotationEffect(.degrees(marker && text.count <= 18 ? -1.5 : 0))
                    .id(text)
                    .transition(change)
                if let resume {
                    Text(verbatim: resume)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color(red: 0.64, green: 0.16, blue: 0.09))
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.black)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 54)
        }
        .frame(maxWidth: 500)
        .clipped()
        .background {
            GeometryReader { area in
                let board = UIImage(resource: .whiteboard)
                let scale = max(1, area.size.width) / board.size.width
                let edge = board.size.height * 0.16
                Image(uiImage: board)
                    .resizable(capInsets: EdgeInsets(top: edge, leading: 0, bottom: edge * 1.5, trailing: 0))
                    .frame(width: board.size.width, height: area.size.height / scale)
                    .scaleEffect(scale)
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }
            .shadow(color: .black.opacity(0.16), radius: 4, y: 4)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity)
    }
}
