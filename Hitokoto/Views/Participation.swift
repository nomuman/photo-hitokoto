import SwiftUI

struct SharePrompt: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var present: ((SocialPost) -> Void)?

    var body: some View {
        Button {
            do {
                let prompt = try SocialPost(prompt: topic)
                if let present { present(prompt) } else { model.page = .share(prompt) }
            } catch { model.message = error.localizedDescription }
        } label: {
            Label(L("お題だけを送る"), systemImage: "square.and.arrow.up")
                .font(.subheadline)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("share-prompt")
    }
}

struct FeedbackHeader: View {
    let hasUnread: Bool
    @Environment(Notebook.self) private var model
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                              : AnyLayout(HStackLayout(spacing: 18))
        layout {
            Button { model.showShelf(.responses) } label: {
                Label(L("届いた笑い"), systemImage: hasUnread ? "face.smiling.fill" : "face.smiling")
                    .frame(minHeight: 44)
                    .overlay(alignment: .topTrailing) {
                        if hasUnread {
                            Circle().fill(Color.accentInk).frame(width: 7, height: 7).offset(x: 5, y: 5)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .accessibilityIdentifier("received")
            .accessibilityValue(hasUnread ? L("最初の「笑った」が届きました") : "")
            Button { model.page = .showcase } label: {
                Label(L("代表作を選ぶ"), systemImage: "rectangle.stack")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("showcase")
        }
        .font(.subheadline.weight(.medium))
    }
}

struct ShowcaseView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selection = Set<String>()
    @State private var pen = ""
    @State private var ready = false
    @State private var errorText: String?
    @State private var previous = Set<String>()
    @State private var previousName = ""

    private var saveTitle: String {
        if selection.isEmpty && !previous.isEmpty { return L("代表作と公開名を外す") }
        return pen.clean.isEmpty ? L("匿名で代表作にする") : L("選んだ作品と公開名を表示")
    }

    private var changed: Bool {
        previous != selection || (!selection.isEmpty && previousName != pen.clean)
    }

    var body: some View {
        NavigationStack {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text(L("公開中の作品から3本まで。選んだ作品だけが、同じ作者のものとして並びます。"))
                    .font(.subheadline).foregroundStyle(Color.softInk)
                if let errorText { ErrorNote(text: errorText) }
                if ready {
                    if !selection.isEmpty {
                        HStack {
                            TextField(L("公開名（任意・16文字まで）"), text: $pen)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("pen")
                            Text(verbatim: "\(pen.clean.count) / 16")
                                .monospacedDigit().font(.caption)
                                .foregroundStyle(pen.clean.count > 16 ? Color.accentInk : Color.softInk)
                        }
                        if pen.clean.count > 16 {
                            Text(L("あと%ld文字減らしてください", pen.clean.count - 16))
                                .font(.footnote).foregroundStyle(Color.accentInk)
                                .accessibilityIdentifier("name-excess")
                        }
                        Text(L("公開名は選んだ投稿にだけ表示されます。本名や連絡先は入れないでください。"))
                            .font(.footnote).foregroundStyle(Color.softInk)
                            .accessibilityIdentifier("name-visibility")
                        Divider()
                    }
                    if !previous.isSubset(of: selection) {
                        Text(L("代表作から外しても、投稿は公開されたままです。"))
                            .font(.subheadline).foregroundStyle(Color.softInk)
                            .accessibilityIdentifier("unfeature-note")
                    }
                    ForEach(model.journal.published) { record in
                        if let id = record.publication?.post {
                            choice(record, id: id)
                            Divider()
                        }
                    }
                    if !previous.isEmpty && !selection.isEmpty {
                        Button(L("すべて外す")) {
                            selection.removeAll()
                            pen = ""
                        }.frame(minHeight: 44)
                    }
                } else if errorText != nil {
                    Button(L("もう一度読む")) { Task { await load() } }.frame(minHeight: 44)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .disabled(model.working)
            .pageScroll()
            .safeAreaInset(edge: .bottom) {
                if ready {
                    Button(saveTitle) {
                        Task {
                            do {
                                try await model.saveShowcase(works: selection, pen: pen)
                                dismiss()
                            } catch { errorText = error.localizedDescription }
                        }
                    }
                    .accessibilityIdentifier("save-showcase")
                    .buttonStyle(Press())
                    .disabled(model.working || !changed || (!selection.isEmpty && pen.clean.count > 16))
                    .padding(.horizontal, 20).padding(.vertical, 8).background(Color.paper)
                }
            }
            .navigationTitle(L("代表作を選ぶ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton(disabled: model.working) }
            .interactiveDismissDisabled(model.working)
            .task { await load() }
        }
    }

    private func choice(_ record: Record, id: String) -> some View {
        let selected = selection.contains(id)
        return Button {
            if selected { selection.remove(id) } else { selection.insert(id) }
        } label: {
            HStack(spacing: 12) {
                TopicImage(topic: record.topic).frame(width: 88)
                Text(verbatim: record.text)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.accentInk : Color.softInk)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selected && selection.count >= 3)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("select-work-" + record.topic.id)
    }

    private func load() async {
        errorText = nil
        do {
            let page: WorldPage = try await model.api.send(.page(for: nil, before: nil, shelf: .portfolio))
            guard page.items.count <= 3, page.items.allSatisfy({ $0.mine && $0.featured == true }) else {
                throw Problem.changed
            }
            let available = Set(model.journal.published.compactMap { $0.publication?.post })
            previous = Set(page.items.map { $0.id })
            previousName = page.items.first?.pen ?? ""
            selection = previous.intersection(available)
            pen = previousName
            ready = true
        } catch { errorText = error.localizedDescription }
    }
}

struct WeeklyView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var ballot: WeeklyBallot?
    @State private var errorText: String?
    @State private var candidate: Topic?
    @State private var sharing: SocialPost?
    @State private var zoomed: Topic?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if let errorText { ErrorNote(text: errorText) }
                if let ballot, !ballot.choices.isEmpty {
                    Text(ballot.voting ? (ballot.selected == nil ? L("週末のお題を先に見て、金曜の朝9時（日本時間）までに一票。") : L("投票しました。お題が出たら、自分のひとことを公開するとみんなの答えが読めます。")) : L("今週の投票は終わりました。"))
                        .font(.subheadline).foregroundStyle(Color.softInk)
                    ForEach(ballot.choices) { choice in
                        if let topic = choice.topic {
                            row(choice, topic: topic, ballot: ballot)
                        }
                    }
                } else if errorText != nil {
                    Button(L("もう一度読む")) { Task { await load() } }.frame(minHeight: 44)
                } else if ballot != nil {
                    Text(Problem.future.localizedDescription)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .pageScroll()
            .navigationTitle(L("今週のお題を選ぶ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton(disabled: model.working) }
            .interactiveDismissDisabled(model.working)
            .task { await load() }
            .sheet(item: $sharing) { ShareSheet(post: $0) }
            .sheet(item: $zoomed) { BigPhoto(topic: $0) }
            .alert(L("今週はこの写真にしますか？"), isPresented: Binding(
                get: { candidate != nil }, set: { if !$0 { candidate = nil } }
            ), presenting: candidate) { topic in
                Button(L("この写真に投票")) {
                    Task {
                        do { ballot = try await model.choose(topic); errorText = nil }
                        catch { errorText = error.localizedDescription }
                    }
                }
                .accessibilityIdentifier("confirm-weekly")
                Button(L("キャンセル"), role: .cancel) {}
            } message: { topic in
                Text(verbatim: topic.title + " · No. " + topic.cardNumber)
            }
        }
    }

    private func load() async {
        errorText = nil
        do { ballot = try await model.weeklyChoices() }
        catch { errorText = error.localizedDescription }
    }

    private func row(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        let stacked = size.isAccessibilitySize || !ballot.voting
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                             : AnyLayout(HStackLayout(spacing: 16))
        return VStack(spacing: 14) {
            layout {
                Button { zoomed = topic } label: {
                    TopicImage(topic: topic)
                        .frame(maxWidth: stacked ? .infinity : 134)
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("ダブルタップで拡大"))
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(verbatim: topic.title)
                        Spacer(minLength: 0)
                        if choice.mine && !ballot.voting {
                            Image(systemName: "checkmark.circle.fill").accessibilityLabel(L("選んだお題"))
                        }
                        if !ballot.voting || ballot.selected != nil {
                            if ballot.leaders.contains(choice) {
                                Image(systemName: "rosette").accessibilityLabel(L("最多票"))
                            }
                            Text(L("%ld票", choice.count))
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(choice.mine ? Color.accentInk : Color.softInk)
                    if topic.repeated { Text(L("再挑戦")).font(.caption).foregroundStyle(Color.softInk) }
                    if choice.mine && choice.answered == true {
                        Label(L("答えが届きました"), systemImage: "bubble.left.fill")
                            .font(.footnote.bold()).foregroundStyle(Color.accentInk)
                    }
                    controls(choice, topic: topic, ballot: ballot)
                }
            }
            Divider()
        }
    }

    private func controls(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        HStack {
            if ballot.voting && ballot.selected == nil {
                Button(L("この写真に投票")) { candidate = topic }
                    .frame(minHeight: 44).accessibilityIdentifier("vote-" + topic.id)
            } else if topic.release <= model.current {
                let mine = model.journal.records[topic.id]
                let canRead = mine.map { model.timeline.showsPublished($0) } ?? false
                let title = mine == nil ? L("この写真で書く") : (canRead ? L("このお題の投稿を見る") : L("自分の答えを見る"))
                Button(title) {
                    dismiss()
                    if canRead { model.showWorld(topic) }
                    else { model.receive(.prompt(topic)) }
                }
                .frame(minHeight: 44).accessibilityIdentifier("replies-" + topic.id)
                Spacer(minLength: 8)
                SharePrompt(topic: topic) { sharing = $0 }
            } else {
                HStack {
                    Image(systemName: choice.mine ? "checkmark.circle.fill" : "clock")
                    Text(choice.mine ? L("選んだお題") : topic.time)
                }
                .foregroundStyle(choice.mine ? Color.accentInk : Color.softInk)
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("waiting-" + topic.id)
            }
        }.font(.subheadline.weight(.medium)).disabled(model.working)
    }
}
