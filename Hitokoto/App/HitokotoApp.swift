import SwiftUI

@main
struct HitokotoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var model = Notebook.startup()
    @StateObject private var reminders = Reminders()

    init() {
        LineSeed.configureControls()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .font(.seedBody)
                .environment(model)
                .environmentObject(reminders)
                .tint(Color.accentInk)
                .onOpenURL { url in
                    if let topic = Topic(link: url) { model.receive(.prompt(topic)) }
                }
                .onChange(of: delegate.route, initial: true) { _, event in
                    if let event {
                        model.receive(.notice(event.topic))
                        delegate.route = nil
                    }
                }
                .task(id: phase) {
                    guard phase == .active, !model.readError else { return }
                    model.tick()
                    model.resumeEvent()
                    await reminders.update(model.journal.notifications)
                }
                .task(id: phase) {
                    guard phase == .active else { return }
                    while !Task.isCancelled {
                        model.tick()
                        let next = Topic.next(at: model.current).release
                        let seconds = max(0.2, min(60, next.timeIntervalSinceNow + 0.1))
                        do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                    }
                }
        }
    }
}

private struct RootView: View {
    @Environment(Notebook.self) private var model
    @EnvironmentObject private var reminders: Reminders

    var body: some View {
        @Bindable var model = model
        Group {
            if model.readError {
                VStack(spacing: 20) {
                    ErrorNote(text: Problem.read.localizedDescription)
                    Button(L("読み直す")) {
                        model.load()
                        if !model.readError {
                            model.resumeEvent()
                            Task { await reminders.update(model.journal.notifications) }
                        }
                    }.buttonStyle(Press())
                }.padding(24)
            } else {
                TabView(selection: $model.tab) {
                    TodayView()
                        .tabItem { Label(L("お題"), systemImage: "photo") }.tag(Screen.today)
                    WorldView()
                        .tabItem { Label(L("みんなの投稿"), systemImage: "text.bubble") }.tag(Screen.world)
                    HistoryView()
                        .tabItem { Label(L("お題一覧"), systemImage: "rectangle.stack") }.tag(Screen.history)
                }.tint(Color.ink)
            }
        }
        .sensoryFeedback(.success, trigger: model.successCount)
        .sheet(item: $model.page, onDismiss: model.resumeEvent) { page in
            switch page {
            case .share(let post): ShareSheet(post: post)
            case .settings: SettingsView()
            case .compose(let topic): Composer(topic: topic, draft: model.journal.drafts[topic.id])
            case .visibility(let topic): VisibilitySheet(topic: topic)
            case .photo(let topic): BigPhoto(topic: topic)
            case .weekly: WeeklyView()
            case .showcase: ShowcaseView()
            }
        }
        .onChange(of: model.working) { _, busy in if !busy { model.resumeEvent() } }
        .alert(L("お知らせ"), isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button(L("閉じる"), role: .cancel) {} } message: { Text(model.message ?? "") }
    }
}

private extension Notebook {
    static func startup() -> Notebook {
        #if DEBUG && targetEnvironment(simulator)
        if let fixture = ProcessInfo.processInfo.environment["HITOKOTO_TEST_JOURNAL"],
           let id = UUID(uuidString: fixture) {
            let directory = URL.applicationSupportDirectory.appending(path: "test-" + id.uuidString)
            var moderator = CaptionModerator.onDevice
            #if HITOKOTO_LOCAL_WORLD
            if let blocked = ProcessInfo.processInfo.environment["HITOKOTO_TEST_BLOCKED_CAPTION"] {
                moderator = CaptionModerator { caption in caption == blocked ? .block(.spam) : .uncertain }
            }
            #endif
            return Notebook(file: JournalFile(directory: directory), api: WorldAPI(account: "test-" + id.uuidString),
                            moderator: moderator)
        }
        #endif
        return Notebook()
    }
}
