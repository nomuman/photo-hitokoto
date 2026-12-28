import SwiftUI

extension Color {
    static let paper = adaptive(0xFDFCF9, 0x151514)
    static let ink = adaptive(0x21201D, 0xF6F4EE)
    static let softInk = adaptive(0x686761, 0xB8B6B1)
    static let accentInk = adaptive(0xB3321E, 0xFF9177)
    static let stamp = adaptive(0xDA381C, 0xFF866E)

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

struct Press: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.paper)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 9))
            .scaleEffect(!reduce && configuration.isPressed ? 0.985 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.40)
            .animation(reduce ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PageTitle: View {
    @Environment(Notebook.self) private var model
    @ScaledMetric(relativeTo: .title) private var mark: CGFloat = 9
    let title: String
    var brand = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(verbatim: title)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .tracking(-0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if brand {
                    Circle().fill(Color.stamp).frame(width: mark, height: mark)
                        .alignmentGuide(.lastTextBaseline) { $0.height }
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
            Button { model.page = .settings } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("設定"))
            .accessibilityIdentifier("settings")
            .padding(.trailing, -9)
        }
    }
}

struct TopicImage: View {
    let topic: Topic
    var radius: CGFloat = 3
    var body: some View {
        Group {
            if let source = topic.imageURL, let image = UIImage(contentsOfFile: source.path()) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(L("AI生成写真") + " · " + L(topic.picture.description))
            } else {
                Color.secondary.opacity(0.14).aspectRatio(4/3, contentMode: .fit)
                    .overlay { Text(L("写真を読み込めません")) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

struct DateLine: View {
    let topic: Topic
    let now: Date
    let select: (Topic) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var underline

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                date.fixedSize()
                Spacer(minLength: 8)
                times.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                date
                times
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var date: some View {
        Text(verbatim: topic.stamp).font(.subheadline.weight(.medium))
    }

    private var times: some View {
        HStack(spacing: 6) {
            ForEach(Slot.allCases) { slot in
                let other = topic.other(slot)
                let chosen = topic == other
                let ready = other.release <= now
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { select(other) }
                } label: {
                    HStack(spacing: 4) {
                        if !ready { Image(systemName: "lock").font(.caption) }
                        Text(other.choice)
                    }
                    .font(.subheadline.weight(chosen ? .bold : .regular))
                    .foregroundStyle(chosen ? Color.ink : Color.softInk)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .overlay(alignment: .bottom) {
                        if chosen {
                            Rectangle().fill(Color.stamp).frame(height: 2)
                                .matchedGeometryEffect(id: "selected", in: underline).padding(.bottom, 3)
                        }
                    }
                }
                .accessibilityLabel(other.stamp + " " + other.time)
                .accessibilityIdentifier("slot-\(slot.rawValue)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .buttonStyle(.plain)
                .disabled(!ready)
            }
        }
    }
}

struct CaptionPhoto: View {
    @Environment(Notebook.self) private var model
    let topic: Topic

    var body: some View {
        Button { model.page = .photo(topic) } label: {
            TopicImage(topic: topic)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("ダブルタップで拡大"))
        .accessibilityIdentifier("photo-\(topic.id)")
    }
}

struct ErrorNote: View {
    let text: String
    var body: some View {
        Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(Color.accentInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("error")
    }
}

struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var disabled = false
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(L("閉じる")) { dismiss() }.disabled(disabled)
        }
    }
}

extension View {
    func canvas() -> some View {
        foregroundStyle(Color.ink).background(Color.paper.ignoresSafeArea())
    }

    func columns() -> some View {
        padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 30)
            .frame(maxWidth: 610).frame(maxWidth: .infinity)
    }

    func pageScroll() -> some View {
        ScrollView { self.columns() }
            .scrollDismissesKeyboard(.interactively)
            .canvas()
    }
}
