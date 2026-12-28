import SwiftUI

struct WorldView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.scenePhase) private var phase
    private var timeline: Timeline { model.timeline }

    private var readID: Int? {
        guard model.tab == .world, timeline.canRead(in: model.journal) else { return nil }
        if case .compose = model.page { return nil }
        if case .visibility = model.page { return nil }
        return timeline.refreshID
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    PageTitle(title: L("世界のひとこと")).id("top").padding(.bottom, 18)
                    if let target = timeline.filter {
                        HStack {
                            Text(verbatim: target.title).font(.subheadline)
                            Spacer()
                            Button(L("すべてのお題")) { model.showWorld(nil) }
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                .accessibilityIdentifier("all-photos")
                        }
                        CaptionPhoto(topic: target)
                    }
                    if let target = timeline.filter, !model.journal.hasPublishedAnswer(for: target) || timeline.lockedTopics.contains(target) {
                        publishFirst(target)
                    } else if timeline.canRead(in: model.journal) {
                        feed
                    } else if model.topic.release <= model.current {
                        DateLine(topic: model.topic, now: model.current) { model.topic = $0 }
                        CaptionPhoto(topic: model.topic)
                            .onChange(of: model.topic, initial: true) { _, topic in model.appeared(topic) }
                        publishFirst(model.topic)
                    } else {
                        Text(Problem.future.localizedDescription)
                    }
                }
                .columns()
            }
            .onChange(of: timeline.filter) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .refreshable { await model.loadWorld(force: true) }
            .canvas()
        }
        .task(id: readID) {
            if readID != nil { await model.loadWorld() }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active, readID != nil {
                Task { await model.loadWorld() }
            }
        }
    }

    @ViewBuilder private var feed: some View {
        let rows = timeline.posts.filter { $0.visible(in: model.journal) }
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, post in
            if timeline.filter == nil, let topic = post.topic, index == 0 || rows[index - 1].topic != topic {
                TopicHeading(topic: topic).padding(.top, index == 0 ? 0 : 26)
            }
            WorldRow(post: post)
            Divider()
        }
        if !timeline.lockedTopics.isEmpty {
            lockedHint
            ForEach(timeline.lockedTopics) { topic in
                Button { openPrompt(topic) } label: {
                    HStack(spacing: 14) {
                        TopicImage(topic: topic).frame(width: 84)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: topic.title).font(.caption).foregroundStyle(Color.softInk)
                            Text(actionTitle(topic)).font(.subheadline.weight(.semibold))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Color.softInk)
                    }
                    .padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.working)
                .accessibilityIdentifier("answer-world-\(topic.id)")
                Divider()
            }
        }
        if timeline.loading {
            ProgressView().frame(maxWidth: .infinity).padding(30)
        } else if let failure = timeline.error {
            ErrorNote(text: failure).padding(.top, 23)
            Button(L("もう一度読む")) { Task { await model.loadWorld(more: timeline.next != nil, force: true) } }
                .frame(minHeight: 50).accessibilityIdentifier("retry-page")
        } else if timeline.next != nil {
            Button(L("もっと見る")) { Task { await model.loadWorld(more: true) } }
                .frame(maxWidth: .infinity, minHeight: 54)
                .accessibilityIdentifier("next-page")
        } else if rows.isEmpty && timeline.lockedTopics.isEmpty {
            empty
        }
    }

    private var lockedHint: some View {
        Label(L("自分のひとことを公開している間だけ、みんなの答えが読めます。"), systemImage: "lock")
            .font(.subheadline).foregroundStyle(Color.softInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 16)
            .accessibilityIdentifier("world-locked")
    }

    @ViewBuilder private func publishFirst(_ topic: Topic) -> some View {
        lockedHint
        Button(actionTitle(topic)) { openPrompt(topic) }
            .buttonStyle(Press())
            .disabled(model.working)
            .accessibilityIdentifier("answer-world-\(topic.id)")
    }

    private func actionTitle(_ topic: Topic) -> String {
        if let record = model.journal.records[topic.id] {
            return record.publication == nil ? L("公開範囲を選ぶ") : L("公開状態を確認")
        }
        return model.journal.drafts[topic.id]?.clean.isEmpty == false ? L("下書きのつづき") : L("ひとことを書く")
    }

    private func openPrompt(_ topic: Topic) {
        model.appeared(topic)
        model.page = model.journal.records[topic.id] == nil ? .compose(topic) : .visibility(topic)
    }

    private var empty: some View {
        VStack(spacing: 15) {
            if timeline.filter == nil {
                Image("Print").resizable().scaledToFit().frame(maxHeight: 132).accessibilityHidden(true)
            }
            Text(timeline.posts.isEmpty ? L("まだ投稿はありません") : L("表示できる投稿はありません"))
                .font(.headline).accessibilityIdentifier("empty-world")
            if #available(iOS 18, *) {
                Button(L("翻訳の例を見る")) { model.page = .sample }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("sample")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, timeline.filter == nil ? 60 : 30)
    }
}

