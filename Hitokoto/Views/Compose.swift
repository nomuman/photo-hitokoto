import SwiftUI

private extension Error {
    var blocksPublication: Bool {
        self is CaptionModerator.Rejection || self as? Problem == .privateData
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
    @State private var publish = false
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
                VStack(alignment: .leading, spacing: 12) {
                    TopicImage(topic: topic)
                        .frame(maxWidth: .infinity, maxHeight: photoHeight(in: geo.size.height))
                    VStack(alignment: .leading, spacing: 5) {
                        TextField(L("ひとこと"), text: $text, axis: .vertical)
                            .font(.system(.title3, weight: .semibold))
                            .lineLimit(1...5)
                            .frame(minHeight: 44)
                            .focused($focused)
                            .accessibilityIdentifier("caption")
                            .submitLabel(.done)
                            .onSubmit { focused = false }
                            .disabled(submitting || saved)
                            .onChange(of: text) { _, _ in
                                saveDraft()
                                rejection = nil
                                if !saved { errorText = nil }
                            }
                        Divider()
                    }
                    if let errorText { ErrorNote(text: errorText) }
                    if draftFailed { ErrorNote(text: L("下書きを保存できません。閉じる前に文章をコピーしてください。")) }
                }
                .pageScroll()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) {
                    if saved {
                        Button(L("閉じる")) { dismiss() }.buttonStyle(Press())
                    } else {
                        characterCount
                        audience
                        if publish, let rejection {
                            ErrorNote(text: rejection)
                        } else if publish {
                            Text(L("同じお題に投稿した人が読めます。名前は表示されません。"))
                                .font(.footnote).foregroundStyle(Color.softInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button { submit() } label: {
                            if submitting && model.reviewing { Text(L("このiPhoneで確認中…")) }
                            else if submitting { ProgressView().tint(Color.paper) }
                            else { Text(publish ? L("世界に公開") : L("自分だけに保存")) }
                        }
                        .disabled(disabled)
                        .buttonStyle(Press())
                        .accessibilityIdentifier("send")
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(Color.paper)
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
                            .disabled(submitting)
                    }
                }
            }
            .confirmationDialog(L("下書きを破棄しますか？"), isPresented: $confirmDiscard, titleVisibility: .visible) {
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
        if type.isAccessibilitySize { return max(48, min(260, height * 0.26)) }
        return max(80, min(295, height * 0.47))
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
                Text(verbatim: "\(count) / \(CaptionLimit.characters)")
                    .fixedSize()
                    .accessibilityLabel(L("%ld文字、上限60文字", count))
            }
        }
        .font(.footnote.monospacedDigit())
        .foregroundStyle(count > CaptionLimit.characters ? Color.accentInk : Color.softInk)
    }

    @ViewBuilder private var audience: some View {
        if type.isAccessibilitySize {
            Menu {
                Button(L("自分だけ")) { publish = false }
                Button(L("世界")) { publish = true }
            } label: {
                Label(publish ? L("世界") : L("自分だけ"), systemImage: publish ? "globe" : "lock")
                    .frame(minHeight: 44)
            }.disabled(submitting)
        } else {
            Picker(L("公開範囲"), selection: $publish) {
                Text(L("自分だけ")).tag(false)
                Text(L("世界")).tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("audience")
            .disabled(submitting)
        }
    }

    private func saveDraft() {
        guard !saved, !submitting, model.journal.records[topic.id] == nil else { return }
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
        let share = publish
        Task {
            do {
                try await model.save(line, for: topic, publish: share)
                saved = true
                dismiss()
            } catch where error.blocksPublication {
                rejection = error.localizedDescription
            } catch {
                saved = model.journal.records[topic.id] != nil
                let privateOnly = saved && model.journal.records[topic.id]?.publication == nil
                errorText = (privateOnly ? L("自分だけに保存しました。") + " " : "") + error.localizedDescription
            }
            submitting = false
        }
    }
}

struct VisibilitySheet: View {
    @Environment(Notebook.self) private var model
    @Environment(\.dismiss) private var dismiss
    let topic: Topic
    @State private var errorText: String?
    @State private var rejection: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            if let record = model.journal.records[topic.id] {
                VStack(spacing: 18) {
                    TopicImage(topic: topic).frame(maxHeight: 220)
                    Text(verbatim: record.text).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    Divider()
                    if let errorText { ErrorNote(text: errorText) }
                    if busy {
                        if model.reviewing {
                            ProgressView(L("このiPhoneで確認中…")).frame(minHeight: 50)
                        } else {
                            ProgressView().frame(minHeight: 50)
                        }
                    } else if let link = record.publication {
                        let needsCheck = link.state == .visible && (!record.isPublished || model.timeline.lockedTopics.contains(topic))
                        Text(status(needsCheck ? .pending : link.state)).font(.subheadline).foregroundStyle(Color.softInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if link.state != .visible || needsCheck {
                            Button(L("公開状態を確認")) { run(close: false) { try await model.check(record) } }
                                .accessibilityIdentifier("check-status")
                        }
                        Button(L("公開を取り消す")) { run { try await model.makePrivate(record) } }
                            .buttonStyle(Press()).accessibilityIdentifier("withdraw")
                    } else {
                        if !record.deliveries.isEmpty {
                            Text(L("以前の共有先に残っている可能性があります。"))
                            Button(L("以前の共有を取り消す")) { run { try await model.makePrivate(record) } }
                                .buttonStyle(Press()).accessibilityIdentifier("withdraw-legacy")
                        } else if let rejection {
                            ErrorNote(text: rejection)
                            Label(record.visibility, systemImage: "lock")
                                .font(.subheadline).foregroundStyle(Color.softInk)
                        } else {
                            Text(L("同じお題に投稿した人が読めます。名前は表示されません。")).font(.subheadline).foregroundStyle(Color.softInk)
                            Button(L("世界に公開")) { run { try await model.publish(record) } }
                                .buttonStyle(Press()).accessibilityIdentifier("publish")
                        }
                    }
                }
                .pageScroll()
                .navigationTitle(L("公開範囲"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { CloseButton(disabled: busy) }
                .interactiveDismissDisabled(busy)
            }
        }
    }

    private func status(_ state: Publication.State) -> String {
        switch state {
        case .visible: L("公開を取り消すと、このお題の答えも読めなくなります。手元の記録は残ります。")
        case .held: L("この投稿は公開を停止しています。")
        case .pending, .removing: L("公開状態がわかりません。確認するか、非公開に戻せます。")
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
            } catch { errorText = error.localizedDescription }
        }
    }
}
