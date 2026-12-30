import SwiftUI

struct HistoryEntry: Hashable, Sendable {
    let topic: Topic
    let recordID: String?
    var localDay: DateComponents { DateText.localDay(topic.release) }
}

struct HistoryQuery: Equatable, Sendable {
    let latest: Topic?
    let savedOnly: Bool
    let keyword: String
    let answers: [Topic: [Record]]
    let drafts: [String: String]
    let timeZone: TimeZone

    var entries: [HistoryEntry] {
        guard let latest else { return [] }
        func entry(for topic: Topic) -> HistoryEntry {
            HistoryEntry(topic: topic, recordID: answers[topic]?.first?.id)
        }
        if savedOnly {
            return answers.keys.filter { $0.number <= latest.number }.sorted { $0.number > $1.number }.map(entry)
        }
        return (1...latest.number).reversed().map { index in
            entry(for: Topic(day: (index - 1) / 2, slot: index % 2 == 1 ? .morning : .evening))
        }
    }

    private final class DateTerms {
        let key: String
        let label: String

        init(topic: Topic, timeZone: TimeZone) {
            key = topic.dayKey
            label = DateText.date(topic.release, includeYear: true, timeZone: timeZone)
        }

        func contains(_ text: String) -> Bool {
            key.contains(text) || label.localizedStandardContains(text)
        }
    }

    private static let dates: NSCache<NSString, DateTerms> = {
        let cache = NSCache<NSString, DateTerms>()
        cache.countLimit = 8192
        return cache
    }()

    private func dateMatches(_ topic: Topic) -> Bool {
        let key = "\(timeZone.identifier)/\(topic.number)" as NSString
        if let date = Self.dates.object(forKey: key) { return date.contains(keyword) }
        let date = DateTerms(topic: topic, timeZone: timeZone)
        Self.dates.setObject(date, forKey: key)
        return date.contains(keyword)
    }

    @concurrent
    func matchingEntries() async throws -> [HistoryEntry] {
        try Task.checkCancellation()
        guard !keyword.isEmpty else { return entries }
        var result = [HistoryEntry]()
        for entry in entries {
            try Task.checkCancellation()
            let topic = entry.topic
            if let match = answers[topic]?.first(where: { $0.text.localizedStandardContains(keyword) }) {
                result.append(HistoryEntry(topic: topic, recordID: match.id))
            } else if drafts[topic.id]?.localizedStandardContains(keyword) == true || dateMatches(topic) {
                result.append(entry)
            }
        }
        return result
    }
}

struct HistoryView: View {
    private enum Mode { case all, saved, calendar }
    private enum CalendarState { case unloaded, visible, hidden }
    private let listWidth: CGFloat = 720 - 2 * LayoutScale.margin

    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @Environment(\.timeZone) private var timeZone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var matches: [HistoryEntry]?
    @State private var position = ScrollPosition()
    @State private var savedOnly = false
    @State private var calendar = CalendarState.unloaded
    @State private var selection: Date?
    @State private var search = ""
    @FocusState private var searching: Bool
    @State private var path = [HistoryEntry]()

    private var mode: Mode {
        get { calendar == .visible ? .calendar : savedOnly ? .saved : .all }
        nonmutating set {
            if newValue == .calendar {
                searching = false
                calendar = .visible
            } else {
                let filter = newValue == .saved
                if calendar == .visible {
                    calendar = .hidden
                } else if savedOnly != filter {
                    calendar = .unloaded
                }
                savedOnly = filter
            }
        }
    }

    private var feedbackID: Int? {
        guard model.tab == .history, path.isEmpty, model.feedback.canRead(in: model.journal) else { return nil }
        return model.feedback.refreshID
    }

    private var query: HistoryQuery {
        let keyword = search.clean
        return HistoryQuery(latest: Topic.latest(at: model.current), savedOnly: keyword.isEmpty && savedOnly,
                            keyword: keyword, answers: model.journal.answersByTopic,
                            drafts: model.journal.drafts, timeZone: timeZone)
    }

    private var topics: [HistoryEntry] {
        let request = query
        guard !request.keyword.isEmpty else { return request.entries }
        let items = matches ?? request.entries
        return savedOnly ? items.filter { $0.recordID != nil } : items
    }

