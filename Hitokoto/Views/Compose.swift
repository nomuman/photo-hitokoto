import SwiftUI

private extension Error {
    var blocksPublication: Bool {
        self is CaptionModerator.Rejection || self as? Problem == .privateData
    }
}

private struct PublicationInfo: View {
    @Environment(Notebook.self) private var model
    @State private var needsCheck = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("このお題にひとことを公開している人だけが読めます。最初は匿名です。"))
                .font(.seedSubheadline)
                .lineSpacing(2)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            if needsCheck {
                Text(L("利用停止後の再投稿を防ぐため、App Storeがこのアプリ用に発行したIDを確認します。"))
                    .font(.seedFootnote).foregroundStyle(Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5)
                    .accessibilityIdentifier("store-use")
            }
            Link(L("投稿のルールとお問い合わせ"), destination: PhotoClient.supportURL)
                .font(.seedFootnote)
                .frame(minHeight: LayoutScale.control)
                .accessibilityIdentifier("publication-rules")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { needsCheck = await model.api.needsStoreCheck() }
    }
}

private struct FlagChoice: View {
    static let scrollID = "flag-choice"
    @Binding var showFlag: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(L("この投稿に国旗を付ける"), isOn: $showFlag)
                .font(.seedBody)
                .toggleStyle(ReadingToggleStyle())
                .tint(.secondaryInk)
                .frame(minHeight: LayoutScale.control)
                .accessibilityIdentifier("show-flag")
            if showFlag {
                Text(L("接続元から推定した国・地域を投稿に保存し、読める人に表示します。VPNなどで実際の場所と異なることがあります。"))
                    .font(.seedFootnote).lineSpacing(2).foregroundStyle(Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("flag-explanation")
            }
        }
        .id(Self.scrollID)
    }
}

private extension View {
    func publicationPage(showFlag: Bool, width: CGFloat = LayoutScale.column, bottom: CGFloat = LayoutScale.pageBottom) -> some View {
        ScrollViewReader { proxy in
            self.pageScroll(bottom: bottom, width: width)
                .onChange(of: showFlag) { _, enabled in
                    if enabled { proxy.scrollTo(FlagChoice.scrollID, anchor: .top) }
                }
        }
    }
}

struct PublishTitle: View {
    let title: String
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
            label.frame(minWidth: type.isAccessibilitySize ? 72 : 118)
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
    @State private var actionHeight: CGFloat = 0
    @State private var editorHeight: CGFloat = LayoutScale.control
    @State private var publish = false
    @State private var showFlag = false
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

