import AVFAudio
import SwiftUI

struct OnboardingView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var type
    @State private var page = 0
    @State private var example = 0
    @AccessibilityFocusState private var readingExample: Bool
    @State private var music = GuideMusic()
    @State private var musicEnabled: Bool?
    private var wantsMusic: Bool { musicEnabled ?? !voiceOver }
    @State private var header: CGFloat = 56
    @State private var footer: CGFloat = 112
    let finish: () -> Void

    private let night = Color(red: 0.065, green: 0.064, blue: 0.06)
    private let gold = Color(red: 1, green: 0.77, blue: 0.08)

    var body: some View {
        GeometryReader { area in
            let short = type.isAccessibilitySize && area.size.height < 500 && area.size.width > area.size.height
            ZStack {
                TabView(selection: $page) {
                    ForEach(0..<5) { index in
                        slide(index, insets: area.safeAreaInsets, short: short).tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                VStack(spacing: 0) {
                    toolbar(short: short)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { header = $0 }
                    Spacer(minLength: 0)
                    controls(short: short)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footer = $0 }
                }
                .padding(.horizontal, 20)
                .foregroundStyle(.white)
                .padding(area.safeAreaInsets)
            }
            .ignoresSafeArea()
        }
        .background(night.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task(id: phase == .active && wantsMusic) {
            guard phase == .active, wantsMusic else {
                await music.pause()
                return
            }
            let remaining = await music.play(automatic: musicEnabled == nil)
            do {
                try await Task.sleep(for: .seconds(remaining))
                try Task.checkCancellation()
                musicEnabled = false
            } catch { return }
        }
        .onChange(of: voiceOver) { _, enabled in
            if enabled { musicEnabled = false }
        }
        .onDisappear { Task { await music.pause() } }
    }

    private func toolbar(short: Bool) -> some View {
        HStack {
            Button {
                musicEnabled = !wantsMusic
            } label: {
                Pin(wantsMusic ? .pinSound : .pinMuted, size: 24)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.12), in: Circle())
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(wantsMusic ? L("BGMを止める") : L("BGMを流す"))
            .accessibilityIdentifier("guide-music")
            Spacer()
            if short && page == 3 {
                nextExample(short: true)
                Spacer()
            }
            if page < 4 {
                Button(action: finish) {
                    Text(L("スキップ"))
                        .font(.seedSubheadlineBold)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .layoutPriority(1)
                .accessibilityIdentifier("guide-skip")
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 6)
    }

    private func controls(short: Bool) -> some View {
        let layout = short ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
        return layout {
            HStack(spacing: 9) {
                ForEach(0..<5) { index in
                    Circle().fill(Color.white.opacity(index == page ? 1 : 0.36))
                        .frame(width: 6, height: 6)
                        .scaleEffect(index == page ? 1.45 : 1)
                }
            }
            .accessibilityHidden(true)
            Button {
                if page == 4 {
                    finish()
                } else {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.36)) { page += 1 }
                }
            } label: {
                Group {
                    if page == 4 {
                        Text(L("今日のお題を見る"))
                    } else {
                        Pin(.pinForward, size: 20, directional: true)
                    }
                }
                .font(.seedHeadline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, short ? 6 : 14)
                .frame(maxWidth: 480, minHeight: 54)
                .foregroundStyle(night)
                .background(
                    page == 4 ? gold : .white,
                    in: RoundedRectangle(cornerRadius: type.isAccessibilitySize ? 26 : 500, style: .circular)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(page == 4 ? L("今日のお題を見る") : L("次へ"))
            .accessibilityValue(Text(verbatim: L("%ld / 5ページ", page + 1)))
            .accessibilityIdentifier("guide-next-\(page + 1)")
        }
        .padding(.top, short ? 4 : 14).padding(.bottom, short ? 6 : 16)
    }

    private func slide(_ index: Int, insets: EdgeInsets, short: Bool) -> some View {
        GeometryReader { area in
            let top = insets.top + header
            let bottom = insets.bottom + footer
            let available = max(0, area.size.height - top - bottom)
            let column = max(0, area.size.width - insets.leading - insets.trailing)
            let compact = available < 540
            let pinned = index == 3 && (short || (type.isAccessibilitySize && available >= 300))
            ZStack {
                if index == 0 || index == 4 {
                    Image(decorative: index == 0 ? "GuideDawn" : "GuideSunset")
                        .resizable().scaledToFill()
                        .frame(width: area.size.width, height: area.size.height).clipped()
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: .black.opacity(0.45), location: 0),
                                .init(color: .clear, location: 0.36),
                                .init(color: .clear, location: 0.54),
                                .init(color: .black.opacity(0.86), location: 0.90)
                            ], startPoint: .top, endPoint: .bottom)
                        }
                    if type.isAccessibilitySize || available < 300 { Color.black.opacity(0.52) }
                }
                let content = ScrollView {
                    VStack(spacing: 0) {
                        switch index {
                        case 0:
                            if let brand = Brand.current {
                                Image("Wordmark" + brand.rawValue)
                                    .resizable().scaledToFit()
                                    .frame(maxWidth: 316)
                                    .padding(.horizontal, 50)
                                    .accessibilityLabel(L("写真でひとこと"))
                                    .accessibilityAddTraits(.isHeader)
                            } else {
                                title(L("写真でひとこと"))
                            }
                            Spacer(minLength: 60)
                            title(L("休みの日に限って、\n朝5時に目が覚める。"))
                        case 1:
                            schedule(height: available, width: column)
                            Spacer(minLength: 18)
                            title(L("架空の場面にひとこと"))
                                .accessibilityLabel(L("写真はすべて架空の場面です。自由にひとこと添えてください。"))
                        case 2, 3:
                            dogPhoto(width: column, height: available)
                            Spacer(minLength: 20)
                            if index == 2 {
                                title(L("部長、降りる駅です。"))
                                detail(L("自分だけに保存"))
                                    .accessibilityLabel(L("公開せずに保存できます。"))
                            } else {
                                answers(pinned: pinned)
                            }
                            Spacer(minLength: 4)
                        default:
                            Spacer(minLength: type.isAccessibilitySize ? 0 : 60)
                            title(L("定時で帰ったら、\nまだ明るかった。"))
                        }
                    }
                    .padding(.top, compact ? 10 : 26)
                    .padding(.bottom, compact ? 14 : 26)
                    .frame(maxWidth: .infinity, minHeight: pinned ? nil : available)
                    .multilineTextAlignment(.center)
                }
                .scrollBounceBehavior(.basedOnSize)
                VStack(spacing: 0) {
                    if pinned {
                        ScrollViewReader { proxy in
                            content
                                .onChange(of: example, initial: true) { previous, current in
                                    let animate = !reduceMotion && previous != current
                                    withAnimation(animate ? .easeOut(duration: 0.2) : nil) {
                                        proxy.scrollTo("guide-answer", anchor: .top)
                                    }
                                }
                            if !short { nextExample().padding(.horizontal, 18) }
                        }
                        .id(short)
                    } else {
                        content
                    }
                }
                .padding(.top, top).padding(.bottom, bottom)
                .padding(.leading, insets.leading).padding(.trailing, insets.trailing)
                .foregroundStyle(.white)
                .accessibilityHidden(index != page)
            }
        }
    }

    private func schedule(height: CGFloat, width: CGFloat) -> some View {
        let side = min(560, width)
        return Image("GuideTimes")
            .resizable().scaledToFill()
            .frame(width: side, height: min(side * 1.25, max(220, height * 0.64)))
            .clipped()
            .overlay {
                LinearGradient(colors: [.black.opacity(0.44), .clear, .clear], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .top) {
                HStack(spacing: 0) {
                    ForEach(Slot.allCases) { slot in
                        Text(verbatim: slot.time)
                            .font(.system(size: min(46, side * 0.104), weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 20)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            }
            .accessibilityHidden(true)
            .overlay(alignment: .bottom) {
                Text(verbatim: L("日本時間"))
                    .font(.seedFootnoteBold)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                    .accessibilityLabel(L("日本時間の朝9時と夕方6時"))
                    .accessibilityHint(L("お題は1日2回"))
            }
    }

    private func dogPhoto(width: CGFloat, height: CGFloat) -> some View {
        Image("GuideDog").resizable().scaledToFill()
            .frame(width: min(560, width), height: min(430, width * 0.85, max(176, height * 0.55)))
            .clipped()
            .accessibilityLabel(L("電車の座席で仕事かばんの隣に座る柴犬"))
    }

    private var captions: [String] {
        [L("人手不足にもほどがある。"), L("散歩って言ったよね？"), L("うちの犬、定期持ってた。")]
    }

    private func answers(pinned: Bool) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: pinned ? .top : .center) {
                ForEach(captions.indices, id: \.self) { index in
                    title(captions[index]).hidden().accessibilityHidden(true)
                }
                title(captions[example])
                    .accessibilityIdentifier("guide-caption")
                    .accessibilityFocused($readingExample)
                    .contentTransition(.opacity)
            }
            .id("guide-answer")
            if !pinned { nextExample() }
            detail(L("公開すると、同じお題に答えた人の投稿が読めます。"))
        }
    }

    private func nextExample(short: Bool = false) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                example = (example + 1) % captions.count
            }
            if voiceOver { readingExample = true }
        } label: {
            ViewThatFits(in: .horizontal) {
                Label(L("ほかの答えを見る"), image: .pinRetry).fixedSize()
                Label(L("次の作例"), image: .pinRetry).fixedSize()
                if short {
                    Text(L("ほかの答えを見る")).fixedSize()
                    Label { Text(L("次の作例")) } icon: { Pin(.pinRetry, size: 28) }
                        .labelStyle(.iconOnly)
                        .frame(width: 52, height: 52)
                } else {
                    Text(L("ほかの答えを見る")).fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.seedSubheadlineBold)
            .multilineTextAlignment(.center)
            .frame(minHeight: 44)
            .foregroundStyle(gold)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("guide-example")
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.custom(LineSeed.bold.rawValue, size: 25, relativeTo: .title2))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.seedSubheadline)
            .foregroundStyle(.white.opacity(0.82))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 26)
            .padding(.top, 10)
            .frame(maxWidth: 490)
    }
}

private actor GuideMusic {
    private var player: AVAudioPlayer?

    func play(automatic: Bool) -> TimeInterval {
        let session = AVAudioSession.sharedInstance()
        if automatic && session.secondaryAudioShouldBeSilencedHint { return 0 }
        do {
            try session.setCategory(.ambient)
            if player == nil, let audio = NSDataAsset(name: "GuideMusic") {
                player = try AVAudioPlayer(data: audio.data)
                player?.volume = 0.65
            }
            guard let player, !Task.isCancelled, player.play() else { return 0 }
            return max(0, player.duration - player.currentTime)
        } catch { return 0 }
    }

    func pause() {
        player?.pause()
    }
}
