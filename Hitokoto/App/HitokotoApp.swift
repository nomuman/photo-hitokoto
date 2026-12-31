import ImageIO
import SwiftUI

@MainActor
final class SnapshotCover: UIView {
    static func observeScenes() {
        for name in [UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification, UIScene.didActivateNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(update), name: name, object: nil)
        }
    }

    @objc private static func update(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        for window in scene.windows {
            if notification.name == UIScene.didActivateNotification {
                hide(on: window)
            } else if window.windowLevel == .normal && !window.isHidden {
                show(on: window)
            }
        }
    }

    static func show(on window: UIWindow) {
        if let cover = window.subviews.first(where: { $0 is SnapshotCover }) {
            window.bringSubviewToFront(cover)
            return
        }
        let cover = SnapshotCover(frame: window.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = UIColor(Color.paper)
        cover.accessibilityViewIsModal = true
        window.addSubview(cover)
    }

    static func hide(on window: UIWindow) {
        window.subviews.first(where: { $0 is SnapshotCover })?.removeFromSuperview()
    }
}

@main
struct HitokotoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var model: Notebook
    @State private var showingGuide: Bool
    @StateObject private var reminders = Reminders()
    @State private var showingIntro: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    init() {
        let notebook = Notebook.startup()
        let firstLaunch = !notebook.readError && notebook.file.url == JournalFile().url
            && !FileManager.default.fileExists(atPath: notebook.file.url.path)
        _model = State(initialValue: notebook)
        _showingGuide = State(initialValue: firstLaunch)
        _showingIntro = State(initialValue: !firstLaunch)
        LineSeed.configureControls()
        SnapshotCover.observeScenes()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showingGuide && !model.readError {
                    OnboardingView {
                        withAnimation(reduceMotion || voiceOver ? nil : .easeOut(duration: 0.2)) {
                            showingGuide = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                } else {
                    RootView().transition(.identity)
                }
            }
                .overlay {
                    if showingIntro && !model.readError && !reduceMotion && !voiceOver {
                        LaunchIntro { showingIntro = false }
                    }
                }
                .onChange(of: phase, initial: true) { _, state in
                    if state == .background || reduceMotion || voiceOver || model.readError {
                        showingIntro = false
                    }
                }
                .font(.seedBody)
                .environment(model)
                .environmentObject(reminders)
                .tint(Color.secondaryInk)
                .onOpenURL { url in
                    if let topic = Topic(link: url) {
                        showingIntro = false
                        showingGuide = false
                        model.receive(.prompt(topic))
                    }
                }
                .onChange(of: delegate.route, initial: true) { _, event in
                    if let event {
                        showingIntro = false
                        showingGuide = false
                        model.receive(.notice(event.topic))
                        delegate.route = nil
                    }
                }
                .onChange(of: model.opening || model.readError ? nil : model.journal.records.count) { previous, count in
                    guard previous != nil, count != nil else { return }
                    Task { await reminders.update(model.journal, titlesOnly: true) }
                }
                .task { await model.finishOpening() }
                .task(id: model.opening || model.readError ? nil : phase) {
                    guard phase == .active, !model.opening, !model.readError else { return }
                    model.tick()
                    model.resumeEvent()
                    await reminders.update(model.journal)
                }
                .task(id: model.opening ? nil : phase) {
                    guard phase == .active, !model.opening else { return }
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

enum Brand: String {
    case ja = "JA", en = "EN"

    static var current: Brand? {
        switch Bundle.main.preferredLocalizations.first {
        case "ja": .ja
        case "en": .en
        default: nil
        }
    }
}

final class LaunchFrames: Sendable {
    actor Store {
        private let cache = NSCache<NSString, LaunchFrames>()

        func load() -> LaunchFrames? {
            if let frames = cache.object(forKey: "LaunchFrames") { return frames }
            guard let frames = LaunchFrames() else { return nil }
            cache.setObject(frames, forKey: "LaunchFrames")
            return frames
        }
    }

    static let store = Store()
    static let count = 30
    static let duration = 0.68
    private static let columns = 6
    private static let size = 384
    let sheet: CGImage

    init?() {
        guard let asset = NSDataAsset(name: "LaunchFrames"),
              let source = CGImageSourceCreateWithData(asset.data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              image.width == Self.columns * Self.size,
              image.height == Self.count / Self.columns * Self.size else { return nil }
        sheet = image
    }

    func frame(at index: Int, side: CGFloat) -> some View {
        Image(decorative: sheet, scale: 2)
            .resizable()
            .frame(width: side * CGFloat(Self.columns), height: side * CGFloat(Self.count / Self.columns))
            .offset(x: -side * CGFloat(index % Self.columns), y: -side * CGFloat(index / Self.columns))
            .frame(width: side, height: side, alignment: .topLeading)
            .clipped()
            .environment(\.layoutDirection, .leftToRight)
    }
}

private struct LaunchIntro: View {
    @Environment(\.scenePhase) private var phase
    @State private var artwork: LaunchFrames?
    @State private var index = 0
    let finish: () -> Void

    private var nameProgress: Double {
        let remaining = min(1, max(0, Double(11 - index) / 7))
        return 1 - remaining * remaining
    }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 2) {
                if let artwork {
                    artwork.frame(at: index, side: 168)
                        .shadow(color: .black.opacity(0.13), radius: 6, y: 6)
                }
                Group {
                    if let brand = Brand.current {
                        Image("Wordmark" + brand.rawValue)
                            .resizable().scaledToFit().frame(width: 228)
                    } else {
                        Text(verbatim: L("写真でひとこと")).font(.seedTitle2)
                            .multilineTextAlignment(.center).padding(.horizontal, LayoutScale.margin)
                    }
                }
                .offset(y: 11 * (1 - nameProgress))
                .opacity(nameProgress)
            }
            .offset(y: -20)
        }
        .accessibilityHidden(true)
        .onTapGesture(perform: finish)
        .compositingGroup()
        .opacity(min(1, Double(LaunchFrames.count - index - 1) / 9))
        .allowsHitTesting(index < LaunchFrames.count - 6)
        .task(id: phase) {
            guard phase == .active else { return }
            defer { finish() }
            let clock = ContinuousClock()
            let start = clock.now
            guard let frames = await LaunchFrames.store.load(), !Task.isCancelled else { return }
            artwork = frames
            let interval = LaunchFrames.duration / Double(LaunchFrames.count)
            do {
                for next in 1..<LaunchFrames.count {
                    try await clock.sleep(until: start + .seconds(Double(next) * interval))
                    guard clock.now < start + .seconds(Double(next + 1) * interval) else { continue }
                    index = next
                }
            } catch { return }
        }
    }
}

private struct TabEntry: ViewModifier {
    @Environment(Notebook.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var appeared = false
    let screen: Screen

    func body(content: Content) -> some View {
        let animate = !reduce && !voiceOver && contrast == .standard
        let active = appeared && model.tab == screen
        content
            .toolbarBackgroundVisibility(.hidden, for: .tabBar)
            .scrollEdgeEffectHidden(for: .bottom)
            .animation(animate && active ? .easeOut(duration: 0.16) : nil) {
                $0.opacity(animate && !active ? 0.70 : 1)
            }
            .background(Color.paper)
            .onAppear { appeared = true }
    }
}

private struct RootView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(Notebook.self) private var model

    private var windowControlInset: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .compact ? 32 : 0
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.opening && !model.readError {
                Color.paper.ignoresSafeArea().overlay { DelayedProgress() }
            } else if model.readError {
                ScrollView {
                    VStack(spacing: 24) {
                        Pin(.pinPhoneLock, size: 40)
                        Text(Problem.read.localizedDescription)
                            .font(.seedBody)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("error")
                        Button {
                            Task { await model.retryOpening() }
                        } label: {
                            PendingLabel(pending: model.opening) { Text(L("読み直す")) }
                        }
                        .disabled(model.opening)
                        .buttonStyle(ActionStyle(level: .main, pending: model.opening))
                    }
                    .padding(.horizontal, LayoutScale.margin)
                    .padding(.vertical, 24)
                    .frame(maxWidth: LayoutScale.column)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollBounceBehavior(.basedOnSize)
                .canvas()
            } else {
                TabView(selection: $model.tab) {
                    TodayView()
                        .modifier(TabEntry(screen: .today))
                        .tabItem { Label(L("お題"), image: model.tab == .today ? .pinPhoto : .pinPhotoIdle) }.tag(Screen.today)
                    WorldView()
                        .modifier(TabEntry(screen: .world))
                        .tabItem { Label(L("みんなの投稿"), image: model.tab == .world ? .pinTalk : .pinTalkIdle) }.tag(Screen.world)
                    HistoryView()
                        .modifier(TabEntry(screen: .history))
                        .tabItem { Label(L("お題一覧"), image: model.tab == .history ? .pinAlbum : .pinAlbumIdle) }.tag(Screen.history)
                }
                .tint(Color.secondaryInk)
                .padding(.top, windowControlInset)
                .id(model.resetID)
            }
        }
        .overlay(alignment: .bottom) {
            ConfirmationNotice(result: model.page == nil && model.preview == nil ? model.confirmation : nil)
                .padding(.bottom, 78)
        }
        .task(id: model.confirmation?.id) {
            guard let result = model.confirmation else { return }
            AccessibilityNotification.Announcement(result.text).post()
            do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
            guard model.confirmation?.id == result.id else { return }
            model.confirmation = nil
        }
        .sensoryFeedback(.pencilTouch, trigger: model.isWriting) { wasWriting, writing in
            !wasWriting && writing
        }
        .sensoryFeedback(.captionImpact, trigger: model.successCount)
        .sensoryFeedback(.laughImpact, trigger: model.reactionCount)
        .sheet(item: $model.page, onDismiss: model.resumeEvent) { page in
            switch page {
            case .share(let post): ShareSheet(post: post)
            case .settings: SettingsView()
            case .compose(let topic):
                Composer(topic: topic, draft: model.journal.drafts[topic.id])
                    .presentationSizing(.page)
            case .visibility(let id): VisibilitySheet(recordID: id)
            case .showcase: ShowcaseView()
            }
        }
        .fullScreenCover(item: $model.preview, onDismiss: model.resumeEvent) { preview in
            PhotoViewer(presentation: preview)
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
                            moderator: moderator, deferred: true)
        }
        #endif
        return Notebook(deferred: true)
    }
}
