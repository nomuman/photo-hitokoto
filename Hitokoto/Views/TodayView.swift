import SwiftUI

struct TodayView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    @State private var headerHeight: CGFloat = 0

    var body: some View {
        GeometryReader { area in
            content(height: area.size.height, layout: PromptLayout(width: area.size.width, type: type, height: area.size.height))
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
                    DateLine(topic: model.topic, now: model.current, allowsReturn: true) { model.topic = $0 }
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
        .pageScroll(aboveTabs: true, width: layout.pageWidth, centered: layout.paired)
        .onChange(of: model.tab) { _, tab in
            if tab == .today { model.appeared(model.topic) }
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
    @State private var writeHeight: CGFloat = 0
    @State private var selectedID: String?
    @State private var deleting: Record?
    @State private var errorText: String?
    @State private var copied = false
    @State private var readingExamples = false

    private var draft: String? { model.journal.drafts[topic.id] }
    private var hasDraft: Bool { draft?.clean.isEmpty == false }
    private var writeLabel: String { hasDraft ? L("下書きのつづき") : L("ひとことを書く") }

    var body: some View {
        let answers = model.journal.answers(for: topic)
        let record = answers.first { $0.id == (selectedID ?? initialRecordID) } ?? answers.first
        let stack = layout.stack()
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
        .onChange(of: record?.id, initial: true) { _, id in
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
                    do { try await model.delete(record); errorText = nil }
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
                Whiteboard(text: record.text, compact: compact)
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
                .accessibilityIdentifier("write")
                .padding(.top, layout.paired ? 0 : (compact ? 12 : 32))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { writeHeight = $0 }
            }
            if let record {
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        scope(record).fixedSize()
                        Spacer(minLength: 0)
                        recordActions(record, answers: answers)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        scope(record)
                        recordActions(record, answers: answers)
                    }
                }
                .padding(.vertical, compact ? 0 : 4)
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
                Button { readingExamples.toggle() } label: {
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
                if readingExamples { CaptionExamples(inJournal: true) }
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

    private func recordActions(_ record: Record, answers: [Record]) -> some View {
        HStack(spacing: 6) {
            if answers.count > 1 {
                choose(answers, record: record)
            }
            share(record)
            more(record)
        }
    }

    private func choose(_ answers: [Record], record: Record) -> some View {
        Menu {
            ForEach(answers) { item in
                Button {
                    selectedID = item.id
                } label: {
                    if item.id == record.id {
                        Label { Text(verbatim: item.text) } icon: { Image(.pinCheck) }
                    } else {
                        Text(verbatim: item.text)
                    }
                }
            }
        } label: {
            Label(L("%ld件", answers.count), image: .pinList)
                .font(.seedSubheadlineBold)
                .foregroundStyle(Color.secondaryInk)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
        }
        .accessibilityIdentifier("choose-answer")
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
            Label(L("ひとこと付きで共有"), image: .pinShare)
                .labelStyle(.iconOnly)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .foregroundStyle(Color.softInk)
                .frame(width: LayoutScale.control, height: LayoutScale.control)
        }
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

struct BigPhoto: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    let topic: Topic
    @State private var zoomed = false
    @State private var sharing: SocialPost?
    var body: some View {
        GeometryReader { frame in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                ScrollView([.horizontal, .vertical]) {
                    TopicImage(topic: topic, radius: 0)
                        .frame(width: frame.size.width * (zoomed ? 2 : 1),
                               height: frame.size.height * (zoomed ? 2 : 1))
                        .onTapGesture(count: 2) { zoomed.toggle() }
                }.defaultScrollAnchor(.center).scrollDisabled(!zoomed)
                HStack {
                    if topic.release <= Date() {
                        Button {
                            model.prepareShare(present: { sharing = $0 }) { try await SocialPost(prompt: topic) }
                        } label: {
                            Image(.pinShare)
                        }
                        .disabled(model.working)
                        .accessibilityLabel(L("お題だけを送る"))
                        .accessibilityIdentifier("share-prompt")
                    }
                    Button { zoomed.toggle() } label: { Image(zoomed ? .pinZoomOut : .pinZoomIn) }
                        .accessibilityLabel(zoomed ? L("縮小") : L("拡大"))
                    Button { dismiss() } label: { Image(.pinClose) }
                        .accessibilityLabel(L("閉じる"))
                }.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).tint(.white).padding()
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $sharing) { ShareSheet(post: $0) }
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

private struct Whiteboard: View {
    let text: String
    var resume: String?
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var type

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
