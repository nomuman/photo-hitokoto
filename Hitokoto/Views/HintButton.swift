import SwiftUI

struct HintButton: View {
    let topic: Topic
    let onOpen: () -> Void
    @State private var deck = HintDeck()
    @Environment(\.dynamicTypeSize) private var type

    private var language: String { Bundle.main.preferredLocalizations.first ?? "en" }

    var body: some View {
        VStack(spacing: 0) {
            if let hint = deck.visible {
                HStack(alignment: type.isAccessibilitySize ? .top : .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Pin(.pinHint, size: 17)
                            Text(verbatim: hint.focus)
                        }
                        .font(.seedFootnoteBold)
                        .foregroundStyle(Color.tertiaryInk)
                        Text(verbatim: hint.question)
                            .font(.seedHeadline)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 14).padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("hint-question")
                    VStack(spacing: 0) {
                        Button { deck.close() } label: {
                            Pin(.pinClose, size: 14).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("ヒントを閉じる"))
                        .accessibilityIdentifier("hint-close")
                        Button { deck.advance() } label: {
                            ZStack {
                                if deck.waiting { ProgressView() } else { Pin(.pinRetry, size: 21) }
                            }.frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .disabled(deck.waiting)
                        .accessibilityLabel(L("次のヒント"))
                        .accessibilityIdentifier("hint-next")
                    }
                }
                .background(Color.tertiaryFill.opacity(0.19), in: RoundedRectangle(cornerRadius: 14))
            } else if deck.waiting {
                Button { deck.close() } label: {
                    HStack {
                        ProgressView()
                        Pin(.pinClose, size: 14).frame(width: 44, height: 44)
                    }
                }
                .accessibilityLabel(L("ヒントを閉じる"))
                .accessibilityIdentifier("hint-close")
            } else {
                Button {
                    onOpen()
                    deck.advance()
                } label: {
                    Pin(.pinHint, size: 23)
                        .frame(width: LayoutScale.control, height: LayoutScale.control)
                        .background(Color.tertiaryFill.opacity(0.22), in: Circle())
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("ヒント"))
                .accessibilityIdentifier("hint-open")
            }
        }
        .foregroundStyle(Color.ink)
        .onAppear {
            let file = "hint-\(topic.id)-\(language).json"
            deck.start(cards: HintScene.cards(for: topic.firstYearPicture),
                       historyURL: URL.cachesDirectory.appending(path: file))
        }
        .task(id: deck.next) {
            guard let plan = deck.next else { return }
            let photos = TopicPhotos.shared
            let photo = await photos.hintDescription(for: topic)
            let image = await photos.cached(topic)?.image.cgImage
            let result = await PhotoHint.make(photo: photo, image: image, plan: plan, language: language,
                                              previous: Set(deck.recent))
            guard !Task.isCancelled else { return }
            deck.prepare(result, for: plan)
        }
        .task(id: deck.waiting) {
            guard deck.waiting, let plan = deck.next else { return }
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            deck.prepare(plan.card, for: plan)
        }
        .onChange(of: deck.visible) { _, hint in
            if let hint { AccessibilityNotification.Announcement(hint.focus + " " + hint.question).post() }
        }
        .buttonStyle(.plain)
    }
}
