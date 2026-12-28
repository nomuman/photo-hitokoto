import SwiftUI

private struct HistoryEntry: Hashable {
    let topic: Topic
    let recordID: String?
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
                PageTitle(title: L("お題一覧")).padding(.bottom, 12)
                if let topic = model.journal.weeklyTopic, topic.release <= model.current {
                    Button { model.showWorld(topic) } label: {
                        Label(L("選んだお題") + " · " + topic.title, systemImage: "photo.stack")
                            .font(.seedSubheadline).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("selected-prompt")
                }
                if !model.journal.published.isEmpty {
                    FeedbackHeader(hasUnread: !unread.isEmpty)
                }
                if let record = model.journal.fastest {
                    Button { path.append(HistoryEntry(topic: record.topic, recordID: record.id)) } label: {
                        HStack(spacing: 6) {
                            Text(L("自己最短"))
                            Text(record.seconds.thinkingTime).font(.seedSubheadlineBold.monospacedDigit())
                            Image(systemName: "chevron.forward").font(.caption2)
                        }
                        .font(.seedSubheadline).foregroundStyle(Color.softInk)
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("fastest")
                }
                Picker(L("お題"), selection: $mineOnly) {
                    Text(L("すべてのお題")).tag(false)
                    Text(L("書いたもの")).tag(true)
                }.pickerStyle(.segmented).padding(.vertical, 8)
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
                ForEach(items, id: \.topic) { entry in
                    let topic = entry.topic
                    NavigationLink(value: entry) {
                        HistoryRow(topic: topic, record: entry.recordID.flatMap { model.journal.records[$0] }, hasUnread: unread.contains(topic))
                    }.buttonStyle(.plain).accessibilityIdentifier("history-\(topic.id)")
                    Divider()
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
        VStack(spacing: 12) {
            if search.clean.isEmpty {
                Text(mineOnly ? L("まだ記録はありません") : Problem.future.localizedDescription)
                    .foregroundStyle(Color.softInk)
            } else {
                Text(mineOnly ? L("「保存済み」では見つかりませんでした。") : L("見つかりませんでした"))
                    .foregroundStyle(Color.softInk)
            }
            if mineOnly {
                Button(search.clean.isEmpty ? L("すべてのお題を見る") : L("すべてのお題から探す")) { mineOnly = false }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("history-all")
            } else if !search.clean.isEmpty {
                Button(L("検索を消す")) { search = "" }.frame(minHeight: 44)
            }
        }
        .multilineTextAlignment(.center)
        .tint(Color.accentInk)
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
                Text(verbatim: topic.fullStamp + "  " + topic.choice)
                    .font(.seedCaption).foregroundStyle(Color.softInk)
                if let record {
                    Text(verbatim: record.text).font(.seedHeadline).lineLimit(type.isAccessibilitySize ? nil : 3)
                    if hasUnread {
                        Label(L("最初の「笑った」が届きました"), systemImage: "face.smiling.fill")
                            .font(.seedFootnoteBold).foregroundStyle(Color.accentInk)
                            .accessibilityIdentifier("first-laugh")
                    }
                    Text(verbatim: model.timeline.visibilityLabel(for: record) + " · " + L("考えた時間 %@", record.seconds.thinkingTime))
                        .font(.seedCaption).foregroundStyle(Color.softInk)
                } else if model.journal.drafts[topic.id]?.clean.isEmpty == false {
                    Text(L("下書き")).foregroundStyle(Color.accentInk)
                } else {
                    let number = "No. " + topic.cardNumber
                    Text(verbatim: number)
                        .font(.seedCaption.monospacedDigit())
                        .foregroundStyle(Color.softInk)
                        .accessibilityLabel(number + " · " + L("まだ書いていません"))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Color.softInk)
            }
        }
        .padding(.vertical, 16)
        .contentShape(Rectangle())
    }
}
