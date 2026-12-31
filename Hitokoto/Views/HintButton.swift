import SwiftUI

struct HintButton: View {
    let topic: Topic
    let onOpen: () -> Void
    @State private var remaining: [HintAngle] = []
    @State private var angle: HintAngle?
    @State private var hint: PhotoHint?
    @Environment(\.dynamicTypeSize) private var type

    private func advance() {
        if remaining.isEmpty { remaining = HintAngle.deck().reversed() }
        hint = nil
        angle = remaining.popLast()
    }

    var body: some View {
        Group {
            if let angle {
                HStack(alignment: type.isAccessibilitySize ? .top : .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Image(systemName: "lightbulb.fill").accessibilityHidden(true)
                            Text(verbatim: angle.title)
                            if hint?.generated == true { Text(L("AI")) }
                        }
                        .font(.seedFootnoteBold)
                        .foregroundStyle(Color.tertiaryInk)
                        if let hint {
                            Text(verbatim: hint.question)
                                .font(.seedHeadline)
                        } else {
                            ProgressView().accessibilityLabel(L("ヒントを考えています"))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 14).padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("hint-question")
                    VStack(spacing: 0) {
                        Button { self.angle = nil; hint = nil } label: {
                            Pin(.pinClose, size: 14).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("ヒントを閉じる"))
                        .accessibilityIdentifier("hint-close")
                        Button(action: advance) {
                            Pin(.pinRetry, size: 21).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .disabled(hint == nil)
                        .accessibilityLabel(L("次のヒント"))
                        .accessibilityIdentifier("hint-next")
                    }
                }
                .background(Color.tertiaryFill.opacity(0.19), in: RoundedRectangle(cornerRadius: 14))
                .task(id: hint == nil ? angle : nil) {
                    guard hint == nil else { return }
                    let photo = await TopicPhotos.shared.hintDescription(for: topic)
                    let result = await PhotoHint.make(photo: photo, angle: angle,
                                                      language: Bundle.main.preferredLocalizations.first ?? "en")
                    guard !Task.isCancelled, self.angle == angle, hint == nil else { return }
                    hint = result
                    AccessibilityNotification.Announcement(angle.title + " " + result.question).post()
                }
                .task(id: hint == nil ? angle : nil) {
                    guard hint == nil else { return }
                    do { try await Task.sleep(for: .seconds(8)) } catch { return }
                    guard !Task.isCancelled, self.angle == angle, hint == nil else { return }
                    hint = PhotoHint(question: angle.fallback, generated: false)
                    AccessibilityNotification.Announcement(angle.title + " " + angle.fallback).post()
                }
            } else {
                Button {
                    onOpen()
                    advance()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lightbulb.fill").foregroundStyle(Color.tertiaryInk)
                        Text(L("ヒント")).font(.seedSubheadlineBold)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .frame(minHeight: 38)
                    .background(Color.tertiaryFill.opacity(0.22), in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("hint-open")
            }
        }
        .foregroundStyle(Color.ink)
        .buttonStyle(.plain)
    }
}
