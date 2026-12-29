import SwiftUI

struct WorldView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    private var timeline: Timeline { model.timeline }
    private var picks: Bool { timeline.shelf == .picks }

    private var title: String {
        switch timeline.shelf {
        case .responses: L("届いた笑い")
        case .portfolio: L("代表作")
        default: timeline.filter == nil ? L("みんなの投稿") : L("このお題の投稿")
        }
    }

    private var visible: [WorldPost] {
        let rows = timeline.posts.filter { $0.visible(in: model.journal) }
        if let read = timeline.alreadyRead { return rows.filter { $0.id != read && !$0.mine } }
        guard picks else { return rows }
        var seen = Set<Topic>()
        return Array(rows.filter { row in row.topic.map { seen.insert($0).inserted } ?? false }.prefix(3))
    }

    private var readID: Int? {
        guard model.tab == .world, timeline.canRead(in: model.journal) else { return nil }
        if case .compose = model.page { return nil }
        if case .visibility = model.page { return nil }
        return timeline.refreshID
    }

    private var locked: Topic? {
        if let target = timeline.filter, !model.journal.hasPublishedAnswer(for: target) || timeline.lockedTopics.contains(target) { return target }
        return timeline.canRead(in: model.journal) ? nil : model.topic
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header.id("top")
                    if let locked {
                        if timeline.filter != nil {
                            photo(locked)
                        } else if locked.release <= model.current {
                            publishFirst(locked)
                                .onChange(of: locked, initial: true) { _, topic in model.appeared(topic) }
                        } else {
                            Text(Problem.future.localizedDescription)
                        }
                        practice
                    } else {
                        reading
                    }
                }
                .columns()
            }
            .onChange(of: timeline.refreshID) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .refreshable { await model.loadWorld(force: true) }
            .padding(.bottom, LayoutScale.tabGap)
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            if timeline.filter != nil || timeline.shelf == .responses || timeline.shelf == .portfolio {
                HStack(spacing: 8) {
                    backButton
                    PageTitle(title: title)
                }
            } else if let locked {
                if locked.release <= model.current {
                    HStack(spacing: 12) {
                        DateLine(topic: locked, now: model.current) { model.topic = $0 }
                        SettingsButton()
                    }
                    .padding(.bottom, 12)
                }
            } else {
                HStack(spacing: 12) {
                    Shelves()
                    Spacer(minLength: 0)
                    SettingsButton()
                }
                .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder private var reading: some View {
        let rows = visible
        let practiceAvailable = model.journal.hasPublishedAnswer(for: CaptionExample.topic) &&
            !timeline.lockedTopics.contains(CaptionExample.topic)
        let local = practiceAvailable ? CaptionExamples.saved(in: model.journal) : []
        let examples = practiceAvailable && timeline.hasLoadedPage && timeline.error == nil && (picks || timeline.filter == CaptionExample.topic) &&
            rows.allSatisfy(\.mine) && timeline.next == nil && timeline.alreadyRead == nil
        if let target = timeline.filter {
            photo(target, showImage: !examples)
        } else if timeline.shelf == .portfolio || timeline.shelf == .responses {
            HStack {
                if timeline.shelf == .portfolio, let pen = rows.first?.pen {
                    Text(verbatim: pen).font(.seedHeadline).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                allPhotos
            }
        }
        if picks {
            ForEach(timeline.weekly) { topic in
                promptLink(topic, title: L("みんなが選んだお題"))
            }
        }
        if examples { CaptionExamples() }
        if timeline.shelf == .liked, !local.isEmpty {
            CaptionExamples(favorites: local)
        }
        ForEach(Array((examples && picks ? [] : rows).enumerated()), id: \.element.id) { index, post in
            if timeline.filter == nil, let topic = post.topic,
               picks || index == 0 || rows[index - 1].topic != topic {
                TopicHeading(topic: topic).padding(.top, index == 0 ? 0 : 24)
            }
            WorldRow(post: post)
                .onAppear { if timeline.shelf == .responses { model.markSeen(post) } }
            if picks, let topic = post.topic {
                PromptActions(topic: topic) { model.showWorld(topic, after: post) }
            }
            Divider()
        }
        let prompts = timeline.lockedTopics.filter { !timeline.weekly.contains($0) }
        if !prompts.isEmpty {
            lockedHint
            ForEach(prompts) { topic in
                lockedPhoto(topic)
                Divider()
            }
        }
        if timeline.loading {
            ProgressView().frame(maxWidth: .infinity).padding(16)
        } else if let failure = timeline.error {
            RetryView(message: failure) {
                Task { await model.loadWorld(more: timeline.next != nil, force: true) }
            }
        } else if !picks && timeline.next != nil {
            if rows.isEmpty && timeline.lockedTopics.isEmpty {
                Text(hiddenOthers ? L("表示できる投稿はありません") : L("このページに読める投稿はありません。"))
                    .font(.seedSubheadline).foregroundStyle(Color.softInk).padding(.top, 12)
            }
            Button(L("もっと見る")) { Task { await model.loadWorld(more: true) } }
                .buttonStyle(ActionStyle(level: .secondary))
                .frame(maxWidth: .infinity, minHeight: LayoutScale.action)
                .accessibilityIdentifier("next-page")
        } else if timeline.hasLoadedPage && (timeline.shelf != .liked || local.isEmpty) {
            if hiddenOthers && rows.allSatisfy(\.mine) {
                hiddenNotice
            } else if timeline.lockedTopics.isEmpty && !examples &&
                        (rows.isEmpty || (timeline.shelf == .latest && rows.allSatisfy(\.mine))) {
                empty
            }
        }
        if rows.isEmpty && !examples && !timeline.loading && timeline.error == nil && timeline.hasLoadedPage {
            if picks || (timeline.shelf == .latest && timeline.onlyOtherTopics) {
                answeredPhotos
            }
            if picks { practice }
        }
    }

    @ViewBuilder private var practice: some View {
        let topic = CaptionExample.topic
        if !model.journal.hasPublishedAnswer(for: topic), topic != locked, !timeline.lockedTopics.contains(topic), topic.release <= model.current {
            promptLink(topic, title: L("柴犬のお題で練習"), inJournal: true)
                .accessibilityIdentifier("practice")
        }
    }

    private var answeredPhotos: some View {
        let answered = Set(model.journal.published.map(\.topic)).filter { !timeline.lockedTopics.contains($0) }.sorted { $0.number > $1.number }
        return ForEach(answered.prefix(3)) { topic in
            promptLink(topic, title: topic.title)
                .accessibilityIdentifier("answered-\(topic.id)")
        }
    }

    private func promptLink(_ topic: Topic, title: String, inJournal: Bool = false) -> some View {
        Button {
            if inJournal { model.receive(.prompt(topic)) }
            else { model.showWorld(topic) }
        } label: {
            HStack(spacing: LayoutScale.rowGap) {
                TopicImage(topic: topic).frame(width: type.isAccessibilitySize ? 72 : LayoutScale.rowPhoto)
                Text(verbatim: title).font(.seedSubheadlineBold)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Image(systemName: "chevron.forward").font(.caption)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, 8)
    }

    @ViewBuilder private var backButton: some View {
        if model.canReturnToReading {
            Button { model.returnToReading() } label: {
                Image(systemName: "chevron.backward").frame(width: LayoutScale.control, height: LayoutScale.control)
            }
            .accessibilityIdentifier("reader-back")
            .accessibilityLabel(L("戻る"))
            .padding(.leading, -LayoutScale.edgeControlInset)
        }
    }

    private var allPhotos: some View {
        Button(L("投稿一覧を見る")) { model.showWorld(nil) }
            .buttonStyle(ActionStyle(level: .secondary))
            .accessibilityIdentifier("all-photos")
    }

    @ViewBuilder private func photo(_ topic: Topic, showImage: Bool = true) -> some View {
        let unlocked = model.journal.hasPublishedAnswer(for: topic) && !timeline.lockedTopics.contains(topic)
        let tools = showImage && unlocked
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(verbatim: topic.title).font(.seedSubheadline).fixedSize()
                Spacer(minLength: 4)
                if tools { photoTools(topic) }
                allPhotos.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: topic.title).font(.seedSubheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    allPhotos
                    Spacer(minLength: 0)
                    if tools { photoTools(topic) }
                }
            }
        }
        .frame(minHeight: LayoutScale.control)
        .padding(.bottom, 8)
        if showImage {
            if unlocked {
                CaptionPhoto(topic: topic)
            } else {
                publishFirst(topic)
            }
        }
    }

    private func photoTools(_ topic: Topic) -> some View {
        HStack(spacing: 0) {
            AnswerAction(topic: topic)
                .accessibilityLabel(L("自分の答えを見る"))
            SharePrompt(topic: topic)
                .accessibilityLabel(L("お題だけを送る"))
        }
        .labelStyle(.iconOnly)
    }

    private var lockedHint: some View {
        let message = L("自分のひとことを公開している間だけ、同じお題の投稿が読めます。")
        return Label(message, systemImage: "lock")
            .font(.seedBody)
            .lineSpacing(3)
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, type.isAccessibilitySize ? 12 : 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: message))
            .accessibilityIdentifier("world-locked")
    }

    @ViewBuilder private func publishFirst(_ topic: Topic) -> some View {
        if let record = promptRecord(topic) {
            CaptionPhoto(topic: topic)
                .frame(maxHeight: type.isAccessibilitySize ? 155 : 235)
                .frame(maxWidth: .infinity)
            AnswerText(value: record.text)
                .padding(.top, 16)
                .accessibilityIdentifier("locked-answer")
            Label(model.timeline.visibilityLabel(for: record), systemImage: "lock")
                .font(.seedFootnote).foregroundStyle(Color.softInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            Divider()
        } else {
            CaptionPhoto(topic: topic)
                .frame(maxHeight: type.isAccessibilitySize ? 164 : nil)
                .frame(maxWidth: .infinity)
        }
        lockedHint
        Button(actionTitle(topic)) { openPrompt(topic) }
            .buttonStyle(ActionStyle(level: .main))
            .disabled(model.working)
            .accessibilityIdentifier("answer-world-\(topic.id)")
        SharePrompt(topic: topic)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        Divider()
    }

    private func actionTitle(_ topic: Topic) -> String {
        if let record = promptRecord(topic) {
            return record.publication == nil && record.deliveries.isEmpty ? L("公開範囲を確認") : L("公開状態を確認")
        }
        return model.journal.drafts[topic.id]?.clean.isEmpty == false ? L("下書きのつづき") : L("ひとことを書く")
    }

    private func promptRecord(_ topic: Topic) -> Record? {
        if model.journal.drafts[topic.id]?.clean.isEmpty == false { return nil }
        return model.journal.answers(for: topic).first
    }

    private func openPrompt(_ topic: Topic) {
        if let record = promptRecord(topic) {
            model.page = .visibility(record.id)
        } else {
            model.compose(topic)
        }
    }

    private func lockedPhoto(_ topic: Topic) -> some View {
        Button { openPrompt(topic) } label: {
            HStack(spacing: LayoutScale.rowGap) {
                TopicImage(topic: topic).frame(width: LayoutScale.rowPhoto)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: topic.title).font(.seedCaption).foregroundStyle(Color.softInk)
                    Text(actionTitle(topic)).font(.seedSubheadlineBold)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Color.softInk)
            }
            .padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.working)
        .accessibilityIdentifier("answer-world-\(topic.id)")
    }

    private var hiddenOthers: Bool {
        timeline.posts.contains { !$0.mine && $0.id != timeline.alreadyRead && !$0.visible(in: model.journal) }
    }

    private var hiddenNotice: some View {
        VStack(spacing: 12) {
            Text(L("表示できる投稿はありません"))
                .accessibilityIdentifier("hidden-posts")
            Button(L("設定を開く")) { model.page = .settings }
                .buttonStyle(ActionStyle(level: .secondary))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private static let emptyArtwork = LaunchFrames()?.image(at: 17)

    private var empty: some View {
        VStack(spacing: 16) {
            if timeline.filter == nil && timeline.lockedTopics.isEmpty && timeline.posts.isEmpty {
                if let image = Self.emptyArtwork {
                    Image(decorative: image, scale: 3).resizable().scaledToFit().frame(width: 116)
                }
            }
            Text(emptyMessage)
                .font(timeline.filter == nil ? .seedHeadline : .seedSubheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("empty-world")
            if timeline.shelf == .liked && timeline.posts.isEmpty { allPhotos }
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.top, timeline.filter == nil ? 64 : 24)
    }

    private var emptyMessage: String {
        if timeline.alreadyRead != nil { return L("ほかの答えはまだありません") }
        if timeline.onlyOtherTopics { return L("このページに読める投稿はありません。") }
        switch timeline.shelf {
        case .liked, .responses, .portfolio, .picks: return L("まだありません")
        case .latest: return timeline.filter == nil ? L("まだ投稿はありません") : L("このお題には、まだほかの投稿がありません")
        }
    }
}

private struct Shelves: View {
    @Environment(Notebook.self) private var model

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { buttons }.fixedSize(horizontal: true, vertical: false)
            Menu {
                Picker(L("みんなの投稿"), selection: Binding(
                    get: { model.timeline.shelf }, set: { model.showShelf($0) }
                )) {
                    Text(L("おすすめ")).tag(Shelf.picks)
                    Text(L("新着")).tag(Shelf.latest)
                    Text(L("笑った作品")).tag(Shelf.liked)
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentTitle)
                    Image(systemName: "chevron.down").font(.caption)
                }
                .font(.seedSubheadlineBold)
                .foregroundStyle(Color.ink)
                .frame(minHeight: LayoutScale.control)
                .overlay(alignment: .bottom) { SelectionRule() }
            }
            .accessibilityIdentifier("shelf-menu")
        }
    }

    private var currentTitle: String {
        switch model.timeline.shelf {
        case .latest: L("新着")
        case .liked: L("笑った作品")
        default: L("おすすめ")
        }
    }

    @ViewBuilder private var buttons: some View {
        item(.picks, L("おすすめ"))
        item(.latest, L("新着"))
        item(.liked, L("笑った作品"))
    }

    private func item(_ shelf: Shelf, _ label: String) -> some View {
        let chosen = model.timeline.shelf == shelf
        return Button { model.showShelf(shelf) } label: {
            Text(label)
                .font(chosen ? .seedHeadline : .seedBody)
                .foregroundStyle(chosen ? Color.secondaryInk : Color.softInk)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if chosen { SelectionRule() }
                }
        }
        .accessibilityIdentifier("shelf-" + shelf.rawValue)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .buttonStyle(.plain)
    }
}

