import SwiftUI

struct WorldView: View {
    @Environment(Notebook.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.readerPath) {
            ReaderPage(timeline: model.rootTimeline)
                .navigationDestination(for: Timeline.self) { timeline in
                    ReaderPage(timeline: timeline)
                }
        }
    }
}

struct ReadingRow: Equatable {
    let size: CGSize
    let type: DynamicTypeSize
    let top: CGFloat
    let aboveCenter: Bool

    init(size: CGSize, type: DynamicTypeSize, viewport: CGRect?, top: CGFloat) {
        self.size = size
        self.type = type
        self.top = (top * 6).rounded() / 6
        aboveCenter = viewport.map { $0.minY < size.height && size.height < $0.midY } ?? false
    }
}

@MainActor
final class ReadingAnchor {
    var offset: CGFloat = 0
    var scrolling = false {
        didSet { if scrolling { reference = nil } }
    }
    private var upperRows = [String: ReadingRow]()
    private var reference: (id: String, row: ReadingRow, offset: CGFloat)?

    func preserve(from previous: [String], to current: [String]) {
        reference = nil
        guard !scrolling, offset > 0, !upperRows.isEmpty,
              let id = previous.last(where: { upperRows[$0] != nil && current.contains($0) }),
              let row = upperRows[id],
              !previous.prefix(while: { $0 != id }).elementsEqual(current.prefix(while: { $0 != id }))
        else { return }
        reference = (id, row, offset)
    }

    func update(_ id: String, row: ReadingRow) -> CGFloat? {
        let old = row.aboveCenter ? upperRows.updateValue(row, forKey: id) : upperRows.removeValue(forKey: id)
        if let saved = reference, saved.id == id {
            reference = nil
            guard saved.row.size.width == row.size.width, saved.row.type == row.type else { return nil }
            let target = max(0, saved.offset + row.top - saved.row.top)
            guard abs(target - offset) > 0.5 else { return nil }
            offset = target
            return target
        }
        guard let old else { return nil }
        return adjust(from: old, to: row)
    }

    func keep(_ ids: Set<String>) -> CGFloat? {
        let removed = upperRows.keys.filter { !ids.contains($0) }
        let height = removed.compactMap { upperRows.removeValue(forKey: $0)?.size.height }.reduce(0, +)
        guard !scrolling, offset > 0, height > 0, !ids.isEmpty else { return nil }
        offset = max(0, offset - height)
        return offset
    }

    func adjust(from old: ReadingRow, to new: ReadingRow) -> CGFloat? {
        let change = new.size.height - old.size.height
        guard !scrolling, offset > 0, old.aboveCenter, old.type == new.type,
              old.size.width == new.size.width, old.size.height > 0, new.size.height > 0,
              abs(change) > 0.5 else { return nil }
        offset = max(0, offset + change)
        return offset
    }
}