private struct TopicHeading: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var body: some View {
        Button { model.showWorld(topic) } label: {
            VStack(spacing: 9) {
                HStack {
                    Text(verbatim: topic.title)
                    Spacer()
                    Text(verbatim: "No. " + topic.cardNumber)
                    Image(systemName: "chevron.forward").font(.caption2)
                }
                .font(.subheadline).foregroundStyle(Color.softInk)
                TopicImage(topic: topic)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("filter-\(topic.id)")
        .accessibilityHint(L("この写真の投稿を見る"))
    }
}

private struct WorldRow: View {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    let post: WorldPost
    @State private var report = false
    @State private var removing = false
    @State private var blocking = false
    @State private var errorText: String?
    @State private var pending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if post.mine {
                    Text(verbatim: post.message)
                } else {
                    TranslatedCaption(post.message)
                }
            }
            .font(.system(.title3, weight: .semibold))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 18)
            if let errorText { ErrorNote(text: errorText).padding(.top, 8) }
            HStack(spacing: 12) {
                if post.mine {
                    Text(L("自分の投稿")).font(.footnote).foregroundStyle(Color.softInk)
                }
                if post.best {
                    Label(L("今日のベスト"), systemImage: "rosette")
                        .font(.footnote.weight(.medium)).foregroundStyle(Color.accentInk)
                }
                Spacer(minLength: 0)
                if pending { ProgressView() }
                laugh
                options
            }
            .frame(minHeight: 46)
            .padding(.bottom, 6)
        }
        .confirmationDialog(L("通報する理由"), isPresented: $report, titleVisibility: .visible) {
            ForEach(Report.allCases) { reason in
                Button(reason.label, role: .destructive) {
                    perform { try await model.report(post, reason: reason) }
                }
            }
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("通報すると投稿が非表示になります。"))
        }
        .confirmationDialog(L("公開を取り消しますか？"), isPresented: $removing, titleVisibility: .visible) {
            Button(L("公開を取り消す"), role: .destructive) { perform { try await model.withdraw(post) } }
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("公開を取り消すと、このお題の答えも読めなくなります。手元の記録は残ります。"))
        }
        .confirmationDialog(L("この人の投稿をすべて隠しますか？"), isPresented: $blocking, titleVisibility: .visible) {
            Button(L("ブロック"), role: .destructive) {
                model.note { $0.blocked[post.author] = String(post.author.prefix(6)) }
            }
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("この人の投稿がすべて見えなくなります。設定の「ブロックと非表示」から解除できます。"))
        }
    }

    private var laugh: some View {
        Button { perform { try await model.laugh(post) } } label: {
            HStack(spacing: 6) {
                Image(systemName: post.reacted ? "face.smiling.fill" : "face.smiling")
                    .font(.system(size: 19))
                    .symbolEffect(.bounce, value: post.reacted && !reduce)
                if post.laughs > 0 || post.mine {
                    Text(verbatim: String(post.laughs)).monospacedDigit()
                } else {
                    Text(L("笑った"))
                }
            }
            .font(.subheadline)
            .frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(post.reacted ? Color.accentInk : Color.softInk)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(post.mine || model.working || post.reacted)
        .accessibilityLabel(L("笑った") + " " + String(post.laughs))
        .accessibilityAddTraits(post.reacted ? .isSelected : [])
        .accessibilityIdentifier("laugh-\(post.id)")
    }

    private var options: some View {
        Menu {
            if post.mine {
                Button(L("公開を取り消す"), role: .destructive) { removing = true }
                    .accessibilityIdentifier("unpublish-world")
            } else {
                Button(L("この投稿を隠す")) { model.note { $0.hidden.insert(post.id) } }
                Button(L("この人をブロック")) { blocking = true }
                Button(L("通報する"), role: .destructive) { report = true }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(model.working)
        .padding(.trailing, -8)
        .accessibilityLabel(L("ひとことの操作"))
        .accessibilityIdentifier("options-\(post.id)")
        .tint(Color.softInk)
    }

    private func perform(_ work: @escaping @MainActor () async throws -> Void) {
        guard !pending else { return }
        errorText = nil
        pending = true
        Task {
            defer { pending = false }
            do { try await work() }
            catch { errorText = error.localizedDescription }
        }
    }
}

struct SampleView: View {
    var body: some View {
        NavigationStack {
            SampleViewContent().toolbar { CloseButton() }
        }
    }
}

struct SampleViewContent: View {
    private let examples = [
        ("en", "This meeting could have been a walk."),
        ("ko", "오늘부터 간식은 두 배입니다."),
        ("es", "¿Quién se ha comido mi informe?"),
        ("ja", "散歩の件、持ち帰ります。")
    ]

    var body: some View {
        Group {
            VStack(alignment: .leading, spacing: 18) {
                TopicImage(topic: Topic(day: 0, slot: .evening))
                Text(L("翻訳はこのiPhoneで行います。言語の追加は「翻訳」から。"))
                    .font(.footnote).foregroundStyle(Color.softInk)
                ForEach(examples, id: \.0) { source, caption in
                    Divider()
                    TranslatedCaption(caption, sourceLanguage: source)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .pageScroll()
            .navigationTitle(L("翻訳の例"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