private struct AnswerAction: View {
    @Environment(Notebook.self) private var model
    let topic: Topic

    var body: some View {
        Button { model.receive(.prompt(topic)) } label: {
            Label(L("自分の答えを見る"), systemImage: "book")
                .font(.seedSubheadline)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(ActionStyle(level: .tertiary))
        .accessibilityIdentifier("my-answer-\(topic.id)")
    }
}

private struct PromptActions: View {
    let topic: Topic
    var isExample = false
    let next: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                nextButton.fixedSize()
                Spacer(minLength: 4)
                AnswerAction(topic: topic).fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                nextButton
                AnswerAction(topic: topic)
            }
        }
        .padding(.bottom, 12)
    }

    private var nextButton: some View {
        Button(action: next) {
            HStack(spacing: 6) {
                Text(isExample ? L("次の作例") : L("別の答え"))
                    .font(.seedSubheadlineBold)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
            }
            .frame(minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(ActionStyle(level: .secondary))
        .accessibilityIdentifier("more-answers-" + topic.id)
    }
}

struct CaptionExamples: View {
    @Environment(Notebook.self) private var model
    @State private var index = 0
    var favorites = [CaptionExample]()
    var inJournal = false

    static func saved(in journal: Journal) -> [CaptionExample] {
        CaptionExample.allCases.filter { journal.favoriteExamples?.contains($0.key) == true }
    }

    var body: some View {
        let topic = CaptionExample.topic
        let entries = favorites.isEmpty ? CaptionExample.allCases : favorites
        let position = index % entries.count
        let example = entries[position]
        let key = example.key
        let liked = model.journal.favoriteExamples?.contains(key) == true
        VStack(alignment: .leading, spacing: 0) {
            Text(L("作例"))
                .font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
                .padding(.vertical, 12)
                .accessibilityAddTraits(.isHeader)
            if !inJournal { CaptionPhoto(topic: topic) }
            Text(verbatim: example.text)
                .font(.seedTitle2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
                .padding(.bottom, 6)
                .accessibilityIdentifier("example")
            HStack {
                Menu {
                    Button(L("作例を送る")) {
                        model.prepareShare { try await SocialPost(example: example) }
                    }
                    SharePrompt(topic: topic)
                } label: {
                    Label(L("SNSで共有"), systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color.softInk)
                        .font(.seedSubheadline).frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                }
                .accessibilityIdentifier("share-example")
                Spacer()
                Button {
                    model.note { book in
                        var saved = book.favoriteExamples ?? []
                        if liked { saved.remove(key) } else { saved.insert(key) }
                        book.favoriteExamples = saved
                    }
                } label: {
                    LaughFace(active: liked)
                        .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("笑った"))
                .accessibilityIdentifier("like-example")
                .accessibilityAddTraits(liked ? .isSelected : [])
            }
            if entries.count > 1 {
                if inJournal {
                    Button(L("次の作例")) { index = (position + 1) % entries.count }
                        .buttonStyle(ActionStyle(level: .secondary))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("next-example")
                } else {
                    PromptActions(topic: topic, isExample: true) { index = (position + 1) % entries.count }
                }
            }
            Divider().padding(.bottom, 16)
        }
    }
}

private struct TopicHeading: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var body: some View {
        Button { model.showWorld(topic) } label: {
            VStack(spacing: 8) {
                HStack {
                    Text(verbatim: topic.title)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption2)
                }
                .font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
                .padding(.vertical, 4)
                TopicImage(topic: topic)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("filter-\(topic.id)")
        .accessibilityHint(L("このお題の投稿を見る"))
    }
}

private struct ReactionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.65 : 1)
    }
}