    var body: some View {
        let unread = model.unreadLaughs
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Picker(L("お題"), selection: Binding(get: { mode }, set: { mode = $0 })) {
                        Text(L("すべてのお題")).tag(Mode.all)
                        Text(L("書いたもの")).tag(Mode.saved)
                        Text(L("カレンダー")).tag(Mode.calendar)
                    }
                    .pickerStyle(.segmented)
                    .tint(Color.secondaryInk)
                    PageMenu(hasUnread: !unread.isEmpty) {
                        Button(L("今週のお題を選ぶ"), image: .pinPhoto) { model.page = .weekly }
                            .accessibilityIdentifier("weekly")
                        if CaptionExample.topic.release <= model.current {
                            Button(L("柴犬のお題で練習"), image: .pinTalk) { model.receive(.prompt(CaptionExample.topic)) }
                                .accessibilityIdentifier("practice")
                        }
                        if let topic = model.journal.weeklyTopic, topic.release <= model.current {
                            Button(L("選んだお題") + " · " + topic.title, image: .pinPhoto) { model.showWorld(topic) }
                                .accessibilityIdentifier("selected-prompt")
                        }
                        if !model.journal.published.isEmpty || model.journal.fastest != nil { Divider() }
                        if !model.journal.published.isEmpty {
                            Button(L("届いた笑い"), image: .pinLaugh) { model.showShelf(.responses) }
                                .accessibilityIdentifier("received")
                            Button(L("代表作を選ぶ"), image: .pinAlbum) { model.page = .showcase }
                                .accessibilityIdentifier("showcase")
                        }
                        if let record = model.journal.fastest {
                            Button(L("自己最短") + " · " + record.seconds.thinkingTime, image: .pinStopwatch) {
                                path.append(HistoryEntry(topic: record.topic, recordID: record.id))
                            }
                            .accessibilityIdentifier("fastest")
                        }
                    }
                }
                .frame(maxWidth: listWidth)
                .padding(.bottom, 8)
                ZStack(alignment: .top) {
                    list
                        .frame(maxWidth: listWidth)
                        .historyContent(visible: mode != .calendar)
                    if calendar != .unloaded {
                        HistoryCalendar(selection: $selection)
                            .historyContent(visible: mode == .calendar)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: mode)
            }
            .pageScroll(bottom: searching && matches?.isEmpty == true ? 0 : LayoutScale.pageBottom, width: 1060)
            .scrollPosition($position)
            .accessibilityHidden(model.page != nil)
            .navigationDestination(for: HistoryEntry.self) { entry in
                GeometryReader { area in
                    let layout = PromptLayout(width: area.size.width, type: type, height: area.size.height)
                    PlayView(topic: entry.topic, layout: layout, availableHeight: area.size.height,
                             initialRecordID: entry.recordID)
                        .modifier(PlayScroll(topic: entry.topic, layout: layout))
                }
                .navigationTitle(entry.topic.title)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: mode == .calendar || search.clean.isEmpty ? nil : query) {
            guard mode != .calendar else { return }
            let request = query
            guard !request.keyword.isEmpty else { matches = nil; return }
            guard let result = try? await request.matchingEntries(), !Task.isCancelled,
                  request == query else { return }
            matches = result
        }
        .task(id: feedbackID) {
            if feedbackID != nil {
                await model.loadWorld(model.feedback)
            }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active, feedbackID != nil {
                Task { await model.loadWorld(model.feedback) }
            }
        }
        .refreshable {
            if feedbackID != nil { await model.loadWorld(model.feedback, force: true) }
        }
        .onAppear {
            let today = Topic.dayIndex(model.current)
            guard !model.journal.reviewDays.contains(today) else { return }
            let session = model.resetID
            Task { @MainActor [model] in
                guard model.resetID == session, !model.opening, !model.readError else { return }
                model.note { $0.reviewDays.insert(today) }
            }
        }
        .onChange(of: search) { if calendar == .hidden { calendar = .unloaded } }
        .onChange(of: model.tab) { _, tab in
            if tab != .history {
                searching = false
                if calendar == .hidden { calendar = .unloaded }
            }
        }
    }

    private var list: some View {
        let items = topics
        let noResults = items.isEmpty && !search.clean.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            searchBar
            if items.isEmpty {
                empty
                    .id("empty-search")
            } else {
                HistoryRows(items: items).equatable()
            }
        }
        .scrollTargetLayout()
        .onGeometryChange(for: CGFloat?.self) { area in
            noResults ? area.size.height : nil
        } action: { height in
            guard searching else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                if height != nil {
                    position.scrollTo(id: "empty-search")
                } else {
                    position.scrollTo(edge: .top)
                }
            }
        }
    }

    @ViewBuilder private var searchBar: some View {
        if (Topic.latest(at: model.current)?.number ?? 0) > 6 || !search.isEmpty {
            HStack(spacing: 8) {
                Pin(.pinSearch)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Color.softInk)
                    .frame(minWidth: 20)
                    .accessibilityHidden(true)
                NotebookTextField(label: L("ひとこと・日付で探す"), identifier: "search", text: $search,
                                  focus: $searching, returnKey: .search,
                                  hint: type.isAccessibilitySize ? L("ひとこと・日付") : nil,
                                  reservesHintSpace: true)
                    .lineLimit(1...4)
                    .frame(minHeight: LayoutScale.control)
                Button { search = "" } label: {
                    Image(.pinClear)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(width: LayoutScale.control, height: LayoutScale.control)
                }
                .foregroundStyle(Color.softInk)
                .accessibilityLabel(L("検索を消す"))
                .disabled(search.isEmpty)
                .opacity(search.isEmpty ? 0 : 1)
                .accessibilityHidden(search.isEmpty)
            }
            .frame(minHeight: LayoutScale.control)
            .padding(.leading, LayoutScale.fieldInset)
            .background {
                RoundedRectangle(cornerRadius: LayoutScale.control / 2).fill(Color.surface)
                    .contentShape(Rectangle())
                    .onTapGesture { searching = true }
            }
            .padding(.vertical, 4)
        }
    }

    private var empty: some View {
        let hasQuery = !search.clean.isEmpty
        let message = savedOnly ? L("まだありません") : Problem.future.localizedDescription
        return VStack(spacing: 16) {
            if !hasQuery {
                Pin(.pinAlbum, size: 38)
                    .foregroundStyle(Color.softInk)
                    .accessibilityHidden(true)
            }
            Text(hasQuery ? L("見つかりませんでした") : message)
                .font(hasQuery ? .seedSubheadlineBold : .seedHeadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, hasQuery ? 8 : 64)
    }
}

