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
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(ActionStyle(level: .tertiary))
        .accessibilityIdentifier("share-prompt")
    }
}

struct ShowcaseView: View {
    private let nameLimit = 16
    private let selectionLimit = 3
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var selection = Set<String>()
    @State private var scrolling = false
    @State private var pen = ""
    @FocusState private var editingPen: Bool
    @ScaledMetric(relativeTo: .body) private var nameLineHeight: CGFloat = 28
    @State private var availableHeight: CGFloat = 0
    @State private var warningHeight: CGFloat = 0
    @State private var ready = false
    @State private var errorText: String?
    @State private var previous = Set<String>()
    @State private var previousName = ""

    private var showsNameLimitFromStart: Bool { size >= .accessibility4 }

    private var nameLineLimit: Int {
        guard editingPen, size.isAccessibilitySize else { return 3 }
        let insets = 2 * LayoutScale.fieldGap + LayoutScale.ruleThickness + 16
        let needsRoom = availableHeight < 2 * nameLineHeight + warningHeight + insets
        return pen.clean.count > nameLimit && needsRoom ? 1 : 2
    }

    private var saveTitle: String {
        if selection.isEmpty && !previous.isEmpty { return L("代表作と公開名を外す") }
        return pen.clean.isEmpty ? L("匿名で代表作にする") : L("選んだ作品と公開名を表示")
    }

