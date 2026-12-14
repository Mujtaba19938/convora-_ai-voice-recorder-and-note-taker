import SwiftUI

/// The Calendar tab, as on Android: a month with a dot on days that have
/// to-dos, and the picked day's to-dos below.
struct CalendarView: View {
    @Environment(TodoStore.self) private var todos
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var adding = false
    @State private var showUndated = false

    private let cal = Calendar.current

    var body: some View {
        NavigationStack {
            let entries = todos.entries()
            List {
                Section {
                    MonthGrid(month: $month, selected: $selected) { day in
                        entries.contains { !$0.item.done && TodoRules.falls($0.item, on: day, now: Date()) }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                let onDay = entries.filter { TodoRules.falls($0.item, on: selected, now: Date()) }
                Section(header: Text(dayTitle(selected))) {
                    if onDay.isEmpty {
                        Text(tr("calendarEmptyDay")).foregroundStyle(Brand.inkMuted)
                    }
                    ForEach(onDay) { TodoRow(entry: $0) }
                }
                let undated = entries.filter { !$0.item.done && TodoRules.day($0.item) == nil }
                if !undated.isEmpty {
                    Section {
                        DisclosureGroup(tr("calendarNoDate", ["count": undated.count]), isExpanded: $showUndated) {
                            ForEach(undated) { TodoRow(entry: $0) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.homeGradient.ignoresSafeArea())
            .navigationTitle(tr("tabCalendar"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(tr("addTodo"), systemImage: "plus") { adding = true }
                }
            }
            .sheet(isPresented: $adding) {
                AddTodoSheet(day: selected).environment(\.layoutDirection, Localizer.shared.layoutDirection)
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        cal.isDateInToday(day)
            ? tr("todosToday")
            : day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(Localizer.shared.locale))
    }
}

/// A month of days, Monday or Sunday first as the phone's region has it.
struct MonthGrid: View {
    @Binding var month: Date
    @Binding var selected: Date
    var hasTodos: (Date) -> Bool

    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(tr("back"), systemImage: "chevron.left") { move(-1) }
                    .labelStyle(.iconOnly)
                Spacer()
                Text(month.formatted(Date.FormatStyle().month(.wide).year().locale(Localizer.shared.locale)))
                    .font(.outfit(17, .medium, relativeTo: .headline))
                Spacer()
                Button(tr("continueAction"), systemImage: "chevron.right") { move(1) }
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Brand.ink)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                // Indices as ids: the letters repeat (T, S) and so do the
                // empty cells before the 1st.
                ForEach(weekdaySymbols.indices, id: \.self) { i in
                    Text(weekdaySymbols[i]).font(.caption).foregroundStyle(Brand.inkMuted)
                }
                ForEach(days.indices, id: \.self) { i in
                    if let day = days[i] {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .environment(\.layoutDirection, Localizer.shared.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        let isToday = cal.isDateInToday(day)
        return Button {
            selected = day
        } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: day))")
                    .font(.outfit(16, isToday ? .semibold : .regular, relativeTo: .body))
                    .foregroundStyle(isSelected ? .white : (isToday ? Brand.brand : Brand.ink))
                    .frame(width: 34, height: 34)
                    .background(isSelected ? Brand.brand : .clear, in: .circle)
                Circle()
                    .fill(hasTodos(day) ? Brand.brand : .clear)
                    .frame(width: 5, height: 5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func move(_ months: Int) {
        if let next = cal.date(byAdding: .month, value: months, to: month) { month = next }
    }

    private var weekdaySymbols: [String] {
        var symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        symbols = Array(symbols[first...] + symbols[..<first])
        return symbols
    }

    /// The month's days, with blanks before the first so it starts on its
    /// weekday.
    private var days: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let firstWeekday = cal.component(.weekday, from: month)
        let blanks = (firstWeekday - cal.firstWeekday + 7) % 7
        return Array(repeating: nil, count: blanks) + range.map { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }
}
