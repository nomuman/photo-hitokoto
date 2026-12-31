import SwiftUI

private extension Error {
    var blocksPublication: Bool {
        self is CaptionModerator.Rejection || self as? Problem == .privateData
    }
}

private struct PublicationInfo: View {
    @Environment(Notebook.self) private var model
    @State private var needsCheck = false
    @State private var showStoreDetails = false
    private let storeMessage = L("利用停止後の再投稿を防ぐため、App Storeがこのアプリ用に発行したIDを確認します。")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("このお題で公開中の人だけが読めます。"))
                .font(.seedSubheadline)
                .lineSpacing(2)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    if needsCheck { storeDetails.fixedSize() }
                    Spacer(minLength: 0)
                    rules.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    if needsCheck { storeDetails }
                    rules
                }
            }
            .font(.seedFootnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { needsCheck = await model.api.needsStoreCheck() }
        .alert(L("App StoreのIDを確認します"), isPresented: $showStoreDetails) {
            Button(L("閉じる"), role: .cancel) {}
        } message: {
            Text(verbatim: storeMessage)
        }
    }

    private var rules: some View {
        Link(destination: PhotoClient.supportURL) {
            HStack(spacing: 4) {
                Text(L("ルール"))
                Pin(.pinExternal, size: 13)
            }
            .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(L("投稿のルールとお問い合わせ"))
        .accessibilityIdentifier("publication-rules")
    }

    private var storeDetails: some View {
        Button { showStoreDetails = true } label: {
            HStack(spacing: 6) {
                Text(L("App StoreのIDを確認します"))
                    .fixedSize(horizontal: false, vertical: true)
                Pin(.pinHelp, size: 16)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.softInk)
        .accessibilityLabel(Text(verbatim: storeMessage))
        .accessibilityIdentifier("store-use")
    }
}

private struct NameSelection {
    var enabled: Bool?
    var draft = ""
    var conflict = false

    func selected(in journal: Journal) -> String? {
        guard enabled ?? (journal.lastNameChoice?.pen != nil) else { return nil }
        let name = journal.publicName ?? draft
        return name.isEmpty ? nil : name
    }
}

private struct NameChoiceRow: View {
    @Environment(Notebook.self) private var model
    @Binding var selection: NameSelection
    @State private var editing = false
    @State private var input = ""
    @State private var error: String?
    @FocusState private var focused: Bool

    private var selected: String? { selection.selected(in: model.journal) }

    var body: some View {
        Toggle(isOn: Binding(get: { selected != nil }, set: { show in
            if show && model.journal.publicName == nil {
                input = selection.draft
                error = nil
                editing = true
            } else {
                selection.enabled = show
            }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("名前を出す"))
                if let selected {
                    Text(verbatim: selected)
                        .font(.seedSubheadline)
                        .foregroundStyle(Color.softInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.seedBody)
        .toggleStyle(ReadingToggleStyle())
        .tint(.secondaryInk)
        .frame(minHeight: LayoutScale.control)
        .accessibilityIdentifier("show-name")
        .onChange(of: selection.conflict) {
            guard selection.conflict else { return }
            selection.conflict = false
            input = selection.draft
            error = ServerFailure(error: "nameTaken").localizedDescription
            editing = true
        }
        .sheet(isPresented: $editing) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    WritingField(focus: $focused) {
                        NotebookTextField(label: L("公開名（任意・16文字まで）"), identifier: "post-name",
                                          text: $input, focus: $focused)
                            .font(.seedTitle3)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: input) { error = nil }
                    }
                    CharacterCount(count: input.clean.count, limit: 16)
                        .foregroundStyle(input.clean.count > 16 ? Color.warningInk : Color.softInk)
                    if let error { ErrorNote(text: error) }
                    Text(L("公開後は名前を変更できません。本名や連絡先は入れないでください。"))
                        .font(.seedSubheadline)
                    Button(L("この名前を使う")) {
                        do {
                            let name = try input.checkedCaption(forPublic: true)
                            guard name.rangeOfCharacter(from: CharacterSet(charactersIn: "✓✔☑✅")) == nil else {
                                throw Problem.invalid
                            }
                            selection.draft = name
                            selection.enabled = true
                            editing = false
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    .buttonStyle(ActionStyle(level: .main))
                    .accessibilityIdentifier("use-name")
                    .disabled(input.clean.isEmpty || input.clean.count > 16 || input.clean.utf16.count > 256)
                }
                .pageScroll()
                .navigationTitle(L("名前を出す"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { CloseButton(disabled: false) }
            }
        }
    }
}

private struct FlagChoice: View {
    @Binding var showFlag: Bool
    @State private var confirming = false

    var body: some View {
        Toggle(L("国旗"), isOn: Binding(
            get: { showFlag },
            set: { enabled in
                if enabled { confirming = true } else { showFlag = false }
            }
        ))
        .font(.seedBody)
        .toggleStyle(ReadingToggleStyle())
        .tint(.secondaryInk)
        .frame(minHeight: LayoutScale.control)
        .accessibilityLabel(L("この投稿に国旗を付ける"))
        .accessibilityIdentifier("show-flag")
        .alert(L("この投稿に国旗を付ける"), isPresented: $confirming) {
            Button(L("国旗を付ける")) { showFlag = true }
                .accessibilityIdentifier("confirm-flag")
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(L("国旗を付けると、接続元から推定した国・地域を投稿に保存し、読める人に表示します。VPNなどで実際と異なることがあります。"))
        }
    }
}

struct PublishTitle: View {
    let title: String
    var narrow = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let label = Text(verbatim: title)
        if type >= .accessibility3 {
            ViewThatFits(in: .horizontal) {
                label.fixedSize()
                label.font(.seedSubheadlineBold).fixedSize()
                label.font(.seedFootnoteBold).fixedSize()
                label.font(.seedFootnoteBold).tracking(-0.75).fixedSize()
                label.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            label.frame(minWidth: type.isAccessibilitySize || narrow ? 72 : 118)
        }
    }
}

struct Composer: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @FocusState private var focused: Bool
    let topic: Topic
    @State private var text: String
    @ScaledMetric(relativeTo: .title3) private var lineHeight: CGFloat = 33
    @State private var warningHeight: CGFloat = 0
    @State private var actionHeight: CGFloat = LayoutScale.action + 16
    @State private var editorHeight: CGFloat = LayoutScale.control
    @State private var publish = false
    @State private var showFlag = false
    @State private var nameSelection = NameSelection()
    @State private var errorText: String?
    @State private var rejection: String?
    @State private var draftFailed = false
    @State private var confirmDiscard = false
    @State private var submitting = false
    @State private var saved = false

    init(topic: Topic, draft: String?) {
        self.topic = topic
        _text = State(initialValue: draft ?? "")
    }

    private var showsCount: Bool { text.clean.count >= CaptionLimit.characters - 10 }
    private var overLimit: Bool { text.clean.count > CaptionLimit.characters }
    private var countInTitle: Bool { type.isAccessibilitySize && focused && showsCount && !overLimit }

    private var disclosureHeight: CGFloat { 14 * lineHeight }

    private func needsInlineActions(in height: CGFloat) -> Bool {
        if saved { return true }
        if !focused {
            if publish && rejection != nil { return true }
            if publish && !type.isAccessibilitySize {
                let room = height - editorHeight - (showsCount ? lineHeight : 0)
                return room < disclosureHeight
            }
            return type.isAccessibilitySize && (type >= .accessibility3 || showsCount || height < 7 * lineHeight)
        }
        if !type.isAccessibilitySize { return false }
        if publish || overLimit { return true }
        let minimum = text.isEmpty ? max(lineHeight, editorHeight) : lineHeight
        return writingHeight(in: height - actionHeight) < minimum
    }

    private var gap: CGFloat { type.isAccessibilitySize ? LayoutScale.fieldGap : LayoutScale.rowGap }
    private let minimumPhotoHeight: CGFloat = 48
    private let lineGap: CGFloat = 2

    private func writingHeight(in height: CGFloat) -> CGFloat {
        let warning = type.isAccessibilitySize && overLimit ? warningHeight + gap : 0
        return height - LayoutScale.pageTop - 2 * LayoutScale.fieldGap - LayoutScale.ruleThickness - warning
    }

    private func lineLimit(in height: CGFloat) -> Int {
        guard focused else { return 5 }
        if height < 180 || (type >= .accessibility4 && overLimit && height < 360) { return 1 }
        let room = writingHeight(in: height)
        let lines = Int((room + lineGap) / (lineHeight + lineGap))
        return min(type.isAccessibilitySize ? 2 : 5, max(1, lines))
    }

    private var disabled: Bool {
        text.clean.isEmpty || overLimit || submitting || model.working || (publish && rejection != nil)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let layout = PromptLayout(width: geo.size.width, type: type)
                let inlineActions = layout.paired || needsInlineActions(in: geo.size.height)
                let editorSpace = inlineActions ? geo.size.height : max(0, geo.size.height - actionHeight)
                let photoSpace = publish && !focused ? geo.size.height : editorSpace
                let fitDetails = publish && !focused && !inlineActions && !type.isAccessibilitySize
                let compact = fitDetails && editorSpace - editorHeight < disclosureHeight
                let bottom = inlineActions ? LayoutScale.pageBottom : (focused || compact ? LayoutScale.fieldGap : LayoutScale.rowGap)
                let stack = layout.stack(spacing: compact ? LayoutScale.fieldGap : gap, alignment: .top)
                let usableHeight = max(0, editorSpace - LayoutScale.pageTop - bottom)
                stack {
                    if layout.paired {
                        TopicImage(topic: topic)
                            .frame(maxWidth: .infinity, maxHeight: max(100, editorSpace - 32))
                            .frame(width: layout.pictureWidth)
                    } else if let photoHeight = photoHeight(in: photoSpace, width: geo.size.width) {
                        TopicImage(topic: topic)
                            .frame(maxWidth: .infinity, minHeight: fitDetails ? minimumPhotoHeight : nil,
                                   maxHeight: photoHeight)
                    }
                    editor(editorSpace: editorSpace, inlineActions: inlineActions, compact: compact)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: fitDetails)
                        .layoutPriority(fitDetails ? 1 : 0)
                }
                .frame(idealHeight: fitDetails ? usableHeight : nil, alignment: .top)
                .pageScroll(bottom: bottom, width: layout.pageWidth)
                .clipped()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !inlineActions {
                        actions
                            .padding(.horizontal, LayoutScale.margin).padding(.vertical, 8)
                            .background(Color.paper)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionHeight = $0 }
                    }
                }
            }
            .ignoresSafeArea(focused ? [] : .keyboard, edges: .bottom)
            .canvas()
            .navigationTitle(topic.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if countInTitle {
                    ToolbarItem(placement: .principal) {
                        countLabel.font(.headline)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    if !saved {
                        Button {
                            if draftFailed { confirmDiscard = true } else { dismiss() }
                        } label: {
                            Image(.pinClose)
                        }
                        .accessibilityLabel(L("閉じる"))
                        .disabled(submitting)
                    }
                }
                if !text.isEmpty && !saved {
                    ToolbarItem(placement: .primaryAction) {
                        Button(L("下書きを破棄"), image: .pinTrash, role: .destructive) { confirmDiscard = true }
                            .tint(Color.warningInk)
                            .disabled(submitting)
                    }
                }
            }
            .alert(L("下書きを破棄しますか？"), isPresented: $confirmDiscard) {
                Button(L("破棄して閉じる"), role: .destructive) {
                    do {
                        try model.change { $0.drafts[topic.id] = nil }
                        dismiss()
                    } catch { errorText = error.localizedDescription }
                }
                Button(L("キャンセル"), role: .cancel) {}
            }
            .interactiveDismissDisabled(submitting || draftFailed)
            .onAppear { focused = true }
            .onChange(of: phase) { _, state in
                guard state != .active else { return }
                saveDraft()
                if !draftFailed { finishDraft() }
            }
            .onDisappear { finishDraft() }
        }
    }

    private func editor(editorSpace: CGFloat, inlineActions: Bool, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? LayoutScale.fieldGap : gap) {
            WritingField(focus: $focused) {
                NotebookTextField(label: L("ひとこと"), identifier: "caption", text: $text, focus: $focused)
                    .font(.seedTitle3)
                    .lineSpacing(lineGap)
                    .lineLimit(1...lineLimit(in: editorSpace))
                    .frame(minHeight: LayoutScale.control)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { editorHeight = $0 }
                    .tint(Color.mainInk)
                    .onChange(of: text) { _, _ in
                        saveDraft()
                        rejection = nil
                        if !saved { errorText = nil }
                    }
            }
            .disabled(submitting || saved)
            if !saved && !submitting && !overLimit && (!publish || focused) {
                HintButton(topic: topic) {
                    if !publish { focused = false }
                }
                .id(topic.id)
            }
            if let errorText { ErrorNote(text: errorText) }
            if draftFailed { ErrorNote(text: L("下書きを保存できません。閉じる前に文章をコピーしてください。")) }
            if publish && rejection == nil && !saved {
                PublicationInfo()
                    .padding(.top, type.isAccessibilitySize || compact ? 0 : 4)
                FlagChoice(showFlag: $showFlag)
                    .disabled(submitting)
                NameChoiceRow(selection: $nameSelection)
                    .disabled(submitting)
            }
            if inlineActions {
                actions.padding(.top, type.isAccessibilitySize ? 0 : 4)
            }
        }
    }

    private func photoHeight(in height: CGFloat, width: CGFloat) -> CGFloat? {
        if focused || !publish {
            let reserve: CGFloat = !publish && !overLimit && !type.isAccessibilitySize ? 88 + gap : 0
            let room = writingHeight(in: height) - editorHeight - gap - reserve
            guard height >= 180, room >= minimumPhotoHeight else { return nil }
            let preferred = type.isAccessibilitySize ? 76 : min(192, width * 0.45)
            return min(room, preferred)
        }
        if type.isAccessibilitySize {
            return max(minimumPhotoHeight, min(76, height * 0.095))
        }
        return max(98, min(192, height * 0.28))
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if saved {
                Button(L("閉じる")) { dismiss() }.buttonStyle(ActionStyle(level: .main))
            } else {
                if publish, let rejection {
                    VStack(alignment: .leading, spacing: 4) {
                        ErrorNote(text: rejection)
                        Text(L("「自分だけ」に切り替えると保存できます"))
                            .font(.seedFootnote).foregroundStyle(Color.softInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("private-save-hint")
                    }
                } else if showsCount && !countInTitle {
                    characterCount
                        .padding(.bottom, focused && type >= .accessibility4 && overLimit ? 24 : 0)
                }
                if type.isAccessibilitySize && (!focused || publish) {
                    audience()
                    submitButton()
                } else {
                    ViewThatFits(in: .horizontal) {
                        actionRow(narrow: false)
                        if publish { actionRow(narrow: true) }
                        VStack(spacing: 8) {
                            audience()
                            submitButton()
                        }
                    }
                }
            }
        }
    }

    private var countLabel: some View {
        CharacterCount(count: text.clean.count, limit: CaptionLimit.characters)
    }

    private var characterCount: some View {
        let count = text.clean.count
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            if overLimit {
                Text(L("あと%ld文字減らしてください", count - CaptionLimit.characters))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("excess-characters")
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { warningHeight = $0 }
            }
            Spacer(minLength: 0)
            if !overLimit || !type.isAccessibilitySize {
                countLabel
            }
        }
        .font(.seedFootnote.monospacedDigit())
        .foregroundStyle(overLimit ? Color.warningInk : Color.softInk)
    }

    private func actionRow(narrow: Bool) -> some View {
        HStack(spacing: 8) {
            audience(narrow: narrow).fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            submitButton(narrow: narrow).fixedSize(horizontal: true, vertical: false)
        }
    }

    private func audience(narrow: Bool = false) -> some View {
        Menu {
            Button(L("自分だけ")) {
                publish = false
                showFlag = false
            }
            Button(L("同じお題の投稿者")) {
                focused = false
                publish = true
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                if !narrow && (!publish || !type.isAccessibilitySize) {
                    audienceLabel(withIcon: true)
                        .fixedSize(horizontal: true, vertical: false)
                } else if type >= .accessibility4 {
                    audienceLabel(withIcon: false)
                        .fixedSize(horizontal: true, vertical: false)
                    audienceLabel(withIcon: false)
                        .font(.seedFootnoteBold)
                        .fixedSize(horizontal: true, vertical: false)
                }
                audienceLabel(withIcon: false)
            }
            .font(.seedSubheadlineBold)
            .foregroundStyle(publish ? Color.secondaryInk : Color.ink)
            .frame(minHeight: LayoutScale.control)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(L("公開範囲"))
        .accessibilityValue(publish ? L("同じお題の投稿者") : L("自分だけ"))
        .accessibilityIdentifier("audience")
        .disabled(submitting)
    }

    private func audienceLabel(withIcon: Bool) -> some View {
        HStack(spacing: 6) {
            if withIcon { Pin(publish ? .pinPeople : .pinLock, size: 18) }
            Text(publish ? L("同じお題の投稿者") : L("自分だけ"))
                .fixedSize(horizontal: false, vertical: true)
            Pin(.pinDown, size: withIcon ? 13 : 11)
        }
    }

    private func submitButton(narrow: Bool = false) -> some View {
        Button { submit() } label: {
            PendingLabel(pending: submitting && publish, checking: model.reviewing) {
                if publish { PublishTitle(title: L("公開する"), narrow: narrow) }
                else { Text(L("保存")).frame(minWidth: type.isAccessibilitySize ? 72 : 118).accessibilityLabel(L("自分だけに保存")) }
            }
            .tint(Color.paper)
        }
        .disabled(disabled)
        .buttonStyle(ActionStyle(level: .main, pending: submitting))
        .accessibilityIdentifier("send")
    }

    private func saveDraft() {
        guard !saved, !submitting else { return }
        do {
            try model.saveDraft(text, for: topic)
            draftFailed = false
        } catch { draftFailed = true }
    }

    private func finishDraft() {
        do { try model.finishDraft() }
        catch { model.message = error.localizedDescription }
    }

    private func submit() {
        guard !disabled else { return }
        errorText = nil
        submitting = true
        let line = text
        let id = UUID().uuidString.lowercased()
        let share = publish
        let includeFlag = share && showFlag
        let pen = share ? nameSelection.selected(in: model.journal) : nil
        Task {
            do {
                try await model.save(line, for: topic, publish: share, showFlag: includeFlag, pen: pen, id: id)
                dismiss()
                return
            } catch let failure as ServerFailure where failure.error == "nameTaken" && model.journal.records[id] == nil {
                focused = false
                nameSelection.conflict = true
            } catch where error.blocksPublication {
                focused = false
                rejection = error.localizedDescription
            } catch {
                focused = false
                saved = model.journal.records[id] != nil
                let privateOnly = saved && model.journal.records[id]?.publication == nil
                errorText = (privateOnly ? L("自分だけに保存しました。") + " " : "") + error.localizedDescription
            }
            submitting = false
        }
    }
}