private struct FlagButton: View {
    let flag: PostFlag
    @Environment(\.locale) private var locale
    @State private var showingDetails = false

    var body: some View {
        let label = L("投稿時の接続元（推定）　%@", flag.name(in: locale))
        Button { showingDetails = true } label: {
            Text(verbatim: flag.emoji)
                .font(.title3)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("post-flag")
        .alert(label, isPresented: $showingDetails) {
            Button(L("閉じる"), role: .cancel) {}
        } message: {
            Text(L("国旗は投稿者の国籍を示すものではありません。VPNなどで実際の場所と異なることがあります。"))
        }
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
            .font(.seedTitle2)
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
            .padding(.bottom, 8)
            if let errorText { ErrorNote(text: errorText).padding(.vertical, 8) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    byline.fixedSize()
                    postDetails.fixedSize()
                    Spacer(minLength: 0)
                    postActions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    byline
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            postDetails.fixedSize()
                            Spacer(minLength: 0)
                            postActions.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            postDetails
                            postActions.frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }
            .frame(minHeight: LayoutScale.control)
            .padding(.bottom, 8)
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
        .confirmWithdrawal(isPresented: $removing, published: model.journal.record(for: post).map(model.journal.isLastPublished) ?? false) {
            perform { try await model.withdraw(post) }
        }
        .alert(L("この人の投稿をすべて隠しますか？"), isPresented: $blocking) {
            Button(L("ブロック"), role: .destructive) {
                model.note { $0.blocked[post.author] = String(post.author.prefix(6)) }
            }
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("この人の投稿がすべて見えなくなります。設定の「ブロックと非表示」から解除できます。"))
        }
    }

