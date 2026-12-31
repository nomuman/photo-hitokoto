import SwiftUI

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
                    .onChange(of: warningHeight) { _, _ in
                        if editingPen && size.isAccessibilitySize {
                            proxy.scrollTo("nameField", anchor: .top)
                        }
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
            .alert(L("お知らせ"), isPresented: Binding(
                get: { ready && errorText != nil }, set: { if !$0 { errorText = nil } }
            )) { Button(L("閉じる"), role: .cancel) {} } message: { Text(verbatim: errorText ?? "") }
            .task { await load() }
        }
    }

    private var showcase: some View {
        LazyVStack(alignment: .leading, spacing: LayoutScale.rowGap) {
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
            if size.isAccessibilitySize || editingPen || !pen.isEmpty {
                Text(L("公開名は選んだ投稿にだけ表示されます。本名や連絡先は入れないでください。"))
                    .font(.seedFootnote).foregroundStyle(Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("name-visibility")
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: LayoutScale.fieldGap) {
            WritingField(focus: $editingPen) {
                NotebookTextField(
                    label: L("公開名（任意・16文字まで）"), identifier: "pen", text: $pen, focus: $editingPen,
                    hint: L("公開名（任意）"), reservesHintSpace: !size.isAccessibilitySize || pen.clean.count <= nameLimit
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
