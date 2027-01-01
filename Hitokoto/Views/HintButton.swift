import SwiftUI

struct HintButton: View {
    let topic: Topic
    let onOpen: () -> Void
    @State private var deck = HintDeck()
    @Environment(\.dynamicTypeSize) private var type

    private func advance() {
        deck.advance(cards: HintScene.cards(for: topic.firstYearPicture))
        if let hint = deck.visible {
            AccessibilityNotification.Announcement(hint.focus + " " + hint.question).post()
        }
    }

    var body: some View {
        Group {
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
                        Button(action: advance) {
                            Pin(.pinRetry, size: 21).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("次のヒント"))
                        .accessibilityIdentifier("hint-next")
                    }
                }
                .background(Color.tertiaryFill.opacity(0.19), in: RoundedRectangle(cornerRadius: 14))
                .task(id: deck.next) {
                    guard let plan = deck.next else { return }
                    let photos = TopicPhotos.shared
                    let photo = await photos.hintDescription(for: topic)
                    let result = await PhotoHint.make(
                        photo: photo, image: photos.prepared(topic)?.image.cgImage, plan: plan,
                        language: Bundle.main.preferredLocalizations.first ?? "en",
                        previous: deck.previous
                    )
                    guard !Task.isCancelled else { return }
                    deck.prepare(result, for: plan)
                }
            } else {
                Button {
                    onOpen()
                    advance()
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
        .buttonStyle(.plain)
    }
}
