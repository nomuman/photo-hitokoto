import SwiftUI

private struct HistoryEntry: Hashable {
    let topic: Topic
    let recordID: String?
    var localDay: DateComponents { DateText.localDay(topic.release) }
}

struct HistoryView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var mineOnly = false
    @State private var search = ""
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
            if mineOnly && answers.isEmpty { return nil }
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
                HStack {
                    Text(L("お題一覧"))
                        .font(.seedTitle).tracking(-0.6)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !model.journal.published.isEmpty || model.journal.weeklyTopic != nil {
                        PageMenu(hasUnread: !unread.isEmpty) {
                            if let topic = model.journal.weeklyTopic, topic.release <= model.current {
                                Button(L("選んだお題") + " · " + topic.title, systemImage: "photo.stack") { model.showWorld(topic) }
                                    .accessibilityIdentifier("selected-prompt")
                            }
                            if !model.journal.published.isEmpty {
                                Button(L("届いた笑い"), systemImage: "face.smiling") { model.showShelf(.responses) }
                                    .accessibilityIdentifier("received")
                                Button(L("代表作を選ぶ"), systemImage: "rectangle.stack") { model.page = .showcase }
                                    .accessibilityIdentifier("showcase")
                            }
                        }
                    } else {
                        SettingsButton()
                    }
                }
                .padding(.bottom, 12)
                Picker(L("お題"), selection: $mineOnly) {
                    Text(L("すべてのお題")).tag(false)
                    Text(L("書いたもの")).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 8)
                if (Topic.latest(at: model.current)?.number ?? 0) > 6 || !search.isEmpty {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.softInk)
                        TextField(L("ひとこと・日付で探す"), text: $search)
                            .submitLabel(.search).accessibilityIdentifier("search")
                        if !search.isEmpty {
                            Button { search = "" } label: {
                                Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                            }.accessibilityLabel(L("検索を消す"))
                        }
                    }.frame(minHeight: 52)
                    Divider()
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
                            .font(.seedHeadline).padding(.top, 16)
                            .accessibilityAddTraits(.isHeader)
                    }
                    NavigationLink(value: entry) {
                        HistoryRow(topic: topic, record: entry.recordID.flatMap { model.journal.records[$0] }, hasUnread: unread.contains(topic))
                    }.buttonStyle(.plain).accessibilityIdentifier("history-\(topic.id)")
                    if index + 1 == items.count || items[index + 1].localDay != day {
                        Divider()
                    }
                }
                if search.clean.isEmpty, let record = model.journal.fastest {
                    Button { path.append(HistoryEntry(topic: record.topic, recordID: record.id)) } label: {
                        HStack(spacing: 6) {
                            Text(L("自己最短"))
                            Text(record.seconds.thinkingTime).font(.seedSubheadlineBold.monospacedDigit())
                            Image(systemName: "chevron.forward").font(.caption)
                        }
                        .font(.seedSubheadline).foregroundStyle(Color.softInk)
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("fastest")
                }
            }
            .pageScroll()
            .navigationDestination(for: HistoryEntry.self) { entry in
                PlayView(topic: entry.topic, initialRecordID: entry.recordID).pageScroll()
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

    private var empty: some View {
        let message = mineOnly ? L("まだありません") : Problem.future.localizedDescription
        return Text(search.clean.isEmpty ? message : L("見つかりませんでした"))
            .foregroundStyle(Color.softInk)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
    }
}

private struct HistoryRow: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    let topic: Topic
    let record: Record?
    let hasUnread: Bool

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                             : AnyLayout(HStackLayout(spacing: 15))
        layout {
            TopicImage(topic: topic).frame(width: type.isAccessibilitySize ? 128 : 100)
            VStack(alignment: .leading, spacing: 5) {
                let stamp = topic.fullStamp + "  " + topic.choice
                let unanswered = record == nil && model.journal.drafts[topic.id]?.clean.isEmpty != false
                Text(verbatim: topic.choice)
                    .accessibilityLabel(unanswered ? stamp + " · " + L("まだ書いていません") : stamp)
                    .font(.seedCaption).foregroundStyle(Color.softInk)
                if let record {
                    Text(verbatim: record.text).font(.seedHeadline).lineLimit(type.isAccessibilitySize ? nil : 3)
                    HStack(spacing: 5) {
                        if hasUnread {
                            Image(systemName: "face.smiling.fill")
                                .foregroundStyle(Color.accentInk)
                                .accessibilityLabel(L("最初の「笑った」が届きました"))
                                .accessibilityIdentifier("first-laugh")
                        }
                        Text(verbatim: model.timeline.visibilityLabel(for: record))
                            .foregroundStyle(Color.softInk)
                    }
                    .font(.seedCaption)
                } else if let draft = model.journal.drafts[topic.id], !draft.clean.isEmpty {
                    Text(L("下書き")).font(.seedFootnoteBold).foregroundStyle(Color.accentInk)
                    Text(verbatim: draft).lineLimit(type.isAccessibilitySize ? nil : 1)
                } else {
                    Text(L("ひとことを書く")).font(.seedSubheadline).foregroundStyle(Color.softInk)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Color.softInk)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