    private func needsInlineActions(in height: CGFloat) -> Bool {
        if saved { return true }
        if !type.isAccessibilitySize { return publish && !focused }
        if !focused || publish || overLimit { return true }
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
                let stack = layout.stack(spacing: gap)
                stack {
                    if layout.paired {
                        TopicImage(topic: topic)
                            .frame(maxWidth: .infinity, maxHeight: max(100, editorSpace - 32))
                            .frame(width: layout.pictureWidth)
                    } else if let photoHeight = photoHeight(in: editorSpace) {
                        TopicImage(topic: topic)
                            .frame(maxWidth: .infinity, maxHeight: photoHeight)
                    }
                    editor(editorSpace: editorSpace, inlineActions: inlineActions)
                        .frame(maxWidth: .infinity)
                }
                .publicationPage(showFlag: showFlag, width: layout.pageWidth,
                                 bottom: focused && !inlineActions ? LayoutScale.fieldGap : LayoutScale.pageBottom)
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
            .onChange(of: phase) { _, state in if state != .active { saveDraft() } }
        }
    }

    private func editor(editorSpace: CGFloat, inlineActions: Bool) -> some View {
        VStack(alignment: .leading, spacing: gap) {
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
            if let errorText { ErrorNote(text: errorText) }
            if draftFailed { ErrorNote(text: L("下書きを保存できません。閉じる前に文章をコピーしてください。")) }
            if publish && rejection == nil && !saved {
                PublicationInfo()
                    .padding(.top, type.isAccessibilitySize ? 0 : 4)
                FlagChoice(showFlag: $showFlag)
                    .disabled(submitting)
            }
            if inlineActions {
                actions.padding(.top, type.isAccessibilitySize ? 0 : 4)
            }
        }
    }

    private func photoHeight(in height: CGFloat) -> CGFloat? {
        let standard = max(76, min(295, height - editorHeight - 64))
        if focused {
            let room = writingHeight(in: height) - editorHeight - gap
            guard height >= 180, room >= minimumPhotoHeight else { return nil }
            let preferred = type.isAccessibilitySize ? max(minimumPhotoHeight, min(130, height * 0.14)) : standard
            return min(room, preferred)
        }
        if type.isAccessibilitySize {
            return max(minimumPhotoHeight, min(publish ? 76 : 240, height * (publish ? 0.095 : 0.25)))
        }
        if publish {
            return max(98, min(showFlag ? 192 : LayoutScale.photoHeight, height * (showFlag ? 0.28 : 0.39)))
        }
        return standard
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
                    audience
                    submitButton
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            audience.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                            submitButton.fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(spacing: 8) {
                            audience
                            submitButton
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

    private var audience: some View {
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
                if !publish || !type.isAccessibilitySize {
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

    private var submitButton: some View {
        Button { submit() } label: {
            if submitting && model.reviewing { Text(L("この端末で確認中…")) }
            else if submitting { ProgressView().tint(Color.paper) }
            else if publish { PublishTitle(title: L("公開する")) }
            else { Text(L("保存")).frame(minWidth: type.isAccessibilitySize ? 72 : 118).accessibilityLabel(L("自分だけに保存")) }
        }
        .disabled(disabled)
        .buttonStyle(ActionStyle(level: .main))
        .accessibilityIdentifier("send")
    }

    private func saveDraft() {
        guard !saved, !submitting else { return }
        do {
            try model.change { $0.drafts[topic.id] = text.isEmpty ? nil : text }
            draftFailed = false
        } catch { draftFailed = true }
    }

    private func submit() {
        guard !disabled else { return }
        focused = false
        errorText = nil
        submitting = true
        let line = text
        let id = UUID().uuidString.lowercased()
        let share = publish
        let includeFlag = share && showFlag
        Task {
            do {
                try await model.save(line, for: topic, publish: share, showFlag: includeFlag, id: id)
                saved = true
                dismiss()
            } catch where error.blocksPublication {
                rejection = error.localizedDescription
            } catch {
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
    let recordID: String
    @State private var errorText: String?
    @State private var rejection: String?
    @State private var busy = false
    @State private var confirmingWithdrawal = false
    @State private var showFlag = false

    var body: some View {
        NavigationStack {
            if let record = model.journal.records[recordID] {
                VStack(spacing: 16) {
                    TopicImage(topic: record.topic).frame(maxHeight: LayoutScale.photoHeight)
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
                    if busy {
                        if model.reviewing {
                            ProgressView(L("この端末で確認中…")).frame(minHeight: LayoutScale.action)
                        } else {
                            ProgressView().frame(minHeight: LayoutScale.action)
                        }
                    } else if let link = record.publication {
                        let needsCheck = link.state == .visible && !model.timeline.showsPublished(record)
                        let visible = link.state == .visible && !needsCheck
                        Label(status(needsCheck ? .pending : link.state), image: visible ? .pinPeople : .pinAlert)
                            .font(visible ? .seedHeadline : .seedBody)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(visible ? Color.secondaryInk : Color.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if link.state != .visible || needsCheck {
                            Button(L("公開状態を確認")) { run(close: false) { try await model.check(record) } }
                                .buttonStyle(ActionStyle(level: .main))
                                .accessibilityIdentifier("check-status")
                        }
                        Button(L("公開を取り消す")) { confirmingWithdrawal = true }
                            .buttonStyle(ActionStyle(level: .withdrawal)).accessibilityIdentifier("withdraw")
                    } else {
                        if !record.deliveries.isEmpty {
                            Text(L("以前の「輪」のメンバーには、今も見える場合があります。「みんなの投稿」には載りません。"))
                            Button(L("以前の共有を取り消す")) { run { try await model.makePrivate(record) } }
                                .buttonStyle(ActionStyle(level: .withdrawal)).accessibilityIdentifier("withdraw-legacy")
                        } else if let rejection {
                            ErrorNote(text: rejection)
                        } else {
                            PublicationInfo()
                            FlagChoice(showFlag: $showFlag)
                            Button(L("公開する")) { run { try await model.publish(record, showFlag: showFlag) } }
                                .buttonStyle(ActionStyle(level: .main)).accessibilityIdentifier("publish")
                        }
                    }
                }
                .publicationPage(showFlag: showFlag)
                .navigationTitle(L("公開範囲"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { CloseButton(disabled: busy) }
                .interactiveDismissDisabled(busy)
                .confirmWithdrawal(isPresented: $confirmingWithdrawal, published: model.timeline.showsPublished(record) && model.journal.isLastPublished(record)) {
                    run { try await model.makePrivate(record) }
                }
            }
        }
    }

    private func status(_ state: Publication.State) -> String {
        switch state {
        case .visible: L("公開中")
        case .held: L("この投稿は公開を停止しています。")
        case .pending: L("公開できたか分かりません。今のままでも公開を取り消せます。")
        case .removing: L("公開を取り消せたか分かりません。")
        }
    }

    private func run(close: Bool = true, _ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        errorText = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                try await action()
                if close { dismiss() }
            } catch where error.blocksPublication {
                rejection = error.localizedDescription
            } catch {
                if model.journal.records[recordID]?.publication?.state == .pending,
                   case Problem.unknownPublication = error { return }
                errorText = error.localizedDescription
            }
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