    private var changed: Bool {
        previous != selection || (!selection.isEmpty && previousName != pen.clean)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                showcase
                    .onChange(of: ready && selection.isEmpty) { wasEmpty, _ in
                        guard wasEmpty, size.isAccessibilitySize,
                              let first = model.journal.published.first?.publication?.post,
                              selection.contains(first) else { return }
                        proxy.scrollTo("nameField")
                    }
                    .onChange(of: editingPen ? size : nil) { previous, current in
                        guard let current else { return }
                        if current.isAccessibilitySize {
                            proxy.scrollTo("nameField", anchor: .top)
                        } else if previous?.isAccessibilitySize == true {
                            proxy.scrollTo("nameField", anchor: .center)
                        }
                    }
            }
            .navigationTitle(L("代表作を選ぶ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                CloseButton(disabled: model.working)
                if ready {
                    ToolbarItem(placement: .primaryAction) {
                        Text(verbatim: "\u{2066}\(selection.count.formatted()) / \(selectionLimit.formatted())\u{2069}")
                            .font(.seedSubheadlineBold.monospacedDigit())
                            .foregroundStyle(selection.isEmpty ? Color.softInk : Color.secondaryInk)
                            .fixedSize()
                            .accessibilityLabel(L("%ld件を選択中、最大%ld件", selection.count, selectionLimit))
                            .accessibilityIdentifier("work-count")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .interactiveDismissDisabled(model.working)
            .task { await load() }
        }
    }

    private var showcase: some View {
        LazyVStack(alignment: .leading, spacing: LayoutScale.rowGap) {
            Text(L("公開中の作品から3本まで。選んだ作品だけが、同じ作者のものとして並びます。"))
                .font(.seedSubheadline)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if let errorText, ready { ErrorNote(text: errorText) }
            if ready {
                if !selection.isEmpty {
                    nameField
                    Text(L("公開名は選んだ投稿にだけ表示されます。本名や連絡先は入れないでください。"))
                        .font(.seedFootnote).foregroundStyle(Color.softInk)
                        .accessibilityIdentifier("name-visibility")
                }
                if !previous.isSubset(of: selection) {
                    Text(L("代表作から外しても、投稿は公開されたままです。"))
                        .font(.seedSubheadline).foregroundStyle(Color.softInk)
                        .accessibilityIdentifier("unfeature-note")
                }
                let choices = model.journal.published
                ForEach(choices) { record in
                    if let id = record.publication?.post {
                        choice(record, id: id)
                        if record.id != choices.last?.id {
                            Divider().padding(.leading, size.isAccessibilitySize ? 0 : LayoutScale.rowPhoto + LayoutScale.rowGap)
                        }
                    }
                }
                if !previous.isEmpty && !selection.isEmpty {
                    Button(L("すべて外す")) {
                        guard !scrolling else { return }
                        selection.removeAll()
                        pen = ""
                    }.frame(minHeight: LayoutScale.control)
                }
                if size.isAccessibilitySize { saveButton }
            } else if let errorText {
                RetryView(message: errorText, identifier: "retry-showcase") { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .disabled(model.working)
        .pageScroll()
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { availableHeight = $0 }
        .onScrollPhaseChange { _, phase in
            scrolling = phase == .interacting || phase == .decelerating
        }
        .safeAreaInset(edge: .bottom) {
            if ready && !size.isAccessibilitySize {
                saveButton
                    .padding(.horizontal, LayoutScale.margin).padding(.vertical, 8).background(Color.paper)
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: LayoutScale.fieldGap) {
            WritingField(focus: $editingPen) {
                NotebookTextField(
                    label: L("公開名（任意・16文字まで）"), identifier: "pen", text: $pen, focus: $editingPen,
                    hint: showsNameLimitFromStart ? L("公開名（任意）") : nil
                )
                .lineLimit(1...nameLineLimit)
                .autocorrectionDisabled()
                .tint(Color.mainInk)
                .textInputAutocapitalization(.never)
                .frame(minHeight: LayoutScale.control)
            }
            let count = pen.clean.count
            if count > nameLimit {
                Text(L("あと%ld文字減らしてください", count - nameLimit))
                    .font(.seedFootnote).foregroundStyle(Color.warningInk)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { warningHeight = $0 }
                    .accessibilityIdentifier("name-excess")
            } else if showsNameLimitFromStart || count >= nameLimit - 4 {
                CharacterCount(count: count, limit: nameLimit)
                    .font(.seedFootnote)
                    .foregroundStyle(Color.softInk)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("name-count")
            }
        }
        .id("nameField")
    }

    private var saveButton: some View {
        Button(saveTitle) {
            guard !scrolling else { return }
            Task {
                do {
                    try await model.saveShowcase(works: selection, pen: pen)
                    dismiss()
                } catch { errorText = error.localizedDescription }
            }
        }
        .accessibilityIdentifier("save-showcase")
        .buttonStyle(ActionStyle(level: .main))
        .disabled(model.working || !changed || (!selection.isEmpty && pen.clean.count > nameLimit))
    }

    private func choice(_ record: Record, id: String) -> some View {
        let selected = selection.contains(id)
        return Button {
            guard !scrolling else { return }
            if selected { selection.remove(id) } else { selection.insert(id) }
        } label: {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                                 : AnyLayout(HStackLayout(spacing: LayoutScale.rowGap))
            layout {
                TopicImage(topic: record.topic).frame(width: size.isAccessibilitySize ? 132 : LayoutScale.rowPhoto)
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: record.text)
                        .font(selected ? .seedHeadline : .seedBody)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selected ? Color.secondaryInk : Color.softInk)
                        .accessibilityHidden(true)
                }
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selected && selection.count >= selectionLimit)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("select-work-" + record.id)
    }

    private func load() async {
        errorText = nil
        do {
            let page: WorldPage = try await model.api.send(.page(for: nil, before: nil, shelf: .portfolio))
            guard page.items.count <= selectionLimit, page.items.allSatisfy({ $0.mine && $0.featured == true }) else {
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
    @State private var needsCheck = false
    @State private var sharing: SocialPost?
    @State private var zoomed: Topic?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let errorText, ballot != nil { ErrorNote(text: errorText) }
                if let ballot, !ballot.choices.isEmpty {
                    if !ballot.voting || ballot.selected == nil {
                        Text(ballot.voting ? L("週末のお題を先に見て、金曜の朝9時（日本時間）までに一票。") : L("今週の投票は終わりました。"))
                            .font(.seedSubheadline).foregroundStyle(Color.softInk)
                    }
                    ForEach(ballot.choices) { choice in
                        if let topic = choice.topic {
                            row(choice, topic: topic, ballot: ballot)
                            if choice.id != ballot.choices.last?.id { Divider() }
                        }
                    }
                } else if let errorText {
                    RetryView(message: errorText, identifier: "retry-weekly") { Task { await load() } }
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
            .task {
                needsCheck = await model.api.needsStoreCheck()
                await load()
            }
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
                Text(verbatim: needsCheck ? [topic.title, L("利用停止後の再投稿を防ぐため、App Storeがこのアプリ用に発行したIDを確認します。")].joined(separator: "\n\n") : topic.title)
            }
        }
    }

    private func load() async {
        errorText = nil
        do { ballot = try await model.weeklyChoices() }
        catch { errorText = error.localizedDescription }
    }

    private func row(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        let stacked = size.isAccessibilitySize || size >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: LayoutScale.rowGap))
                             : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Button { zoomed = topic } label: {
                TopicImage(topic: topic)
                    .frame(maxWidth: stacked ? .infinity : ballot.voting ? 164 : 136)
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("ダブルタップで拡大"))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: topic.title)
                    .font(.seedHeadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !ballot.voting || ballot.selected != nil {
                    HStack(spacing: 6) {
                        if choice.mine {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.secondaryInk)
                                .accessibilityLabel(L("選んだお題"))
                        }
                        if ballot.leaders.contains(choice) {
                            Image(systemName: "rosette").accessibilityLabel(L("最多票"))
                        }
                        Text(L("%ld票", choice.count)).monospacedDigit()
                    }
                    .font(.seedSubheadlineBold)
                    .foregroundStyle(ballot.leaders.contains(choice) ? Color.tertiaryInk : Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if choice.mine && choice.answered == true {
                    Text(L("答えが届きました"))
                        .font(.seedFootnoteBold)
                        .foregroundStyle(Color.tertiaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                controls(choice, topic: topic, ballot: ballot)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private func controls(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        let stacked = size >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(spacing: 6))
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
                if stacked {
                    SharePrompt(topic: topic) { sharing = $0 }
                } else {
                    Spacer(minLength: 0)
                    SharePrompt(topic: topic) { sharing = $0 }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(L("お題だけを送る"))
                }
            } else {
                Label(topic.time, systemImage: "clock")
                    .font(.seedFootnote)
                    .foregroundStyle(Color.softInk)
                    .accessibilityIdentifier("waiting-" + topic.id)
            }
        }.font(.seedSubheadline).disabled(model.working)
    }
}