struct VisibilitySheet: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var height
    let recordID: String
    @State private var errorText: String?
    @State private var rejection: String?
    private enum Action { case check, publish, withdraw }
    @State private var pending: (action: Action, record: Record)?
    private var busy: Bool { pending != nil }
    @State private var confirmingWithdrawal = false
    @State private var showFlag = false
    @State private var nameSelection = NameSelection()

    var body: some View {
        NavigationStack {
            if let record = pending?.record ?? model.journal.records[recordID] {
                let canPublish = record.publication == nil && record.deliveries.isEmpty && rejection == nil
                let pinAction = canPublish && !type.isAccessibilitySize && height != .compact
                VStack(spacing: 16) {
                    TopicImage(topic: record.topic).frame(maxHeight: canPublish ? 144 : LayoutScale.photoHeight)
                    AnswerText(value: record.text)
                        .padding(.vertical, 4)
                    if record.publication == nil && record.deliveries.isEmpty {
                        Label(record.visibility, image: .pinLock)
                            .font(.seedSubheadline)
                            .foregroundStyle(Color.softInk)
                            .padding(.top, -8)
                    }
                    Divider()
                    if let errorText { ErrorNote(text: errorText) }
                    if let link = record.publication {
                        let needsCheck = link.state == .visible && !model.timeline.showsPublished(record)
                        let visible = link.state == .visible && !needsCheck
                        Label(status(needsCheck ? .pending : link.state), image: visible ? .pinPeople : .pinAlert)
                            .font(visible ? .seedHeadline : .seedBody)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(visible ? Color.secondaryInk : Color.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if link.state != .visible || needsCheck {
                            Button { run(.check) { try await model.check(record) } } label: {
                                PendingLabel(pending: pending?.action == .check) { Text(L("公開状態を確認")) }.tint(Color.paper)
                            }
                                .buttonStyle(ActionStyle(level: .main, pending: pending?.action == .check))
                                .accessibilityIdentifier("check-status")
                        }
                        Button { confirmingWithdrawal = true } label: {
                            PendingLabel(pending: pending?.action == .withdraw) { Text(L("公開を取り消す")) }
                        }
                            .buttonStyle(ActionStyle(level: .withdrawal, pending: pending?.action == .withdraw))
                            .accessibilityIdentifier("withdraw")
                    } else {
                        if !record.deliveries.isEmpty {
                            Text(L("以前の「輪」で共有したひとことです。「みんなの投稿」には載りません。"))
                            Button { withdraw(record) } label: {
                                PendingLabel(pending: pending?.action == .withdraw) { Text(L("以前の共有を取り消す")) }
                            }
                                .buttonStyle(ActionStyle(level: .withdrawal, pending: pending?.action == .withdraw))
                                .accessibilityIdentifier("withdraw-legacy")
                        } else if let rejection {
                            ErrorNote(text: rejection)
                        } else {
                            PublicationInfo()
                            FlagChoice(showFlag: $showFlag)
                            NameChoiceRow(selection: $nameSelection)
                            if !pinAction { publishButton(record) }
                        }
                    }
                }
                .pageScroll(bottom: pinAction ? LayoutScale.rowGap : LayoutScale.pageBottom)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if pinAction {
                        publishButton(record)
                            .columns(top: 8, bottom: 8)
                            .background(Color.paper)
                    }
                }
                .disabled(busy)
                .navigationTitle(L("公開範囲"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { CloseButton(disabled: busy) }
                .interactiveDismissDisabled(busy)
                .confirmWithdrawal(isPresented: $confirmingWithdrawal, published: model.timeline.showsPublished(record) && model.journal.isLastPublished(record)) {
                    withdraw(record)
                }
            }
        }
    }

    private func publishButton(_ record: Record) -> some View {
        Button { run(.publish) { try await model.publish(record, showFlag: showFlag, pen: nameSelection.selected(in: model.journal)) } } label: {
            PendingLabel(pending: pending?.action == .publish, checking: model.reviewing) {
                Text(L("公開する"))
            }.tint(Color.paper)
        }
            .buttonStyle(ActionStyle(level: .main, pending: pending?.action == .publish))
            .accessibilityIdentifier("publish")
    }

    private func status(_ state: Publication.State) -> String {
        switch state {
        case .visible: L("公開中")
        case .held: L("この投稿は公開を停止しています。")
        case .pending: L("公開できたか分かりません。今のままでも公開を取り消せます。")
        case .removing: L("公開を取り消せたか分かりません。")
        }
    }

    private func withdraw(_ record: Record) {
        run(.withdraw) {
            try await model.makePrivate(record)
            model.confirm(L("公開を取り消しました"))
        }
    }

    private func run(_ kind: Action, _ action: @escaping @MainActor () async throws -> Void) {
        guard !busy, let record = model.journal.records[recordID] else { return }
        errorText = nil
        pending = (kind, record)
        Task {
            do {
                try await action()
                if kind != .check { dismiss(); return }
            } catch let failure as ServerFailure where failure.error == "nameTaken" {
                nameSelection.conflict = true
            } catch where error.blocksPublication {
                rejection = error.localizedDescription
            } catch {
                if model.journal.records[recordID]?.publication?.state == .pending,
                   case Problem.unknownPublication = error {
                    pending = nil
                    return
                }
                errorText = error.localizedDescription
            }
            pending = nil
        }
    }
}

extension View {
    func confirmWithdrawal(isPresented: Binding<Bool>, published: Bool, action: @escaping () -> Void) -> some View {
        alert(L("公開を取り消しますか？"), isPresented: isPresented) {
            Button(L("公開を取り消す"), role: .destructive, action: action)
            Button(L("キャンセル"), role: .cancel) {}
        } message: {
            Text(published ? L("この投稿と、もらった「笑った」を削除します。このお題の投稿は読めなくなります。この端末に保存したひとことは残ります。") :
                 L("この投稿と、もらった「笑った」を削除します。この端末に保存したひとことは残ります。"))
        }
    }
}
