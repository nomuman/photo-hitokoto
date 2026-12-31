import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(Notebook.self) private var model
    @EnvironmentObject private var reminders: Reminders
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var launch
    @State private var errorText: String?
    @State private var erasure: Notebook.Erasure?
    @State private var oldIdentity = false
    @State private var publicIdentity = false
    @State private var showDeletion = false
    @State private var confirmPhotos = false
    @State private var clearedPhotos = false

    private var hasLegacy: Bool { model.journal.hasLegacy || oldIdentity }
    private var selections: Set<Slot> { model.journal.notifications }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: Binding(
                        get: { model.journal.opensReader == true },
                        set: { value in model.note { $0.opensReader = value } }
                    )) {
                        Text(L("起動時におすすめを開く"))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(ReadingToggleStyle())
                    .accessibilityIdentifier("open-reader")
                }
                Section {
                    ForEach(Slot.allCases) { slot in
                        Toggle(isOn: Binding(
                            get: { selections.contains(slot) },
                            set: { active in setReminder(slot, to: active) }
                        )) {
                            HStack(spacing: 12) {
                                if DateText.japaneseClock {
                                    Image(slot == .morning ? .pinMorning : .pinEvening)
                                        .foregroundStyle(Color.softInk)
                                        .frame(minWidth: 24)
                                        .accessibilityHidden(true)
                                }
                                Text(verbatim: DateText.japaneseClock ? slot.time : slot.localTime)
                                    .monospacedDigit()
                            }
                        }
                        .disabled(reminders.busy)
                        .accessibilityIdentifier("notify-\(slot.rawValue)")
                    }
                    if reminders.status == .denied {
                        Button(L("端末の通知設定へ")) {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { launch(url) }
                        }
                    } else if reminders.status.warning != nil {
                        Button(L("予約を確認し直す")) { Task { await reminders.update(model.journal, ask: true) } }
                            .disabled(reminders.busy)
                            .accessibilityIdentifier("retry-notifications")
                    }
                } header: {
                    Text(L("お題の通知")).font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
                } footer: {
                    if let detail = reminders.status.detail {
                        HStack(spacing: 8) {
                            if reminders.busy { ProgressView().controlSize(.small) }
                            else if reminders.status == .scheduled { Pin(.pinCheck, size: 16) }
                            Text(verbatim: detail)
                                .font(.seedFootnote)
                                .fixedSize(horizontal: false, vertical: true)
                                .foregroundStyle(reminders.status.warning == nil ? Color.softInk : Color.warningInk)
                                .accessibilityIdentifier(reminders.status.warning == nil ? "notification-progress" : "notification-status")
                        }
                    }
                }
                Section {
                    if !model.journal.published.isEmpty {
                        NavigationLink {
                            ShowcaseView()
                        } label: {
                            Text(L("代表作と公開名"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityIdentifier("showcase")
                    }
                    if !model.journal.blocked.isEmpty || !model.journal.hidden.isEmpty {
                        NavigationLink(L("ブロックと非表示")) { BlockedList() }
                    }
                    NavigationLink(L("遊び方と公開範囲")) { AboutView(version: version) }
                    Link(destination: PhotoClient.supportURL) {
                        Label(L("投稿のルールとお問い合わせ"), image: .pinHelp)
                    }
                    .accessibilityIdentifier("support-link")
                    Link(destination: PhotoClient.privacyURL) {
                        HStack {
                            Text(L("プライバシー"))
                            Spacer()
                            Pin(.pinExternal, size: 16)
                        }
                    }
                }
                Section {
                    DisclosureGroup(L("データの削除"), isExpanded: $showDeletion) {
                        Text(L("アプリを削除すると端末の記録は消えます。公開した投稿は先にここで削除してください。"))
                            .font(.seedFootnote).foregroundStyle(Color.softInk)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L("投稿や記録を削除しても、利用停止は解除されません。"))
                            .font(.seedFootnote).foregroundStyle(Color.softInk)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(role: .destructive) { confirmPhotos = true } label: {
                            Label {
                                Text(L("保存したお題写真を削除"))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } icon: {
                                Pin(.pinPhoto, size: 22)
                            }
                                .foregroundStyle(Color.ink)
                        }
                        .disabled(model.working || clearedPhotos || (!selections.isEmpty && reminders.busy))
                        .accessibilityIdentifier("clear-photos")
                        if clearedPhotos {
                            Label(L("お題写真を削除しました。"), image: .pinCheck)
                                .font(.seedFootnote).foregroundStyle(Color.softInk)
                                .accessibilityIdentifier("photos-cleared")
                        }
                        if model.journal.usesWorld || publicIdentity {
                            eraseButton(.world)
                        }
                        if hasLegacy { eraseButton(.legacy) }
                        eraseButton(.all)
                    }
                    if let errorText { ErrorNote(text: errorText) }
                }
            }
            .font(.seedBody)
            .scrollContentBackground(.hidden)
            .background(Color.surface)
            .tint(Color.secondaryInk)
            .navigationTitle(L("設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton(disabled: model.working) }
            .interactiveDismissDisabled(model.working)
            .task {
                publicIdentity = await model.api.hasIdentity()
                oldIdentity = await model.api.hasIdentity(legacy: true)
            }
            .alert(L("保存したお題写真を削除"), isPresented: $confirmPhotos) {
                Button(L("削除する"), role: .destructive) {
                    Task {
                        do {
                            try await TopicPhotos.shared.clear()
                            clearedPhotos = true
                            errorText = nil
                        } catch { errorText = error.localizedDescription }
                    }
                }.accessibilityIdentifier("confirm-clear-photos")
                Button(L("キャンセル"), role: .cancel) {}
            } message: {
                Text(L("記録と下書きは残ります。写真は次に必要なときに再取得します。"))
            }
            .alert(erasure?.title ?? "", isPresented: Binding(
                get: { erasure != nil }, set: { if !$0 { erasure = nil } }
            ), presenting: erasure) { mode in
                Button(L("削除する"), role: .destructive) { erase(mode) }
                    .accessibilityIdentifier("accept-erasure")
                Button(L("キャンセル"), role: .cancel) {}
            } message: { mode in Text(mode.details(hasLegacy: hasLegacy)) }
        }
        .overlay(alignment: .bottom) {
            ConfirmationNotice(result: model.confirmation).padding(.bottom, 16)
        }
    }

    private func eraseButton(_ mode: Notebook.Erasure) -> some View {
        let symbol: ImageResource = switch mode {
        case .world: .pinPeople
        case .legacy: .pinGroup
        case .all: .pinTrash
        }
        return Button(role: .destructive) { erasure = mode } label: {
            Label(mode.title, image: symbol)
                .foregroundStyle(Color.warningInk)
                .font(mode == .all ? .seedHeadline : .seedBody)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(model.working || !model.pendingLaughs.isEmpty)
        .accessibilityIdentifier("erase-" + mode.rawValue)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return (info?["CFBundleShortVersionString"] as? String ?? "") + " (" + (info?["CFBundleVersion"] as? String ?? "") + ")"
    }

    private func setReminder(_ slot: Slot, to active: Bool) {
        do {
            try model.change {
                if active { $0.notifications.insert(slot) } else { $0.notifications.remove(slot) }
                $0.askedForReminders = true
            }
            Task { await reminders.update(model.journal, ask: active) }
        } catch { errorText = error.localizedDescription }
    }

    private func erase(_ mode: Notebook.Erasure) {
        Task {
            do {
                try await model.erase(mode)
                if mode == .all {
                    await reminders.update(model.journal)
                    UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                    try await TopicPhotos.shared.clear()
                }
                dismiss()
                model.confirm(L("削除しました"))
            } catch { errorText = error.localizedDescription }
        }
    }
}

extension Notebook.Erasure {
    var title: String {
        switch self {
        case .world: L("公開した投稿と反応を削除")
        case .legacy: L("旧版の共有データを削除")
        case .all: L("すべての記録を削除")
        }
    }

    func details(hasLegacy: Bool) -> String {
        switch self {
        case .world: return L("公開した投稿、代表作、公開名、反応、投票を削除します。端末の記録と下書きは残ります。")
        case .legacy: return L("旧版で共有した投稿を削除し、自分が作ったグループも閉じます。端末の記録は残ります。")
        case .all:
            let summary = L("投稿、共有先、端末の記録と下書きを削除し、通知を止めます。元には戻せません。")
            return hasLegacy ? summary + "\n\n" + L("以前の「輪」からも抜け、自分の投稿と「笑った」を削除します。自分が作った輪は閉じ、全員の投稿が消えます。") : summary
        }
    }
}

private struct BlockedList: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Notebook.self) private var model
    var body: some View {
        List {
            if !model.journal.blocked.isEmpty {
                Section {
                    ForEach(model.journal.blocked.keys.sorted(), id: \.self) { key in
                        HStack {
                            Text(verbatim: model.journal.blocked[key] ?? "")
                            Spacer()
                            Button(L("解除")) {
                                model.note(L("ブロックを解除しました")) { $0.blocked[key] = nil }
                            }
                                .frame(minWidth: LayoutScale.control, minHeight: LayoutScale.control)
                                .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text(L("ブロックした人")).font(.seedSubheadlineBold).foregroundStyle(Color.softInk)
                }
            }
            if !model.journal.hidden.isEmpty {
                Button(L("隠した投稿を再表示")) {
                    model.note(L("非表示の投稿を戻しました")) { $0.hidden.removeAll() }
                }
            }
        }
        .font(.seedBody)
        .scrollContentBackground(.hidden)
        .background(Color.surface)
        .tint(Color.secondaryInk)
        .navigationTitle(L("ブロックと非表示"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.journal.blocked.isEmpty && model.journal.hidden.isEmpty) { _, empty in
            if empty { dismiss() }
        }
    }
}

private struct AboutView: View {
    let version: String

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            section(L("お題")) {
                Text(L("同じお題に何度でも書けます。1件60文字まで。"))
                Text(L("「お題一覧」で前のお題を探したり、下書きの続きを書いたりできます。"))
            }
            section(L("自分だけ")) {
                Text(L("下書きと記録はこの端末に保存します。考えた時間は写真を開いてから保存するまで。アプリを閉じていた時間も含みます。"))
                Text(L("「お題だけを共有」では写真とリンクを送れます。「ひとこと付きで共有」なら、自分のひとことも入ります。どちらもアプリ内の公開範囲は変わりません。"))
            }
            section(L("みんなの投稿")) {
                Text(L("自分のひとことを公開している間だけ、同じお題の投稿が読めます。"))
                Text(L("朝と夕方は別のお題です。下書きや「自分だけ」では、ほかの人の投稿は読めません。"))
                NavigationLink {
                    SampleViewContent()
                } label: {
                    HStack {
                        Pin(.pinTranslate)
                        Text(L("翻訳の例"))
                        Spacer()
                        Pin(.pinForward, size: 14, directional: true)
                    }
                    .frame(minHeight: LayoutScale.control)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ActionStyle(level: .secondary))
                Text(L("自分で選んだ代表作にだけ、公開名を付けられます。保存までの時間はほかの人には見えません。"))
                Text(L("国旗は投稿ごとに選べます。投稿時の接続元から推定した国・地域を表します。自分の投稿の「…」から国旗だけを外せます。"))
                Text(L("「公開する」を選んだときだけ、この端末で内容を確認します。AIが使えるときは、個人情報や暴言、露骨な性的表現、宣伝などがないかを調べます。"))
                Text(L("日本時間21時までの「笑った」で、写真ごとと一日全体のベストが決まります。"))
                Text(L("同票の場合と主催者について"))
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Text(L("投稿の「…」から通報したり、投稿者をブロックしたりできます。"))
                Link(L("投稿のルールとお問い合わせ"), destination: PhotoClient.supportURL)
                    .accessibilityIdentifier("about-support")
                Text(verbatim: version).font(.seedFootnote).foregroundStyle(Color.softInk)
            }
        }
        .lineSpacing(3)
        .pageScroll()
        .navigationTitle(L("遊び方と公開範囲"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(.seedTitle3)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
