import SwiftUI

private extension Error {
    var blocksPublication: Bool {
        self is CaptionModerator.Rejection || self as? Problem == .privateData
    }
}

private struct FlagChoice: View {
    static let scrollID = "flag-choice"
    @Binding var showFlag: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(L("この投稿に国旗を付ける"), isOn: $showFlag)
                .font(.seedSubheadline)
                .frame(minHeight: LayoutScale.control)
                .accessibilityIdentifier("show-flag")
            if showFlag {
                Text(L("接続元から推定した国・地域を投稿に保存し、読める人に表示します。VPNなどで実際の場所と異なることがあります。"))
                    .font(.seedFootnote).foregroundStyle(Color.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("flag-explanation")
            }
        }
        .id(Self.scrollID)
    }
}

private extension View {
    func publicationPage(showFlag: Bool) -> some View {
        ScrollViewReader { proxy in
            self.pageScroll()
                .onChange(of: showFlag) { _, enabled in
                    if enabled { proxy.scrollTo(FlagChoice.scrollID, anchor: .top) }
                }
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
    @State private var editorHeight: CGFloat = 44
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

    private var disabled: Bool {
        text.clean.isEmpty || text.clean.count > CaptionLimit.characters || submitting || model.working || (publish && rejection != nil)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(alignment: .leading, spacing: 6) {
                    TopicImage(topic: topic)
                        .frame(maxWidth: .infinity, maxHeight: photoHeight(in: geo.size.height))
                    VStack(alignment: .leading, spacing: 5) {
                        TextField(L("ひとこと"), text: $text, prompt: Text(L("ひとこと")).foregroundColor(.softInk), axis: .vertical)
                            .font(.seedTitle3)
                            .lineLimit(1...5)
                            .frame(minHeight: 44)
                            .background {
                                GeometryReader { field in
                                    Color.clear.onChange(of: field.size.height, initial: true) { _, height in
                                        editorHeight = height
                                    }
                                }
                            }
                            .focused($focused)
                            .tint(Color.mainInk)
                            .accessibilityIdentifier("caption")
                            .submitLabel(.done)
                            .onSubmit { focused = false }
                            .disabled(submitting || saved)
                            .onChange(of: text) { _, _ in
                                saveDraft()
                                rejection = nil
                                if !saved { errorText = nil }
                            }
                        WritingRule()
                    }
                    if let errorText { ErrorNote(text: errorText) }
                    if draftFailed { ErrorNote(text: L("下書きを保存できません。閉じる前に文章をコピーしてください。")) }
                    if publish && rejection == nil && !saved {
                        FlagChoice(showFlag: $showFlag)
                            .disabled(submitting)
                            .padding(.top, 8)
                    }
                    if type.isAccessibilitySize { actions }
                }
                .publicationPage(showFlag: showFlag)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !type.isAccessibilitySize {
                    actions
                        .padding(.horizontal, LayoutScale.margin).padding(.vertical, 9)
                        .background(Color.paper)
                }
            }
            .canvas()
            .navigationTitle(topic.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !saved {
                        Button(L("閉じる")) {
                            if draftFailed { confirmDiscard = true } else { dismiss() }
                        }.disabled(submitting)
                    }
                }
                if !text.isEmpty && !saved {
                    ToolbarItem(placement: .primaryAction) {
                        Button(L("下書きを破棄"), systemImage: "trash", role: .destructive) { confirmDiscard = true }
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

    private func photoHeight(in height: CGFloat) -> CGFloat {
        if type.isAccessibilitySize {
            return focused ? max(48, min(160, height * 0.13)) : max(48, min(260, height * 0.26))
        }
        return max(80, min(295, height - editorHeight - 61))
    }

    private var actions: some View {
        VStack(spacing: 10) {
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
                } else if text.clean.count >= CaptionLimit.characters - 10 {
                    characterCount
                }
                if type.isAccessibilitySize {
                    audience
                    submitButton
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            audience.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                            submitButton.fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(spacing: 6) {
                            audience
                            submitButton
                        }
                    }
                }
                if publish && rejection == nil {
                    Text(L("このお題にひとことを公開している人だけが読めます。最初は匿名です。"))
                        .font(.seedFootnote).foregroundStyle(Color.softInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var characterCount: some View {
        let count = text.clean.count
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            if count > CaptionLimit.characters {
                Text(L("あと%ld文字減らしてください", count - CaptionLimit.characters))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("excess-characters")
            }
            Spacer(minLength: 0)
            if count <= CaptionLimit.characters || !type.isAccessibilitySize {
                Text(verbatim: "\(count.formatted()) / \(CaptionLimit.characters.formatted())")
                    .fixedSize()
                    .accessibilityLabel(L("%ld文字、上限60文字", count))
            }
        }
        .font(.seedFootnote.monospacedDigit())
        .foregroundStyle(count > CaptionLimit.characters ? Color.warningInk : Color.softInk)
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
            HStack(spacing: 6) {
                Label(publish ? L("同じお題の投稿者") : L("自分だけ"), systemImage: publish ? "person.2" : "lock")
                Image(systemName: "chevron.down").font(.caption)
            }
            .font(.seedSubheadline)
            .foregroundStyle(publish ? Color.secondaryInk : Color.ink)
            .frame(minHeight: LayoutScale.control)
        }
        .accessibilityLabel(L("公開範囲"))
        .accessibilityValue(publish ? L("同じお題の投稿者") : L("自分だけ"))
        .accessibilityIdentifier("audience")
        .disabled(submitting)
    }

    private var submitButton: some View {
        Button { submit() } label: {
            if submitting && model.reviewing { Text(L("このiPhoneで確認中…")) }
            else if submitting { ProgressView().tint(Color.paper) }
            else if publish { Text(L("公開する")).frame(minWidth: 118) }
            else { Text(L("保存")).frame(minWidth: 118).accessibilityLabel(L("自分だけに保存")) }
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
                VStack(spacing: 18) {
                    TopicImage(topic: record.topic).frame(maxHeight: 220)
                    Text(verbatim: record.text).font(.seedTitle3).multilineTextAlignment(.center)
                    Divider()
                    if let errorText { ErrorNote(text: errorText) }
                    if busy {
                        if model.reviewing {
                            ProgressView(L("このiPhoneで確認中…")).frame(minHeight: 50)
                        } else {
                            ProgressView().frame(minHeight: 50)
                        }
                    } else if let link = record.publication {
                        let needsCheck = link.state == .visible && !model.timeline.showsPublished(record)
                        Label(status(needsCheck ? .pending : link.state), systemImage: "person.2")
                            .font(.seedSubheadline)
                            .foregroundStyle(link.state == .visible && !needsCheck ? Color.secondaryInk : Color.softInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if link.state != .visible || needsCheck {
                            Button(L("公開状態を確認")) { run(close: false) { try await model.check(record) } }
                                .buttonStyle(ActionStyle(level: .secondary))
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
                            Label(record.visibility, systemImage: "lock")
                                .font(.seedSubheadline).foregroundStyle(Color.softInk)
                        } else {
                            Text(L("このお題にひとことを公開している人だけが読めます。最初は匿名です。")).font(.seedSubheadline).foregroundStyle(Color.softInk)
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
            Text(published ? L("この投稿と、もらった「笑った」を削除します。このお題の投稿は読めなくなります。このiPhoneに保存したひとことは残ります。") :
                 L("この投稿と、もらった「笑った」を削除します。このiPhoneに保存したひとことは残ります。"))
        }
    }
}
