import SwiftUI

struct TodayView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GeometryReader { area in
            content(compact: area.size.height < 690)
        }
    }

    private func content(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            PageTitle(title: L("写真でひとこと"), brand: true)
            if model.topic.release <= model.current {
                DateLine(topic: model.topic, now: model.current) { model.topic = $0 }
                PlayView(topic: model.topic, home: true, compact: compact)
                    .id(model.topic)
                    .transition(reduce ? .identity : .opacity)
                Divider()
                Button { model.page = .weekly } label: {
                    Label(L("今週のお題を選ぶ"), systemImage: "photo.stack")
                        .font(.seedSubheadline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("weekly")
                if model.topic != CaptionExample.topic, CaptionExample.topic.release <= model.current {
                    Button { model.receive(.prompt(CaptionExample.topic)) } label: {
                        Label(L("作例のあるお題"), systemImage: "text.bubble")
                            .font(.seedSubheadline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("practice-today")
                }
                if let latest = Topic.latest(at: model.current), latest.day != model.topic.day {
                    Button(L("最新のお題に戻る")) { model.topic = latest }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                Text(Problem.future.localizedDescription)
            }
        }
        .pageScroll()
        .onChange(of: model.tab) { _, tab in
            if tab == .today { model.appeared(model.topic) }
        }
    }
}

struct PlayView: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var home = false
    var compact = false
    var initialRecordID: String?
    @State private var selectedID: String?
    @State private var deleting: Record?
    @State private var errorText: String?
    @State private var copied = false
    @State private var readingExamples = false

    private var draft: String? { model.journal.drafts[topic.id] }
    private var hasDraft: Bool { draft?.clean.isEmpty == false }

    var body: some View {
        let answers = model.journal.answers(for: topic)
        let record = answers.first { $0.id == (selectedID ?? initialRecordID) } ?? answers.first
        VStack(alignment: .leading, spacing: 0) {
            CaptionPhoto(topic: topic)
            if let record {
                HStack {
                    if answers.count > 1 {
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
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("choose-answer")
                    }
                    Spacer(minLength: 0)
                    Button { model.compose(topic) } label: {
                        Label(hasDraft ? L("下書きのつづき") : L("もうひとこと書く"), systemImage: "square.and.pencil")
                            .frame(minHeight: 44)
                    }
                    .disabled(model.working)
                    .accessibilityIdentifier("write-again")
                }
                .font(.seedSubheadline)
                .foregroundStyle(Color.accentInk)
                Text(verbatim: record.text)
                    .font(.seedTitle2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 11 : 22)
                    .accessibilityIdentifier("answer")
                Divider()
                saved(record)
            } else {
                HStack(spacing: 8) {
                    Text(verbatim: "No. " + topic.cardNumber)
                        .font(.seedCaption.monospacedDigit())
                    if topic.repeated { Text(L("再挑戦")).font(.seedCaptionBold) }
                    Spacer()
                    Text(L("AI生成写真")).font(.seedCaption)
                }
                .foregroundStyle(Color.softInk)
                .padding(.top, 10)
                .padding(.bottom, 17)
                if let draft, !draft.clean.isEmpty {
                    Text(verbatim: draft).lineLimit(2).font(.seedBody).padding(.bottom, 12)
                }
                Button {
                    model.compose(topic)
                } label: {
                    Text(hasDraft ? L("下書きのつづき") : L("ひとことを書く"))
                }
                .buttonStyle(Press())
                .accessibilityIdentifier("write")
            }
            if let errorText { ErrorNote(text: errorText).padding(.vertical, 8) }
            if topic == CaptionExample.topic, record != nil {
                Button { readingExamples.toggle() } label: {
                    HStack {
                        Text(L("作例を読む"))
                        Image(systemName: readingExamples ? "chevron.up" : "chevron.down").font(.caption.bold())
                    }
                    .font(.seedSubheadline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("practice-read")
                .accessibilityAddTraits(readingExamples ? .isSelected : [])
                if readingExamples { CaptionExamples(inJournal: true) }
            }
            if answers.contains(where: { model.timeline.showsPublished($0) }) {
                Button { model.showWorld(topic) } label: {
                    HStack(spacing: 7) {
                        Text(L("このお題の投稿を見る"))
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    }
                    .font(.seedSubheadline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("see-world")
                .padding(.top, compact ? 0 : 6)
            } else if let record {
                Button { model.page = .visibility(record.id) } label: {
                    HStack(spacing: 7) {
                        Label(record.publication == nil && record.deliveries.isEmpty ? L("公開すると、このお題の投稿が読めます") : L("公開状態を確認"), systemImage: "lock")
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    }
                    .font(.seedSubheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.working)
                .accessibilityIdentifier("world-visibility")
            } else {
                Label(hasDraft ? L("自分のひとことを公開している間だけ、同じお題の投稿が読めます。") : L("公開すると、このお題の投稿が読めます"), systemImage: "lock")
                    .font(.seedFootnote).foregroundStyle(Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("answer-first")
            }
            if home, topic == Topic.latest(at: model.current), record == nil {
                let next = Topic.next(at: model.current)
                Text(L("次のお題は%@", next.time))
                    .font(.seedFootnote).foregroundStyle(Color.softInk)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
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

    @ViewBuilder private func saved(_ record: Record) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                scope(record).fixedSize()
                Spacer(minLength: 0)
                duration(record).fixedSize()
                more(record)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    scope(record)
                    Spacer()
                    more(record)
                }
                duration(record)
            }
        }
        .padding(.vertical, compact ? 2 : 9)
        if copied {
            Text(L("共有文をコピーしました")).font(.seedFootnote).padding(.bottom, 10)
                .task {
                    try? await Task.sleep(for: .seconds(3))
                    copied = false
                }
        }
        Button { model.share(record) } label: {
            Label(L("ひとこと付きで共有"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(Press())
        .accessibilityIdentifier("share-record")
        .accessibilityHint(L("写真とひとことを1枚にして、共有先を選びます。"))
    }

    private func duration(_ record: Record) -> some View {
        Text(verbatim: L("AI生成写真") + "  ·  " + L("考えた時間 %@", record.seconds.thinkingTime))
            .font(.seedFootnote.monospacedDigit()).foregroundStyle(Color.softInk)
    }

    private func scope(_ record: Record) -> some View {
        Button { model.page = .visibility(record.id) } label: {
            HStack(spacing: 6) {
                Image(systemName: record.publication == nil && record.deliveries.isEmpty ? "lock" : "person.2")
                Text(verbatim: model.timeline.visibilityLabel(for: record))
                Image(systemName: "chevron.down").font(.caption)
            }
            .font(.seedSubheadline)
            .foregroundStyle(model.timeline.showsPublished(record) ? Color.accentInk : Color.ink)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .disabled(model.working)
        .accessibilityIdentifier("visibility")
        .accessibilityHint(L("公開範囲を確認したり変更したりできます。"))
        .buttonStyle(.plain)
    }

    private func more(_ record: Record) -> some View {
        Menu {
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
            Image(systemName: "ellipsis")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .tint(Color.ink)
        .disabled(model.working)
        .accessibilityLabel(L("ひとことの操作"))
        .accessibilityIdentifier("more-record")
        .padding(.trailing, -8)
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
                }.scrollDisabled(!zoomed)
                HStack {
                    Button { zoomed.toggle() } label: { Image(systemName: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass") }
                        .accessibilityLabel(zoomed ? L("縮小") : L("拡大"))
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L("閉じる"))
                }.buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.large).tint(.white).padding()
            }
        }
        .preferredColorScheme(.dark)
    }
}
