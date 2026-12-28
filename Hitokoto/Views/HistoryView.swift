import SwiftUI

struct HistoryView: View {
    @Environment(Notebook.self) private var model
    @State private var mineOnly = false
    @State private var search = ""
    @State private var path = [Topic]()

    private var topics: [Topic] {
        guard let latest = Topic.latest(at: model.current) else { return [] }
        let keyword = search.clean
        return (1...latest.number).reversed().compactMap { index in
            let item = Topic(day: (index - 1) / 2, slot: index % 2 == 1 ? .morning : .evening)
            let text = model.journal.records[item.id]?.text
            if mineOnly && text == nil { return nil }
            if !keyword.isEmpty, !(text ?? "").localizedStandardContains(keyword),
               !(model.journal.drafts[item.id] ?? "").localizedStandardContains(keyword),
               !item.dayKey.contains(keyword), !item.fullStamp.localizedStandardContains(keyword) { return nil }
            return item
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            LazyVStack(alignment: .leading, spacing: 0) {
                PageTitle(title: L("記録")).padding(.bottom, 12)
                if let record = model.journal.fastest {
                    Button { path.append(record.topic) } label: {
                        HStack(spacing: 6) {
                            Text(L("自己最短"))
                            Text(record.seconds.thinkingTime).monospacedDigit().bold()
                            Image(systemName: "chevron.forward").font(.caption2)
                        }
                        .font(.subheadline).foregroundStyle(Color.softInk)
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
                    Text(search.clean.isEmpty ? L("まだ記録はありません") : L("見つかりませんでした"))
                        .foregroundStyle(Color.softInk).frame(maxWidth: .infinity).padding(.top, 48)
                }
                ForEach(items) { topic in
                    NavigationLink(value: topic) {
                        HistoryRow(topic: topic)
                    }.buttonStyle(.plain).accessibilityIdentifier("history-\(topic.id)")
                    Divider()
                }
            }
            .pageScroll()
            .navigationDestination(for: Topic.self) { topic in
                PlayView(topic: topic).pageScroll()
                    .navigationTitle(topic.title)
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .onAppear {
            let today = Topic.dayIndex(model.current)
            if !model.readError { model.note { $0.reviewDays.insert(today) } }
        }
        .onChange(of: model.tab) { _, new in if new != .history { path = [] } }
    }
}

private struct HistoryRow: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    let topic: Topic

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                             : AnyLayout(HStackLayout(spacing: 15))
        layout {
            TopicImage(topic: topic).frame(width: type.isAccessibilitySize ? 128 : 100)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: topic.fullStamp + "  " + topic.choice)
                    .font(.caption).foregroundStyle(Color.softInk)
                if let record = model.journal.records[topic.id] {
                    Text(verbatim: record.text).font(.body.weight(.semibold)).lineLimit(type.isAccessibilitySize ? nil : 3)
                    Text(verbatim: record.visibility + " · " + L("考えた時間 %@", record.seconds.thinkingTime))
                        .font(.caption).foregroundStyle(Color.softInk)
                } else if model.journal.drafts[topic.id]?.clean.isEmpty == false {
                    Text(L("下書きのつづき")).foregroundStyle(Color.accentInk)
                } else {
                    Text(L("ひとことを書く")).font(.subheadline)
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
