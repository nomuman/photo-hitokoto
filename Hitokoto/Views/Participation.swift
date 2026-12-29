import SwiftUI

struct SharePrompt: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var present: ((SocialPost) -> Void)?

    var body: some View {
        Button {
            model.prepareShare(present: present) { try await SocialPost(prompt: topic) }
        } label: {
            Label(L("お題だけを送る"), systemImage: "square.and.arrow.up")
                .font(.seedSubheadline)
                .frame(minHeight: 44)
        }
        .buttonStyle(ActionStyle(level: .tertiary))
        .accessibilityIdentifier("share-prompt")
    }
}

struct ShowcaseView: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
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
                    .font(.seedSubheadline).foregroundStyle(Color.softInk)
                if let errorText { ErrorNote(text: errorText) }
                if ready {
                    if !selection.isEmpty {
                        VStack(spacing: 5) {
                            HStack {
                                TextField(L("公開名（任意・16文字まで）"), text: $pen, prompt: Text(L("公開名（任意・16文字まで）")).foregroundColor(.softInk))
                                    .autocorrectionDisabled()
                                    .tint(Color.mainInk)
                                    .textInputAutocapitalization(.never)
                                    .frame(minHeight: 44)
                                    .accessibilityIdentifier("pen")
                                if (12...16).contains(pen.clean.count) {
                                    Text(verbatim: "\(pen.clean.count.formatted()) / \(16.formatted())")
                                        .monospacedDigit().font(.seedCaption)
                                        .foregroundStyle(Color.softInk)
                                }
                            }
                            WritingRule()
                        }
                        if pen.clean.count > 16 {
                            Text(L("あと%ld文字減らしてください", pen.clean.count - 16))
                                .font(.seedFootnote).foregroundStyle(Color.warningInk)
                                .accessibilityIdentifier("name-excess")
                        }
                        Text(L("公開名は選んだ投稿にだけ表示されます。本名や連絡先は入れないでください。"))
                            .font(.seedFootnote).foregroundStyle(Color.softInk)
                            .accessibilityIdentifier("name-visibility")
                    }
                    if !previous.isSubset(of: selection) {
                        Text(L("代表作から外しても、投稿は公開されたままです。"))
                            .font(.seedSubheadline).foregroundStyle(Color.softInk)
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
                    if size.isAccessibilitySize { saveButton }
                } else if errorText != nil {
                    Button(L("もう一度読む")) { Task { await load() } }
                        .buttonStyle(ActionStyle(level: .secondary))
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .disabled(model.working)
            .pageScroll()
            .safeAreaInset(edge: .bottom) {
                if ready && !size.isAccessibilitySize {
                    saveButton
                        .padding(.horizontal, LayoutScale.margin).padding(.vertical, 8).background(Color.paper)
                }
            }
            .navigationTitle(L("代表作を選ぶ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton(disabled: model.working) }
            .interactiveDismissDisabled(model.working)
            .task { await load() }
        }
    }

    private var saveButton: some View {
        Button(saveTitle) {
            Task {
                do {
                    try await model.saveShowcase(works: selection, pen: pen)
                    dismiss()
                } catch { errorText = error.localizedDescription }
            }
        }
        .accessibilityIdentifier("save-showcase")
        .buttonStyle(ActionStyle(level: .main))
        .disabled(model.working || !changed || (!selection.isEmpty && pen.clean.count > 16))
    }

    private func choice(_ record: Record, id: String) -> some View {
        let selected = selection.contains(id)
        return Button {
            if selected { selection.remove(id) } else { selection.insert(id) }
        } label: {
            HStack(spacing: 12) {
                TopicImage(topic: record.topic).frame(width: 88)
                Text(verbatim: record.text)
                    .font(.seedSubheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.secondaryInk : Color.softInk)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selected && selection.count >= 3)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("select-work-" + record.id)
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
                    if !ballot.voting || ballot.selected == nil {
                        Text(ballot.voting ? L("週末のお題を先に見て、金曜の朝9時（日本時間）までに一票。") : L("今週の投票は終わりました。"))
                            .font(.seedSubheadline).foregroundStyle(Color.softInk)
                    }
                    ForEach(ballot.choices) { choice in
                        if let topic = choice.topic {
                            row(choice, topic: topic, ballot: ballot)
                        }
                    }
                } else if errorText != nil {
                    Button(L("もう一度読む")) { Task { await load() } }
                        .buttonStyle(ActionStyle(level: .secondary))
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
                Text(verbatim: topic.title)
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
                        if choice.mine {
                            Image(systemName: "checkmark.circle.fill").accessibilityLabel(L("選んだお題"))
                        }
                        if !ballot.voting || ballot.selected != nil {
                            if ballot.leaders.contains(choice) {
                                Image(systemName: "rosette").foregroundStyle(Color.tertiaryInk).accessibilityLabel(L("最多票"))
                            }
                            Text(L("%ld票", choice.count))
                        }
                    }
                    .font(.seedSubheadline)
                    .foregroundStyle(choice.mine ? Color.secondaryInk : Color.softInk)
                    if choice.mine && choice.answered == true {
                        Label(L("答えが届きました"), systemImage: "bubble.left.fill")
                            .font(.seedFootnoteBold).foregroundStyle(Color.tertiaryInk)
                    }
                    controls(choice, topic: topic, ballot: ballot)
                }
            }
            Divider()
        }
    }

    private func controls(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                             : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if ballot.voting && ballot.selected == nil {
                Button(L("この写真に投票")) { candidate = topic }
                    .buttonStyle(ActionStyle(level: .secondary)).accessibilityIdentifier("vote-" + topic.id)
            } else if topic.release <= model.current {
                let mine = model.journal.answers(for: topic)
                let canRead = mine.contains { model.timeline.showsPublished($0) }
                let title = mine.isEmpty ? L("この写真で書く") : (canRead ? L("このお題の投稿を見る") : L("自分の答えを見る"))
                Button(title) {
                    dismiss()
                    if canRead { model.showWorld(topic) }
                    else { model.receive(.prompt(topic)) }
                }
                .buttonStyle(ActionStyle(level: .secondary)).accessibilityIdentifier("replies-" + topic.id)
                if !size.isAccessibilitySize { Spacer(minLength: 0) }
                SharePrompt(topic: topic) { sharing = $0 }
            } else {
                Label(topic.time, systemImage: "clock")
                    .foregroundStyle(Color.softInk)
                    .accessibilityIdentifier("waiting-" + topic.id)
            }
        }.font(.seedSubheadline).disabled(model.working)
    }
}
