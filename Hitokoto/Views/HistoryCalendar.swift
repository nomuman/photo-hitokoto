import SwiftUI

struct HistoryCalendar: View {
    @Environment(Notebook.self) private var model
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: Date?
    @Environment(\.dynamicTypeSize) private var type
    @State private var wide = false

    var body: some View {
        let month = HistoryMonth(journal: model.journal, selection: selection, now: model.current,
                                 timeZone: timeZone, locale: locale)
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 36))
                          : AnyLayout(VStackLayout(spacing: 0))
        layout {
            VStack(spacing: 0) {
                header(month).contentTransition(.opacity)
                grid(month)
                    .id(month.days.first)
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                if !wide { Divider().frame(height: 1).padding(.top, 16) }
                LazyVStack(alignment: .leading, spacing: 0) {
                    entries(month)
                }
                .id(month.selected)
                .transition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: month.selected)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 740 && !type.isAccessibilitySize } action: { wide = $0 }
    }

    private func header(_ month: HistoryMonth) -> some View {
        let count = month.records.count
        let title = Text(month.selected, format: Date.FormatStyle(locale: locale, calendar: month.calendar, timeZone: timeZone)
            .year().month(.wide))
            .font(.seedTitle2).accessibilityAddTraits(.isHeader)
        let total = Text(verbatim: count == 1 ? L("1日書いた") : L("%ld日書いた", count))
            .font(.seedFootnote).foregroundStyle(Color.softInk)
            .accessibilityIdentifier("calendar-total")
        let arrows = HStack(spacing: 0) {
            arrow(month.previous, in: month, symbol: .pinBack, label: L("前の月"))
            arrow(month.next, in: month, symbol: .pinForward, label: L("次の月"))
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title.fixedSize()
                total.fixedSize()
                Spacer(minLength: 0)
                arrows
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    total
                }
                Spacer(minLength: 0)
                arrows
            }
        }
        .padding(.vertical, 6)
    }

    private func arrow(_ target: Date?, in month: HistoryMonth, symbol: ImageResource, label: String) -> some View {
        Button {
            selection = target == month.available?.upperBound ? nil : target
        } label: {
            Pin(symbol, size: 18, directional: true)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: LayoutScale.control, height: LayoutScale.control)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: label))
        .disabled(target == nil)
        .opacity(target == nil ? 0.3 : 1)
    }

    private func grid(_ month: HistoryMonth) -> some View {
        let calendar = month.calendar
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(verbatim: weekdays[(index + calendar.firstWeekday - 1) % 7])
                    .font(.seedCaption).foregroundStyle(Color.softInk)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
            ForEach(0..<month.leadingSpaces, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(month.days, id: \.self) { date in
                let topic = month.records[date]?.first?.topic
                let enabled = month.available?.contains(date) == true
                let selected = date == month.selected
                let number = calendar.component(.day, from: date)
                Button {
                    selection = date == month.available?.upperBound ? nil : date
                } label: {
                    CalendarTile(number: number, topic: topic, selected: selected, enabled: enabled)
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .accessibilityLabel(Text(date, format: Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
                    .year().month(.wide).day().weekday(.wide)))
                .accessibilityValue(Text(verbatim: dayDescription(topic, enabled: enabled)))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("calendar-day-\(number)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, -3)
    }

    private func dayDescription(_ topic: Topic?, enabled: Bool) -> String {
        guard enabled else { return "" }
        guard let topic else { return L("まだ書いていません") }
        return L("書いた日") + " · " + topic.photoDescription
    }

    @ViewBuilder private func entries(_ month: HistoryMonth) -> some View {
        let records = month.records[month.selected] ?? []
        let title = Text(verbatim: DateText.date(month.selected, includeYear: false))
            .font(.seedTitle3)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("calendar-selection")
        let subtitle = Text(L("この日のお題")).font(.seedFootnote).foregroundStyle(Color.softInk)
        Group {
            if records.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { title.fixedSize(); subtitle.fixedSize() }
                    VStack(alignment: .leading, spacing: 4) { title; subtitle }
                }
            } else {
                title
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 4)
        if records.isEmpty {
            let prompts = month.prompts
            if prompts.isEmpty {
                Text(verbatim: Problem.future.localizedDescription)
                    .font(.seedBody).foregroundStyle(Color.softInk).padding(.vertical, 12)
            }
            ForEach(prompts) { topic in
                CalendarLink(topic: topic, record: nil)
            }
        } else {
            ForEach(records) { record in
                CalendarLink(topic: record.topic, record: record)
            }
        }
    }
}

private struct CalendarTile: View {
    let number: Int
    let topic: Topic?
    let selected: Bool
    let enabled: Bool
    @State private var photo: TopicPhoto?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let written = topic != nil
        let image = photo?.picture.id == topic?.id ? photo?.image : topic.flatMap { TopicPhotos.shared.prepared($0, .tile)?.image }
        let ink = written ? Color.paper : enabled ? Color.ink : Color.softInk.opacity(0.65)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .background(written ? Color.secondaryInk : enabled ? Color.surface : Color.clear)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                } else if written {
                    Pin(.pinPencil, size: 15)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .offset(y: -9)
                }
            }
            .overlay(alignment: written ? .bottom : .center) {
                Text(number, format: .number)
                    .font(written ? .seedFootnoteBold : .seedSubheadline)
                    .foregroundStyle(image == nil ? ink : Color.white)
                    .shadow(color: image == nil ? .clear : .black.opacity(0.8), radius: 1)
                    .padding(.bottom, written ? 2 : 0)
            }
            .clipShape(shape)
            .padding(3)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 13).strokeBorder(Color.secondaryRule, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
            .task(id: "\(topic?.id ?? "")-\(selected)") {
                guard image == nil else { return }
                photo = nil
                guard let topic else { return }
                let result: TopicPhoto?
                if selected {
                    result = try? await TopicPhotos.shared.photo(for: topic, size: .tile)
                } else {
                    result = await TopicPhotos.shared.cached(topic, size: .tile)
                }
                if !Task.isCancelled { photo = result }
            }
    }
}