    @ViewBuilder private var byline: some View {
        if post.featured == true, model.timeline.shelf != .portfolio {
            Button { model.showShelf(.portfolio, author: post.author) } label: {
                HStack(spacing: 4) {
                    if let pen = post.pen { Text(verbatim: pen) }
                    Text(L("代表作"))
                    Image(systemName: "chevron.forward").font(.caption2)
                }
                .font(.seedFootnoteBold)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: LayoutScale.control)
            }
            .buttonStyle(ActionStyle(level: .secondary))
            .accessibilityIdentifier("artist-" + post.id)
        }
    }

    private var postDetails: some View {
        HStack(spacing: 8) {
            if let flag = post.flag { FlagButton(flag: flag) }
            if post.mine {
                Text(L("自分の投稿")).font(.seedFootnote).foregroundStyle(Color.softInk)
            }
            if post.best || post.slotBest == true {
                Label(post.best ? L("今日のベスト") : L("この写真のベスト"), systemImage: "rosette")
                    .font(.seedFootnoteBold).foregroundStyle(Color.tertiaryInk)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var postActions: some View {
        HStack(spacing: 6) {
            if pending { ProgressView() }
            laugh
            options
        }
    }

    private var laugh: some View {
        Button { perform { try await model.laugh(post) } } label: {
            HStack(spacing: 6) {
                LaughFace(active: post.reacted || (post.mine && post.laughs > 0))
                    .animation(reduce ? nil : .spring(duration: 0.28, bounce: 0.4), value: post.reacted)
                if post.reacted || post.mine {
                    if post.laughs > 0 { Text(verbatim: post.laughs.formatted()).monospacedDigit() }
                }
            }
            .font(.seedSubheadline)
            .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
            .foregroundStyle(Color.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(ReactionStyle())
        .disabled(post.mine || model.working || post.reacted)
        .accessibilityLabel(L("笑った"))
        .accessibilityValue(post.reacted || post.mine ? post.laughs.formatted() : "")
        .accessibilityAddTraits(post.reacted ? .isSelected : [])
        .accessibilityIdentifier("laugh-\(post.id)")
    }

    private var options: some View {
        Menu {
            if post.mine {
                if post.flag != nil {
                    Button(L("国旗を外す")) { perform { try await model.removeFlag(post) } }
                        .accessibilityIdentifier("remove-flag")
                }
                Button(L("公開を取り消す"), role: .destructive) { removing = true }
                    .accessibilityIdentifier("unpublish-world")
            } else {
                if let topic = post.topic { SharePrompt(topic: topic) }
                Button(L("この投稿を隠す")) { model.note { $0.hidden.insert(post.id) } }
                Button(L("この人をブロック")) { blocking = true }
                Button(L("通報する"), role: .destructive) { report = true }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.softInk)
                .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
        }
        .disabled(model.working)
        .padding(.trailing, -LayoutScale.edgeControlInset)
        .accessibilityLabel(L("投稿の操作"))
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

struct SampleViewContent: View {
    private let examples = [
        ("en", "This meeting could have been a walk."),
        ("ko", "오늘부터 간식은 두 배입니다."),
        ("es", "¿Quién se ha comido mi informe?"),
        ("ja", "散歩の件、持ち帰ります。")
    ]

    var body: some View {
        Group {
            VStack(alignment: .leading, spacing: 12) {
                TopicImage(topic: Topic(day: 0, slot: .evening))
                    .frame(maxHeight: 182)
                    .frame(maxWidth: .infinity)
                Text(L("翻訳はこのiPhoneで行います。言語の追加は「翻訳」から。"))
                    .font(.seedSubheadline)
                    .lineSpacing(2)
                    .foregroundStyle(Color.softInk)
                ForEach(examples, id: \.0) { source, caption in
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: Locale.current.localizedString(forLanguageCode: source) ?? source)
                            .font(.seedFootnote)
                            .foregroundStyle(Color.softInk)
                        TranslatedCaption(caption, sourceLanguage: source)
                            .font(.seedHeadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .pageScroll()
            .navigationTitle(L("翻訳の例"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
