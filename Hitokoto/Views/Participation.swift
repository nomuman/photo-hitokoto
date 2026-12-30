import SwiftUI

struct SharePrompt: View {
    @Environment(Notebook.self) private var model
    let topic: Topic
    var present: ((SocialPost) -> Void)?
    var onFailure: ((String) -> Void)?

    var body: some View {
        Button {
            model.prepareShare(.prompt(topic), present: present, onFailure: onFailure) { try await SocialPost(prompt: topic) }
        } label: {
            PendingLabel(pending: model.preparingShare == .prompt(topic)) {
                Label(L("お題だけを送る"), image: .pinShare)
                .font(.seedSubheadline)
                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                .contentShape(Rectangle())
            }
        }
        .disabled(model.preparingShare != nil)
        .buttonStyle(ActionStyle(level: .tertiary, pending: model.preparingShare == .prompt(topic)))
        .accessibilityIdentifier("share-prompt")
    }
}

struct ShowcaseView: View {
    private let nameLimit = 16
    private let selectionLimit = 3
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var selection = Set<String>()
    @State private var selectionChanged = false
    @State private var scrolling = false
    @State private var saving = false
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
            .alert(L("お知らせ"), isPresented: Binding(
                get: { ready && errorText != nil }, set: { if !$0 { errorText = nil } }
            )) { Button(L("閉じる"), role: .cancel) {} } message: { Text(verbatim: errorText ?? "") }
            .task { await load() }
        }
    }

    private var showcase: some View {
        LazyVStack(alignment: .leading, spacing: LayoutScale.rowGap) {
            Text(L("公開中の作品から3本まで。選んだ作品だけが、同じ作者のものとして並びます。"))
                .font(.seedSubheadline)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if ready {
                if !size.isAccessibilitySize { nameSection }
                let choices = model.journal.published
                ForEach(choices) { record in
                    if let id = record.publication?.post {
                        choice(record, id: id)
                        if record.id != choices.last?.id {
                            Divider().padding(.leading, size.isAccessibilitySize ? 0 : LayoutScale.rowPhoto + LayoutScale.rowGap)
                        }
                    }
                }
                if size.isAccessibilitySize { nameSection }
                if !previous.isSubset(of: selection) {
                    Text(L("代表作から外しても、投稿は公開されたままです。"))
                        .font(.seedSubheadline).foregroundStyle(Color.softInk)
                        .accessibilityIdentifier("unfeature-note")
                }
                if !previous.isEmpty && !selection.isEmpty {
                    Button(L("すべて外す")) {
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
        .sensoryFeedback(.selection, trigger: selectionChanged)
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

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            nameField.disabled(selection.isEmpty)
            Text(L("公開名は選んだ投稿にだけ表示されます。本名や連絡先は入れないでください。"))
                .font(.seedFootnote).foregroundStyle(Color.softInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("name-visibility")
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: LayoutScale.fieldGap) {
            WritingField(focus: $editingPen) {
                NotebookTextField(
                    label: L("公開名（任意・16文字まで）"), identifier: "pen", text: $pen, focus: $editingPen,
                    hint: showsNameLimitFromStart ? L("公開名（任意）") : nil, reservesHintSpace: true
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
        Button {
            guard !saving, !scrolling else { return }
            saving = true
            editingPen = false
            Task {
                do {
                    try await model.saveShowcase(works: selection, pen: pen)
                    dismiss()
                } catch {
                    saving = false
                    errorText = error.localizedDescription
                }
            }
        } label: {
            PendingLabel(pending: saving) { Text(verbatim: saveTitle) }.tint(Color.paper)
        }
        .accessibilityIdentifier("save-showcase")
        .buttonStyle(ActionStyle(level: .main, pending: saving))
        .disabled(saving || scrolling || model.working || !changed || (!selection.isEmpty && pen.clean.count > nameLimit))
    }

    private func choice(_ record: Record, id: String) -> some View {
        let selected = selection.contains(id)
        return Button {
            if selected { selection.remove(id) } else { selection.insert(id) }
            selectionChanged.toggle()
        } label: {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                                 : AnyLayout(HStackLayout(spacing: LayoutScale.rowGap))
            layout {
                TopicThumbnail(topic: record.topic, width: size.isAccessibilitySize ? 132 : LayoutScale.rowPhoto)
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: record.text)
                        .font(.seedBody)
                        .foregroundStyle(selected ? Color.secondaryInk : Color.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Pin(selected ? .pinChosen : .pinChoice, size: 24)
                        .foregroundStyle(selected ? Color.secondaryInk : Color.softInk)
                        .contentTransition(.opacity)
                        .animation(reduce ? nil : .easeOut(duration: 0.12), value: selected)
                        .accessibilityHidden(true)
                }
            }.contentShape(Rectangle())
        }
        .buttonStyle(PinPressStyle())
        .disabled(saving || (!selected && selection.count >= selectionLimit))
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
    @State private var votingFor: Topic?
    @State private var failedVote: Topic?
    @State private var needsCheck = false
    @State private var sharing: SocialPost?
    @Namespace private var photos
    @State private var zoomed: PhotoPresentation?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let ballot, !ballot.choices.isEmpty {
                    summary(ballot)
                        .font(.seedSubheadline).foregroundStyle(Color.softInk)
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
            .onChange(of: zoomed?.id) { _, _ in model.cancelShare() }
            .fullScreenCover(item: $zoomed) { PhotoViewer(presentation: $0) }
            .alert(L("お知らせ"), isPresented: Binding(
                get: { ballot != nil && errorText != nil }, set: { if !$0 { errorText = nil } }
            )) { Button(L("閉じる"), role: .cancel) {} } message: { Text(verbatim: errorText ?? "") }
            .alert(L("今週はこの写真にしますか？"), isPresented: Binding(
                get: { candidate != nil }, set: { if !$0 { candidate = nil } }
            ), presenting: candidate) { topic in
                Button(L("この写真に投票")) {
                    guard votingFor == nil else { return }
                    failedVote = nil
                    votingFor = topic
                    Task {
                        defer { votingFor = nil }
                        do {
                            ballot = try await model.choose(topic)
                            errorText = nil
                        } catch {
                            failedVote = topic
                            errorText = [topic.title, error.localizedDescription].joined(separator: "\n\n")
                        }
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

    @ViewBuilder private func summary(_ ballot: WeeklyBallot) -> some View {
        if ballot.voting {
            ZStack(alignment: .leading) {
                Text(L("週末のお題を先に見て、金曜の朝9時（日本時間）までに一票。"))
                    .opacity(ballot.selected == nil ? 1 : 0)
                    .accessibilityHidden(ballot.selected != nil)
                ForEach(ballot.choices) { choice in
                    if let topic = choice.topic {
                        Label(L("選んだお題") + " · " + topic.title, image: .pinChosen)
                            .foregroundStyle(Color.secondaryInk)
                            .opacity(choice.mine ? 1 : 0)
                            .accessibilityHidden(!choice.mine)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(L("今週の投票は終わりました。"))
        }
    }

    private func row(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        let stacked = size.isAccessibilitySize || size >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: LayoutScale.rowGap))
                             : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            Button { zoomed = PhotoPresentation(topic: topic, source: photos) } label: {
                TopicImage(topic: topic)
                    .frame(maxWidth: stacked ? .infinity : 164)
                    .matchedTransitionSource(id: topic.id, in: photos)
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("ダブルタップで拡大"))
            .accessibilityIdentifier("weekly-photo-" + topic.id)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: topic.title)
                    .font(.seedHeadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ZStack(alignment: .leading) {
                    if ballot.voting {
                        let vote = Button { candidate = topic } label: {
                            PendingLabel(pending: votingFor == topic) { Text(L("この写真に投票")) }
                        }
                        .buttonStyle(ActionStyle(level: .secondary, pending: votingFor == topic))
                        .overlay(alignment: .bottom) {
                            if failedVote == topic { Capsule().fill(Color.warningInk).frame(height: LayoutScale.ruleThickness) }
                        }
                        .accessibilityIdentifier("vote-" + topic.id)
                        .disabled(model.working || votingFor != nil)
                        if ballot.selected == nil { vote } else { vote.hidden().accessibilityHidden(true) }
                    }
                    if ballot.voting && ballot.selected == nil {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("%ld票", 0)).font(.seedSubheadlineBold)
                            Label(topic.time, image: .pinClock).font(.seedFootnote)
                        }
                        .hidden().accessibilityHidden(true)
                    } else {
                        result(choice, topic: topic, ballot: ballot)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private func result(_ choice: WeeklyChoice, topic: Topic, ballot: WeeklyBallot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if choice.mine {
                    Image(.pinChosen)
                        .foregroundStyle(Color.secondaryInk)
                        .accessibilityLabel(L("選んだお題"))
                }
                if ballot.leaders.contains(choice) {
                    Image(.pinMedal).accessibilityLabel(L("最多票"))
                }
                Text(L("%ld票", choice.count)).monospacedDigit()
            }
            .font(.seedSubheadlineBold)
            .foregroundStyle(ballot.leaders.contains(choice) ? Color.tertiaryInk : Color.softInk)
            .fixedSize(horizontal: false, vertical: true)
            if choice.mine && choice.answered == true {
                Text(L("答えが届きました"))
                    .font(.seedFootnoteBold)
                    .foregroundStyle(Color.tertiaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            controls(topic)
        }
    }

    private func controls(_ topic: Topic) -> some View {
        let stacked = size >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            if topic.release <= model.current {
                let mine = model.journal.answers(for: topic)
                let canRead = mine.contains { model.timeline.showsPublished($0) }
                let title = mine.isEmpty ? L("この写真で書く") : (canRead ? L("このお題の投稿を見る") : L("自分の答えを見る"))
                Button(title) {
                    dismiss()
                    if canRead { model.showWorld(topic) }
                    else { model.receive(.prompt(topic)) }
                }
                .buttonStyle(ActionStyle(level: .secondary)).accessibilityIdentifier("replies-" + topic.id)
                let share = SharePrompt(topic: topic, present: { sharing = $0 }, onFailure: { errorText = $0 })
                if stacked {
                    share
                } else {
                    Spacer(minLength: 0)
                    share
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(L("お題だけを送る"))
                }
            } else {
                Label(topic.time, image: .pinClock)
                    .font(.seedFootnote)
                    .foregroundStyle(Color.softInk)
                    .accessibilityIdentifier("waiting-" + topic.id)
            }
        }.font(.seedSubheadline).disabled(model.working || votingFor != nil)
    }
}