private struct ReaderPage: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @State private var viewport = CGSize.zero
    private var layout: PromptLayout { PromptLayout(width: viewport.width, type: type, height: viewport.height) }
    let timeline: Timeline
    @State private var position = ScrollPosition(idType: String.self)
    @State private var anchor = ReadingAnchor()
    @State private var outgoingPhoto: Topic?
    @AccessibilityFocusState private var focusedPost: String?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var nested: Bool { timeline !== model.rootTimeline }
    private var picks: Bool { timeline.shelf == .picks }
    private var isDetail: Bool {
        timeline.filter != nil || timeline.shelf == .responses || timeline.shelf == .portfolio
    }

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
        guard model.tab == .world, model.timeline === timeline, timeline.canRead(in: model.journal) else { return nil }
        if case .compose = model.page { return nil }
        if case .visibility = model.page { return nil }
        return timeline.refreshID
    }

    private var locked: Topic? {
        if let target = timeline.filter, !model.journal.hasPublishedAnswer(for: target) || timeline.lockedTopics.contains(target) { return target }
        return timeline.canRead(in: model.journal) ? nil : model.topic
    }

    var body: some View {
        let rows = visible
        let practiceAvailable = model.journal.hasPublishedAnswer(for: CaptionExample.topic) &&
            !timeline.lockedTopics.contains(CaptionExample.topic)
        let favorites = practiceAvailable && timeline.shelf == .liked ? CaptionExamples.saved(in: model.journal) : []
        let examples = practiceAvailable && timeline.hasLoadedPage && timeline.error == nil &&
            (picks || timeline.filter == CaptionExample.topic) && rows.allSatisfy(\.mine) && timeline.next == nil && timeline.alreadyRead == nil
        let firstPhoto = !isDetail && timeline.weekly.isEmpty && !examples && favorites.isEmpty ? rows.first?.topic : nil
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header(firstPhoto: firstPhoto).padding(.top, LayoutScale.pageTop).id("top")
                    if let locked {
                        if timeline.filter != nil {
                            photo(locked)
                        } else if locked.release <= model.current {
                            publishFirst(locked)
                                .onChange(of: locked, initial: true) { _, topic in model.appeared(topic) }
                        } else {
                            Text(Problem.future.localizedDescription)
                        }
                    } else {
                        reading(rows, firstPhoto: firstPhoto, examples: examples, favorites: favorites)
                    }
                }
                .animation(timeline.hasLoadedPage && !reduceMotion ? .easeOut(duration: 0.15) : nil,
                           value: timeline.hasLoadedPage)
                .coordinateSpace(name: timeline)
                .scrollTargetLayout()
                .columns(top: 0, width: locked == nil ? LayoutScale.column : layout.pageWidth)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
            .defaultScrollAnchor(locked != nil && layout.paired ? .center : .top, for: .alignment)
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, value in anchor.offset = value }
            .onScrollPhaseChange { _, phase in anchor.scrolling = phase.isScrolling }
            .onChange(of: rows.map(\.id)) { previous, current in
                anchor.preserve(from: previous, to: current)
                let kept = Set(current)
                guard let removed = previous.firstIndex(where: { !kept.contains($0) }) else { return }
                let offset = anchor.keep(kept)
                guard model.timeline === timeline, model.tab == .world else { return }
                func survivor(near index: Int) -> String? {
                    previous.dropFirst(index + 1).first(where: kept.contains) ??
                    previous[..<index].last(where: kept.contains) ?? current.first
                }
                if let offset, kept.isSubset(of: previous) {
                    position.scrollTo(y: offset)
                } else if let id = position.viewID(type: String.self), let index = previous.firstIndex(of: id), !kept.contains(id) {
                    position.scrollTo(id: survivor(near: index) ?? "top", anchor: .top)
                }
                if voiceOver && model.confirmation != nil {
                    if let next = survivor(near: removed) { focusedPost = next }
                    else { AccessibilityNotification.ScreenChanged(nil).post() }
                }
            }
            .onChange(of: timeline.location) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .onChange(of: timeline.hasLoadedPage || timeline.error != nil) { _, finished in
                if finished { outgoingPhoto = nil }
            }
            .refreshable { await model.loadWorld(timeline, force: true) }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !nested && isDetail {
                    landingHeader
                }
            }
            .canvas()
        }
        .navigationTitle(nested ? title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(nested ? .visible : .hidden, for: .navigationBar)
        .task(id: readID) {
            if readID != nil { await model.loadWorld(timeline) }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active, readID != nil {
                Task { await model.loadWorld(timeline) }
            }
        }
    }

    private var landingHeader: some View {
        HStack(spacing: 12) {
            Text(verbatim: title)
                .font(.seedHeadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Button { model.showWorld(nil) } label: {
                ViewThatFits(in: .horizontal) {
                    Text(L("投稿一覧を見る")).fixedSize()
                    Pin(.pinAlbum)
                }
            }
            .buttonStyle(ActionStyle(level: .secondary))
            .accessibilityLabel(L("投稿一覧を見る"))
            .accessibilityIdentifier("all-photos")
        }
        .columns(bottom: 0)
        .background(Color.paper)
    }

    private func header(firstPhoto: Topic?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isDetail {
                if let locked {
                    if locked.release <= model.current {
                        DateLine(topic: locked, now: model.current) { model.topic = $0 }
                            .padding(.bottom, 12)
                    }
                } else {
                    Shelves(selected: timeline.shelf) { shelf in
                        guard shelf != timeline.shelf else { return }
                        outgoingPhoto = firstPhoto
                        model.showShelf(shelf)
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private var pendingPhoto: Topic? {
        guard !isDetail, !timeline.hasLoadedPage, timeline.error == nil,
              let topic = outgoingPhoto, model.journal.hasPublishedAnswer(for: topic),
              !timeline.lockedTopics.contains(topic), TopicPhotos.shared.prepared(topic) != nil else { return nil }
        return topic
    }

    @ViewBuilder private func reading(_ rows: [WorldPost], firstPhoto: Topic?, examples: Bool,
                                      favorites: [CaptionExample]) -> some View {
        let preview = favorites.isEmpty ? pendingPhoto : nil
        if let target = timeline.filter {
            photo(target, showImage: !examples)
        } else if timeline.shelf == .portfolio, let pen = rows.first?.pen {
            Text(verbatim: pen).font(.seedHeadline).fixedSize(horizontal: false, vertical: true)
        }
        if picks {
            ForEach(timeline.weekly) { topic in
                promptLink(topic, title: L("みんなが選んだお題"))
            }
        }
        if examples { CaptionExamples() }
        if !favorites.isEmpty {
            CaptionExamples(favorites: favorites)
        }
        if let topic = firstPhoto ?? preview {
            TopicHeading(topic: topic, waiting: firstPhoto == nil)
                .id(topic)
        }
        ForEach(Array((examples && picks ? [] : rows).enumerated()), id: \.element.id) { index, post in
            if timeline.filter == nil, let topic = post.topic,
               index == 0 ? firstPhoto == nil : picks || rows[index - 1].topic != topic {
                TopicHeading(topic: topic)
                    .padding(.top, index == 0 ? 0 : 24)
            }
            VStack(alignment: .leading, spacing: 0) {
                WorldRow(post: post, isPortfolio: timeline.shelf == .portfolio, focus: $focusedPost)
                    .onAppear { if timeline.shelf == .responses { model.markSeen(post) } }
                if picks, let topic = post.topic {
                    PromptActions(topic: topic) { model.showWorld(topic, after: post) }
                }
                Divider()
            }
            .id(post.id)
            .onGeometryChange(for: ReadingRow.self) { [type, timeline] geometry in
                ReadingRow(size: geometry.size, type: type, viewport: geometry.bounds(of: .scrollView),
                           top: geometry.frame(in: .named(timeline)).minY)
            } action: { row in
                guard model.timeline === timeline, model.tab == .world,
                      let y = anchor.update(post.id, row: row) else { return }
                position.scrollTo(y: y)
            }
        }
        let prompts = timeline.lockedTopics.filter { !timeline.weekly.contains($0) }
        if !prompts.isEmpty {
            lockedHint
            ForEach(prompts) { topic in
                lockedPhoto(topic)
                Divider()
            }
        }
        if !timeline.hasLoadedPage && timeline.error == nil {
            VStack(alignment: .leading, spacing: 14) {
                if timeline.filter == nil, favorites.isEmpty, preview == nil {
                    VStack(spacing: 8) {
                        TopicHeading.title(for: model.topic, waiting: true)
                        Color.surface.aspectRatio(LayoutScale.photoAspect, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: LayoutScale.thumbnail))
                    }
                }
                Capsule().fill(Color.surface).frame(height: 14).padding(.top, 10)
                Capsule().fill(Color.surface).frame(maxWidth: 180).frame(height: 14)
            }
            .overlay { DelayedProgress { outgoingPhoto = nil } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("読み込み中…"))
        } else if let failure = timeline.error {
            RetryView(message: failure) {
                Task { await model.loadWorld(timeline, more: timeline.next != nil, force: true) }
            }
        } else if !picks && timeline.next != nil {
            if rows.isEmpty && timeline.lockedTopics.isEmpty {
                Text(hiddenOthers ? L("表示できる投稿はありません") : L("このページに読める投稿はありません。"))
                    .font(.seedSubheadline).foregroundStyle(Color.softInk).padding(.top, 12)
            }
            Button { Task { await model.loadWorld(timeline, more: true) } } label: {
                PendingLabel(pending: timeline.loading) { Text(L("もっと見る")) }
            }
                .buttonStyle(ActionStyle(level: .secondary, pending: timeline.loading))
                .disabled(timeline.loading)
                .frame(maxWidth: .infinity, minHeight: LayoutScale.action)
                .accessibilityIdentifier("next-page")
        } else if timeline.hasLoadedPage && favorites.isEmpty {
            if hiddenOthers && rows.allSatisfy(\.mine) {
                hiddenNotice
            } else if timeline.lockedTopics.isEmpty && !examples &&
                        (rows.isEmpty || (timeline.shelf == .latest && rows.allSatisfy(\.mine))) {
                empty
            }
        }
        if rows.isEmpty, !examples, !timeline.loading, timeline.error == nil, timeline.hasLoadedPage,
           picks || (timeline.shelf == .latest && timeline.onlyOtherTopics) {
            answeredPhotos
        }
    }

    private var answeredPhotos: some View {
        let answered = model.journal.publishedTopics.filter { !timeline.lockedTopics.contains($0) }.sorted { $0.number > $1.number }
        return ForEach(answered.prefix(3)) { topic in
            promptLink(topic, title: topic.title)
                .accessibilityIdentifier("answered-\(topic.id)")
        }
    }

    private func promptLink(_ topic: Topic, title: String) -> some View {
        Button { model.showWorld(topic) } label: {
            HStack(spacing: LayoutScale.rowGap) {
                TopicThumbnail(topic: topic, width: type.isAccessibilitySize ? 72 : LayoutScale.rowPhoto)
                Text(verbatim: title).font(.seedSubheadlineBold)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Pin(.pinForward, size: 14, directional: true)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, 8)
    }

    @ViewBuilder private func photo(_ topic: Topic, showImage: Bool = true) -> some View {
        let unlocked = model.journal.hasPublishedAnswer(for: topic) && !timeline.lockedTopics.contains(topic)
        let tools = showImage && unlocked
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(verbatim: topic.title).font(.seedSubheadline).fixedSize()
                Spacer(minLength: 4)
                if tools { AnswerAction(topic: topic).labelStyle(.iconOnly) }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: topic.title).font(.seedSubheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Spacer(minLength: 0)
                    if tools { AnswerAction(topic: topic).labelStyle(.iconOnly) }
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

    private var lockedHint: some View {
        let message = L("自分のひとことを公開している間だけ、同じお題の投稿が読めます。")
        return Label(message, image: .pinLock)
            .font(.seedBody)
            .lineSpacing(3)
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, type.isAccessibilitySize ? 12 : 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: message))
            .accessibilityIdentifier("world-locked")
    }

    private func publishFirst(_ topic: Topic) -> some View {
        let record = promptRecord(topic)
        let limit: CGFloat? = type.isAccessibilitySize ? 155 : (record == nil ? nil : 235)
        let stack = layout.stack()
        return stack {
            CaptionPhoto(topic: topic)
                .frame(maxWidth: .infinity, maxHeight: layout.paired ? max(156, viewport.height - 136) : limit)
                .frame(width: layout.pictureWidth)
            VStack(alignment: .leading, spacing: 0) {
                if let record {
                    AnswerText(value: record.text)
                        .padding(.top, layout.paired ? 0 : 16)
                        .accessibilityIdentifier("locked-answer")
                    Label(model.timeline.visibilityLabel(for: record), image: .pinLock)
                        .font(.seedFootnote).foregroundStyle(Color.softInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    Divider()
                }
                lockedHint
                Button(actionTitle(topic)) { openPrompt(topic) }
                    .buttonStyle(ActionStyle(level: .main))
                    .disabled(model.working)
                    .accessibilityIdentifier("answer-world-\(topic.id)")
            }
            .frame(maxWidth: .infinity)
        }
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
                TopicThumbnail(topic: topic, width: LayoutScale.rowPhoto)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: topic.title).font(.seedCaption).foregroundStyle(Color.softInk)
                    Text(actionTitle(topic)).font(.seedSubheadlineBold)
                }
                Spacer(minLength: 0)
                Pin(.pinForward, size: 14, directional: true).foregroundStyle(Color.softInk)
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
        Text(L("表示できる投稿はありません"))
            .accessibilityIdentifier("hidden-posts")
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
    }

    private struct EmptyArtwork: View {
        @State private var artwork: LaunchFrames?

        var body: some View {
            Color.clear.frame(width: 116, height: 116)
                .overlay { artwork?.frame(at: 17, side: 116) }
                .task { artwork = await LaunchFrames.store.load() }
        }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            if timeline.filter == nil && timeline.lockedTopics.isEmpty && timeline.posts.isEmpty {
                EmptyArtwork().allowsHitTesting(false).accessibilityHidden(true)
            }
            Text(emptyMessage)
                .font(timeline.filter == nil ? .seedHeadline : .seedSubheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("empty-world")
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
    let selected: Shelf
    let select: (Shelf) -> Void
    @Namespace private var underline
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { buttons }
                .fixedSize(horizontal: true, vertical: false)
                .animation(reduce ? nil : .easeOut(duration: 0.18), value: selected)
            Menu {
                Picker(L("みんなの投稿"), selection: Binding(
                    get: { selected }, set: select
                )) {
                    Text(L("おすすめ")).tag(Shelf.picks)
                    Text(L("新着")).tag(Shelf.latest)
                    Text(L("笑った作品")).tag(Shelf.liked)
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentTitle)
                    Pin(.pinDown, size: 13)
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
        switch selected {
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
        let chosen = selected == shelf
        return Button { select(shelf) } label: {
            ZStack {
                Text(verbatim: label).font(.seedHeadline).hidden().accessibilityHidden(true)
                Text(verbatim: label).font(chosen ? .seedHeadline : .seedBody)
            }
                .foregroundStyle(chosen ? Color.secondaryInk : Color.softInk)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if chosen { SelectionRule().matchedGeometryEffect(id: "shelf", in: underline) }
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
            Label(L("自分の答えを見る"), image: .pinBook)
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
                Pin(.pinForward, size: 14, directional: true)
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
    var journalHeight: CGFloat?
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState private var readingExample: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduce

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
        let inJournal = journalHeight != nil
        let controlsFirst = inJournal && type.isAccessibilitySize
        let next = Button(L("次の作例")) { index = (position + 1) % entries.count }
            .buttonStyle(ActionStyle(level: .secondary))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("next-example")
        let caption = ZStack(alignment: .topLeading) {
            if !controlsFirst {
                ForEach(entries, id: \.key) { entry in
                    Text(verbatim: entry.text).hidden().accessibilityHidden(true)
                }
            }
            Text(verbatim: example.text)
                .accessibilityIdentifier("example")
                .accessibilityFocused($readingExample)
                .accessibilitySortPriority(controlsFirst ? 1 : 0)
                .contentTransition(.opacity)
                .animation(reduce ? nil : .easeOut(duration: 0.14), value: key)
        }
        .font(.seedTitle2)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 20)
        .padding(.bottom, 6)
        .onChange(of: key, initial: true) {
            if inJournal && voiceOver { readingExample = true }
        }
        VStack(alignment: .leading, spacing: 0) {
            Text(L("作例"))
                .font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
                .padding(.vertical, 12)
                .accessibilityAddTraits(.isHeader)
                .accessibilitySortPriority(controlsFirst ? 2 : 0)
            if !inJournal { CaptionPhoto(topic: topic) }
            if !controlsFirst { caption }
            HStack {
                Menu {
                    Button(L("作例を送る")) {
                        model.prepareShare(.example(key)) { try await SocialPost(example: example) }
                    }
                    SharePrompt(topic: topic)
                } label: {
                    PendingLabel(pending: model.preparingShare == .example(key) || model.preparingShare == .prompt(topic)) {
                        Label(L("SNSで共有"), image: .pinShare)
                            .labelStyle(.iconOnly)
                            .foregroundStyle(Color.softInk)
                            .font(.seedSubheadline).frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                    }
                }
                .accessibilityIdentifier("share-example")
                .onChange(of: key) { _, _ in model.cancelShare() }
                .onDisappear {
                    if model.preparingShare == .example(key) || model.preparingShare == .prompt(topic) {
                        model.cancelShare()
                    }
                }
                Spacer()
                if controlsFirst, entries.count > 1 {
                    next
                    Spacer()
                }
                Button {
                    model.toggleExampleReaction(example)
                } label: {
                    LaughFace(active: liked)
                        .id(key)
                        .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("笑った"))
                .buttonStyle(PinPressStyle())
                .accessibilityIdentifier("like-example")
                .accessibilityAddTraits(liked ? .isSelected : [])
            }
            if controlsFirst {
                caption
            } else if entries.count > 1 {
                if inJournal {
                    next.frame(maxWidth: .infinity)
                } else {
                    PromptActions(topic: topic, isExample: true) { index = (position + 1) % entries.count }
                }
            }
            Divider().padding(.bottom, 16)
        }
        .frame(minHeight: controlsFirst ? journalHeight : nil, alignment: .top)
        .accessibilityElement(children: .contain)
    }
}

private struct TopicHeading: View {
    @Environment(Notebook.self) private var model
    let topic: Topic

    var waiting = false

    static func title(for topic: Topic, waiting: Bool) -> some View {
        HStack {
            Text(verbatim: topic.title)
            Spacer()
            Pin(.pinForward, size: 14, directional: true)
        }
        .font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
        .padding(.vertical, 4)
        .opacity(waiting ? 0 : 1)
        .overlay(alignment: .leading) {
            if waiting { Capsule().fill(Color.surface).frame(maxWidth: 120).frame(height: 10) }
        }
    }

    var body: some View {
        Button {
            if !waiting { model.showWorld(topic) }
        } label: {
            VStack(spacing: 8) {
                Self.title(for: topic, waiting: waiting)
                TopicImage(topic: topic)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!waiting)
        .accessibilityHidden(waiting)
        .accessibilityIdentifier("filter-\(topic.id)")
        .accessibilityHint(L("このお題の投稿を見る"))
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
    let post: WorldPost
    let isPortfolio: Bool
    let focus: AccessibilityFocusState<String?>.Binding
    @State private var report = false
    @State private var removing = false
    @State private var blocking = false
    @State private var errorText: String?
    @State private var failedLaugh: Notebook.Confirmation?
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
            .accessibilityFocused(focus, equals: post.id)
            .font(.seedTitle2)
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
            .padding(.bottom, 8)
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
            if let errorText { ErrorNote(text: errorText).padding(.bottom, 8) }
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
                model.note(L("ブロックしました")) { $0.blocked[post.author] = String(post.author.prefix(6)) }
            }
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("この人の投稿がすべて見えなくなります。設定の「ブロックと非表示」から解除できます。"))
        }
    }

    @ViewBuilder private var byline: some View {
        if post.featured == true, !isPortfolio {
            Button { model.showShelf(.portfolio, author: post.author) } label: {
                HStack(spacing: 4) {
                    if let pen = post.pen { Text(verbatim: pen) }
                    Text(L("代表作"))
                    Pin(.pinForward, size: 14, directional: true)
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
                Label(post.best ? L("今日のベスト") : L("この写真のベスト"), image: .pinMedal)
                    .font(.seedFootnoteBold).foregroundStyle(Color.tertiaryInk)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var postActions: some View {
        HStack(spacing: 6) {
            laugh
            options
        }
    }

    private var laugh: some View {
        let showCount = (post.reacted || post.mine) && post.laughs > 0
        return Button { perform(laughing: true) { try await model.laugh(post) } } label: {
            HStack(spacing: 6) {
                PendingLabel(pending: model.pendingLaughs.contains(post.id)) {
                    LaughFace(active: post.reacted || (post.mine && post.laughs > 0), interactive: !post.mine)
                }
                ZStack {
                    Text(verbatim: 0.formatted()).hidden()
                        .overlay {
                            if failedLaugh != nil && !post.reacted {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(Color.warningInk)
                            }
                        }
                    if showCount { Text(verbatim: post.laughs.formatted()) }
                }
                .monospacedDigit()
                .accessibilityHidden(true)
            }
            .font(.seedSubheadline)
            .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
            .foregroundStyle(Color.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(PinPressStyle())
        .disabled(post.mine || pending || model.pendingLaughs.contains(post.id) || model.working || post.reacted)
        .accessibilityLabel(L("笑った"))
        .accessibilityValue(model.pendingLaughs.contains(post.id) ? L("処理中…") :
            (post.reacted || post.mine ? post.laughs.formatted() : failedLaugh?.text ?? ""))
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
                Button(L("この投稿を隠す")) { model.note(L("投稿を隠しました")) { $0.hidden.insert(post.id) } }
                Button(L("この人をブロック")) { blocking = true }
                Button(L("通報する"), role: .destructive) { report = true }
            }
        } label: {
            PendingLabel(pending: pending && !model.pendingLaughs.contains(post.id)) {
                Pin(.pinMore, size: 21)
                    .foregroundStyle(Color.softInk)
                    .frame(width: LayoutScale.control, height: LayoutScale.control).contentShape(Rectangle())
            }
        }
        .disabled(model.working || pending || model.pendingLaughs.contains(post.id))
        .padding(.trailing, -LayoutScale.edgeControlInset)
        .accessibilityLabel(L("投稿の操作"))
        .accessibilityIdentifier("options-\(post.id)")
        .tint(Color.softInk)
    }

    private func perform(laughing: Bool = false, _ work: @escaping @MainActor () async throws -> Void) {
        guard !pending else { return }
        if laughing {
            if let failedLaugh, failedLaugh.id == model.confirmation?.id { model.confirmation = nil }
            failedLaugh = nil
        } else {
            errorText = nil
        }
        pending = true
        Task {
            defer { pending = false }
            do { try await work() }
            catch {
                guard laughing else { errorText = error.localizedDescription; return }
                let failure = Notebook.Confirmation(text: error.localizedDescription)
                failedLaugh = failure
                if model.tab == .world && model.page == nil && model.confirmation?.text != failure.text {
                    model.confirmation = failure
                }
            }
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
                Text(L("翻訳はこの端末で行います。言語の追加は「翻訳」から。"))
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
