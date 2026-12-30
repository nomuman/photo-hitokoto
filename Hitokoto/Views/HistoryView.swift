import SwiftUI

private struct HistoryEntry: Hashable {
    let topic: Topic
    let recordID: String?
    var localDay: DateComponents { DateText.localDay(topic.release) }
}

struct HistoryView: View {
    private enum Mode { case all, saved, calendar }

    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @State private var mode = Mode.all
    @State private var selection: Date?
    @State private var search = ""
    @FocusState private var searching: Bool
    @State private var path = [HistoryEntry]()

    private var feedbackID: Int? {
        guard model.tab == .history, path.isEmpty, model.feedback.canRead(in: model.journal) else { return nil }
        return model.feedback.refreshID
    }

    private var topics: [HistoryEntry] {
        guard let latest = Topic.latest(at: model.current) else { return [] }
        let keyword = search.clean
        let grouped = Dictionary(grouping: model.journal.records.values, by: \.topic)
        return (1...latest.number).reversed().compactMap { index in
            let item = Topic(day: (index - 1) / 2, slot: index % 2 == 1 ? .morning : .evening)
            let answers = grouped[item] ?? []
            if mode == .saved && answers.isEmpty { return nil }
            let matches = keyword.isEmpty ? answers : answers.filter { $0.text.localizedStandardContains(keyword) }
            if !keyword.isEmpty, matches.isEmpty,
               !(model.journal.drafts[item.id] ?? "").localizedStandardContains(keyword),
               !item.dayKey.contains(keyword), !item.fullStamp.localizedStandardContains(keyword) { return nil }
            let preview = (matches.isEmpty ? answers : matches).max { ($0.saved, $0.id) < ($1.saved, $1.id) }
            return HistoryEntry(topic: item, recordID: preview?.id)
        }
    }

    var body: some View {
        let unread = model.unreadLaughs
        NavigationStack(path: $path) {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Picker(L("お題"), selection: $mode) {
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
                .padding(.bottom, 8)
                if mode == .calendar {
                    HistoryCalendar(selection: $selection)
                } else {
                    list
                }
            }
            .pageScroll(width: mode == .calendar ? 1060 : 720)
            .accessibilityHidden(model.page != nil)
            .navigationDestination(for: HistoryEntry.self) { entry in
                GeometryReader { area in
                    let layout = PromptLayout(width: area.size.width, type: type, height: area.size.height)
                    PlayView(topic: entry.topic, layout: layout, availableHeight: area.size.height,
                             initialRecordID: entry.recordID)
                        .pageScroll(width: layout.pageWidth, centered: layout.paired)
                }
                .navigationTitle(entry.topic.title)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: feedbackID) {
            if feedbackID != nil {
                await model.feedback.load(model.api)
            }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active, feedbackID != nil {
                Task { await model.feedback.load(model.api) }
            }
        }
        .refreshable {
            if feedbackID != nil { await model.feedback.load(model.api, force: true) }
        }
        .onAppear {
            let today = Topic.dayIndex(model.current)
            if !model.readError { model.note { $0.reviewDays.insert(today) } }
        }
        .onChange(of: model.tab) { _, new in if new != .history { path = [] } }
    }

    @ViewBuilder private var list: some View {
        let unread = model.unreadLaughs
        if (Topic.latest(at: model.current)?.number ?? 0) > 6 || !search.isEmpty {
            HStack(spacing: 8) {
                Pin(.pinSearch)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Color.softInk)
                    .frame(minWidth: 20)
                    .accessibilityHidden(true)
                NotebookTextField(label: L("ひとこと・日付で探す"), identifier: "search", text: $search, focus: $searching, returnKey: .search)
                    .lineLimit(1...4)
                    .frame(minHeight: LayoutScale.control)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(.pinClear)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .frame(width: LayoutScale.control, height: LayoutScale.control)
                    }
                    .foregroundStyle(Color.softInk)
                    .accessibilityLabel(L("検索を消す"))
                }
            }
            .frame(minHeight: LayoutScale.control)
            .padding(.leading, LayoutScale.fieldInset)
            .padding(.trailing, search.isEmpty ? LayoutScale.fieldInset : 0)
            .background {
                RoundedRectangle(cornerRadius: LayoutScale.control / 2).fill(Color.surface)
                    .contentShape(Rectangle())
                    .onTapGesture { searching = true }
            }
            .padding(.vertical, 4)
        }
        let items = topics
        if items.isEmpty {
            empty
        }
        let year = DateText.localDay(model.current).year
        ForEach(Array(items.enumerated()), id: \.element.topic) { index, entry in
            let topic = entry.topic
            let day = entry.localDay
            if index == 0 || items[index - 1].localDay != day {
                Text(verbatim: day.year == year ? topic.stamp : topic.fullStamp)
                    .font(.seedTitle3).padding(.top, 24).padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            NavigationLink(value: entry) {
                HistoryRow(topic: topic, record: entry.recordID.flatMap { model.journal.records[$0] }, hasUnread: unread.contains(topic))
            }.buttonStyle(.plain).accessibilityIdentifier("history-\(topic.id)")
            if index + 1 < items.count && items[index + 1].localDay != day {
                Divider().padding(.top, 8)
            }
        }
    }

    private var empty: some View {
        let hasQuery = !search.clean.isEmpty
        let message = mode == .saved ? L("まだありません") : Problem.future.localizedDescription
        return VStack(spacing: 16) {
            Pin(hasQuery ? .pinSearch : .pinAlbum, size: 38)
                .foregroundStyle(Color.softInk)
                .accessibilityHidden(true)
            Text(hasQuery ? L("見つかりませんでした") : message)
                .font(.seedHeadline)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 64)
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
            TopicImage(topic: topic).frame(width: type.isAccessibilitySize ? 132 : LayoutScale.rowPhoto)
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
