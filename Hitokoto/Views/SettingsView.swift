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

    private var hasLegacy: Bool { model.journal.hasLegacy || oldIdentity }
    private var selections: Set<Slot> { model.journal.notifications }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(L("起動時におすすめを開く"), isOn: Binding(
                        get: { model.journal.opensReader == true },
                        set: { value in model.note { $0.opensReader = value } }
                    ))
                    .accessibilityIdentifier("open-reader")
                } footer: { Text(L("公開中のひとことがあるときに、おすすめから始めます。")) }
                Section {
                    ForEach(Slot.allCases) { slot in
                        Toggle(isOn: Binding(
                            get: { selections.contains(slot) },
                            set: { active in setReminder(slot, to: active) }
                        )) {
                            Text(verbatim: DateText.japaneseClock ? slot.title + "  " + slot.time : slot.localTime)
                        }
                        .disabled(reminders.busy)
                        .accessibilityIdentifier("notify-\(slot.rawValue)")
                    }
                    if reminders.status == .denied {
                        Button(L("iPhoneの通知設定へ")) {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { launch(url) }
                        }
                    } else if !selections.isEmpty || reminders.status == .unavailable {
                        Button(L("予約を確認し直す")) { Task { await reminders.update(selections, ask: true) } }
                            .disabled(reminders.busy)
                            .accessibilityIdentifier("retry-notifications")
                    }
                } header: { Text(L("お題の通知")) } footer: {
                    Text(verbatim: reminders.status.message).accessibilityIdentifier("notification-status")
                }
                Section {
                    if #available(iOS 18, *) {
                        NavigationLink(L("翻訳の例")) { SampleViewContent() }
                    }
                    NavigationLink(L("ブロックと非表示")) { BlockedList() }
                    NavigationLink(L("写真と投稿について")) { AboutView() }
                    Link(L("プライバシー"), destination: WorldAPI.origin.appending(path: "privacy"))
                }
                Section {
                    if model.journal.usesWorld || publicIdentity {
                        eraseButton(.world)
                    }
                    if hasLegacy {
                        eraseButton(.legacy)
                    }
                    eraseButton(.all)
                    if let errorText { ErrorNote(text: errorText) }
                } header: { Text(L("データの削除")) } footer: {
                    Text(L("アプリを削除すると端末の記録は消えます。公開した投稿は先にここで削除してください。"))
                }
                LabeledContent(L("写真でひとこと"), value: version).foregroundStyle(.secondary)
            }
            .scrollContentBackground(.hidden)
            .background(Color.paper)
            .tint(Color.accentInk)
            .navigationTitle(L("設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton(disabled: model.working) }
            .interactiveDismissDisabled(model.working)
            .task {
                publicIdentity = await model.api.hasIdentity()
                oldIdentity = await model.api.hasIdentity(legacy: true)
            }
            .alert(erasure?.title ?? "", isPresented: Binding(
                get: { erasure != nil }, set: { if !$0 { erasure = nil } }
            ), presenting: erasure) { mode in
                Button(L("削除する"), role: .destructive) { erase(mode) }
                    .accessibilityIdentifier("accept-erasure")
                Button(L("キャンセル"), role: .cancel) {}
            } message: { mode in Text(mode.details(hasLegacy: hasLegacy)) }
        }
    }

    private func eraseButton(_ mode: Notebook.Erasure) -> some View {
        Button(mode.title, role: .destructive) { erasure = mode }
            .disabled(model.working)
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
            Task { await reminders.update(selections, ask: active) }
        } catch { errorText = error.localizedDescription }
    }

    private func erase(_ mode: Notebook.Erasure) {
        Task {
            do {
                try await model.erase(mode)
                if mode == .all {
                    await reminders.update([])
                    UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                }
                dismiss()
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
    @Environment(Notebook.self) private var model
    var body: some View {
        List {
            Section(L("ブロックした人")) {
                if model.journal.blocked.isEmpty { Text(L("なし")).foregroundStyle(.secondary) }
                ForEach(model.journal.blocked.keys.sorted(), id: \.self) { key in
                    HStack {
                        Text(verbatim: model.journal.blocked[key] ?? "")
                        Spacer()
                        Button(L("解除")) { model.note { $0.blocked[key] = nil } }
                    }
                }
            }
            Section {
                Button(L("隠した投稿を再表示")) { model.note { $0.hidden.removeAll() } }
                    .disabled(model.journal.hidden.isEmpty)
            }
        }
        .navigationTitle(L("ブロックと非表示"))
    }
}

private struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("お題")).font(.headline)
            Text(L("写真はAIで作った64枚。全員に同じ写真が1日2枚届きます。"))
            Text(L("自分だけ")).font(.headline)
            Text(L("下書きと記録はこの端末に保存します。考えた時間は写真を開いてから保存するまで。アプリを閉じていた時間も含みます。"))
            Text(L("世界")).font(.headline)
            Text(L("自分のひとことを公開している間だけ、みんなの答えが読めます。"))
            Text(L("同じお題で公開中の人が読めます。公開名は選んだ代表作にだけ表示します。考えた時間は非公開です。"))
            Text(L("AIが使えるときは、公開前に個人情報や暴言、露骨な性的表現、宣伝などを確認します。判定はこのiPhone内で行います。"))
            Text(L("日本時間21時までの「笑った」で、写真ごとと一日全体のベストが決まります。"))
            Text(L("問題のある投稿は「…」から通報できます。お問い合わせはTestFlightのフィードバックから。"))
        }
        .pageScroll()
        .navigationTitle(L("写真と投稿について"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
