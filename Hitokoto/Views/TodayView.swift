import SwiftUI

struct TodayView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var headerHeight: CGFloat = 0

    var body: some View {
        GeometryReader { area in
            content(height: area.size.height)
        }
    }

    private func content(height: CGFloat) -> some View {
        let compact = height < 690
        let gap: CGFloat = compact ? LayoutScale.rowGap : 16
        let space = height - LayoutScale.pageTop - LayoutScale.tabGap - headerHeight - gap
        let available = model.topic.release <= model.current
        return VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: 12) {
                if available {
                    DateLine(topic: model.topic, now: model.current) { model.topic = $0 }
                } else {
                    Spacer()
                }
                PageMenu {
                    if available {
                        if let latest = Topic.latest(at: model.current), latest.day != model.topic.day {
                            Button(L("最新のお題に戻る"), systemImage: "arrow.uturn.backward") { model.topic = latest }
                        }
                        Button(L("今週のお題を選ぶ"), systemImage: "photo.stack") { model.page = .weekly }
                            .accessibilityIdentifier("weekly")
                        if model.topic != CaptionExample.topic, CaptionExample.topic.release <= model.current {
                            Button(L("柴犬のお題で練習"), systemImage: "text.bubble") { model.receive(.prompt(CaptionExample.topic)) }
                                .accessibilityIdentifier("practice-today")
                        }
                        SharePrompt(topic: model.topic)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            if available {
                PlayView(topic: model.topic, compact: compact, availableHeight: space)
                    .id(model.topic)
                    .transition(reduce ? .identity : .opacity)
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "clock").font(.largeTitle).foregroundStyle(Color.softInk)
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
        .pageScroll(aboveTabs: true)
        .onChange(of: model.tab) { _, tab in
            if tab == .today { model.appeared(model.topic) }
        }
    }
}

struct PlayView: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    @Environment(\.dynamicTypeSize) private var type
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
        VStack(alignment: .leading, spacing: 0) {
            CaptionPhoto(topic: topic, edgeToEdge: true)
                .frame(maxWidth: .infinity, maxHeight: photoHeight(hasAnswer: record != nil))
                .padding(.horizontal, -LayoutScale.margin)
            if let record {
                AnswerText(value: record.text, large: true)
                    .accessibilityIdentifier("answer")
                    .padding(.vertical, compact || type.isAccessibilitySize ? 16 : 24)
            } else {
                Button { model.compose(topic) } label: {
                    VStack(spacing: 8) {
                        if let draft, hasDraft {
                            Text(verbatim: draft)
                                .font(.seedTitle3)
                                .lineLimit(type.isAccessibilitySize ? nil : 3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 8) {
                            if !type.isAccessibilitySize {
                                Image(systemName: "pencil").font(.title2.weight(.medium))
                                    .foregroundStyle(Color.mainInk)
                                    .accessibilityHidden(true)
                            }
                            Text(verbatim: writeLabel)
                                .font(hasDraft ? .seedSubheadlineBold : .seedTitle2)
                                .foregroundStyle(hasDraft ? Color.mainInk : Color.ink)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .captionSpace(verticalInset: compact && type >= .accessibility4 ? 8 : 16)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: writeLabel))
                .accessibilityValue(Text(verbatim: hasDraft ? (draft ?? "") : ""))
                .accessibilityIdentifier("write")
                .padding(.top, compact ? 20 : 32)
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
                        Image(systemName: readingExamples ? "chevron.up" : "chevron.down").font(.caption.bold())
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
                Text(L("このiPhoneから削除します。元に戻せません。ほかのアプリで共有した画像や文章は残ります。"))
            } else if model.timeline.showsPublished(record) && model.journal.isLastPublished(record) {
                Text(L("このiPhoneのひとことと、アプリ内の投稿を削除します。元に戻せません。このお題の投稿は読めなくなります。ほかのアプリで共有した画像や文章は残ります。"))
            } else {
                Text(L("このiPhoneのひとことと、アプリ内の投稿を削除します。元に戻せません。ほかのアプリで共有した画像や文章は残ります。"))
            }
        }
    }

    private func photoHeight(hasAnswer: Bool) -> CGFloat? {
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
                        Label(item.text, systemImage: "checkmark")
                    } else {
                        Text(verbatim: item.text)
                    }
                }
            }
        } label: {
            Label(L("%ld件", answers.count), systemImage: "list.bullet")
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
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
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
                Image(systemName: "pencil").font(.body.weight(.medium))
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
        .accessibilityIdentifier("write-again")
    }

    private func share(_ record: Record) -> some View {
        Button { model.share(record) } label: {
            Label(L("ひとこと付きで共有"), systemImage: "square.and.arrow.up")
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
                    Image(systemName: record.publication == nil && record.deliveries.isEmpty ? "lock" : "person.2")
                }
                Text(verbatim: model.timeline.visibilityLabel(for: record))
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down").font(.caption).dynamicTypeSize(...DynamicTypeSize.accessibility2)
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
                Label(L("共有文をコピー"), systemImage: "doc.on.doc")
            }
            SharePrompt(topic: record.topic)
            Button(role: .destructive) { deleting = record } label: {
                Label(L("ひとことを削除"), systemImage: "trash")
            }.accessibilityIdentifier("delete-record")
        } label: {
            Image(systemName: copied ? "checkmark" : "ellipsis")
                .font(.system(size: 18, weight: .medium))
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
    @Environment(\.dismiss) private var dismiss
    let topic: Topic
    @State private var zoomed = false
    var body: some View {
        GeometryReader { frame in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                ScrollView([.horizontal, .vertical]) {
                    TopicImage(topic: topic, radius: 0)
                        .frame(width: frame.size.width * (zoomed ? 2 : 1))
                        .frame(minHeight: frame.size.height)
                        .onTapGesture(count: 2) { zoomed.toggle() }
                }.defaultScrollAnchor(.center).scrollDisabled(!zoomed)
                HStack {
                    Button { zoomed.toggle() } label: { Image(systemName: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass") }
                        .accessibilityLabel(zoomed ? L("縮小") : L("拡大"))
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L("閉じる"))
                }.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).tint(.white).padding()
            }
        }
        .preferredColorScheme(.dark)
    }
}