private struct HistoryRows: View, Equatable {
    @Environment(Notebook.self) private var model
    let items: [HistoryEntry]

    static func == (lhs: HistoryRows, rhs: HistoryRows) -> Bool {
        lhs.items == rhs.items
    }

    var body: some View {
        let unread = model.unreadLaughs
        LazyVStack(alignment: .leading, spacing: 0) {
            let year = DateText.localDay(model.current).year
            ForEach(items.enumerated(), id: \.element.topic) { index, entry in
                let topic = entry.topic
                let day = entry.localDay
                VStack(alignment: .leading, spacing: 0) {
                    if index == 0 || items[index - 1].localDay != day {
                        Text(verbatim: day.year == year ? topic.stamp : topic.fullStamp)
                            .font(.seedTitle3).padding(.top, 24).padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                    }
                    NavigationLink(value: entry) {
                        HistoryRow(topic: topic, record: entry.recordID.flatMap { model.journal.records[$0] }, hasUnread: unread.contains(topic))
                    }.buttonStyle(.plain).accessibilityIdentifier("history-\(topic.id)")
                    if index + 1 < items.count && items[index + 1].localDay != day {
                        Divider().frame(height: 1).padding(.top, 8)
                    }
                }
            }
        }
    }
}

private extension View {
    func historyContent(visible: Bool) -> some View {
        fixedSize(horizontal: false, vertical: true)
            .frame(height: visible ? nil : 0, alignment: .top)
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}

struct CalendarLink: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    let record: Record?

    var body: some View {
        NavigationLink(value: HistoryEntry(topic: topic, recordID: record?.id)) {
            HistoryRow(topic: topic, record: record, hasUnread: model.unreadLaughs.contains(topic), inCalendar: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("calendar-entry-" + (record?.id ?? topic.id))
    }
}

private struct HistoryRow: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    let topic: Topic
    let record: Record?
    let hasUnread: Bool
    var inCalendar = false

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                             : AnyLayout(HStackLayout(spacing: LayoutScale.rowGap))
        layout {
            TopicThumbnail(topic: topic, width: type.isAccessibilitySize ? 132 : LayoutScale.rowPhoto)
            VStack(alignment: .leading, spacing: 6) {
                if let record {
                    Text(verbatim: record.text)
                        .font(.seedHeadline)
                        .lineSpacing(2)
                        .lineLimit(type.isAccessibilitySize ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let draft = model.journal.drafts[topic.id], !draft.clean.isEmpty {
                    Text(verbatim: draft)
                        .font(.seedBody)
                        .lineLimit(type.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        time.fixedSize()
                        status.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        time
                        status
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                Pin(.pinForward, size: 14, directional: true).foregroundStyle(Color.softInk)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var time: some View {
        let stamp = topic.fullStamp + "  " + topic.choice
        let showReleaseDate = inCalendar && record.map { DateText.localDay($0.saved) != DateText.localDay(topic.release) } == true
        let unanswered = record == nil && !hasDraft && (!inCalendar || model.journal.answers(for: topic).isEmpty)
        return Text(verbatim: showReleaseDate ? stamp : topic.choice)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: unanswered ? stamp + " · " + L("まだ書いていません") : stamp))
            .accessibilityAddTraits(.isStaticText)
            .font(unanswered ? .seedSubheadlineBold : .seedFootnote)
            .foregroundStyle(Color.softInk)
    }

    private var hasDraft: Bool { model.journal.drafts[topic.id]?.clean.isEmpty == false }

    @ViewBuilder private var status: some View {
        if let record {
            HStack(spacing: 6) {
                Label(model.timeline.visibilityLabel(for: record),
                      image: record.publication == nil && record.deliveries.isEmpty ? .pinLock : .pinPeople)
                    .font(.seedFootnote)
                    .foregroundStyle(model.timeline.showsPublished(record) ? Color.secondaryInk : Color.softInk)
                if hasUnread {
                    LaughFace(active: true)
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isImage)
                        .accessibilityLabel(L("最初の「笑った」が届きました"))
                        .accessibilityIdentifier("first-laugh")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if hasDraft {
            Label { Text(L("下書き")) } icon: { Pin(.pinPencil, size: 18) }
                .font(.seedFootnoteBold).foregroundStyle(Color.mainInk)
        }
    }
}
