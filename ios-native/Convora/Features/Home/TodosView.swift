import SwiftUI

/// Every to-do, from recordings and typed in, grouped as on Android:
/// overdue, today, upcoming, no date, and done.
struct TodosView: View {
    @Environment(TodoStore.self) private var todos
    @Environment(RecordingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var showDone = false

    var body: some View {
        NavigationStack {
            let groups = Self.groups(todos.entries())
            List {
                ForEach(groups.open, id: \.key) { group in
                    Section(tr(group.key)) {
                        ForEach(group.entries) { TodoRow(entry: $0) }
                    }
                }
                if !groups.done.isEmpty {
                    Section {
                        DisclosureGroup(tr("todosDone", ["count": groups.done.count]), isExpanded: $showDone) {
                            ForEach(groups.done) { TodoRow(entry: $0) }
                        }
                    }
                }
            }
            .overlay {
                if groups.open.isEmpty, groups.done.isEmpty {
                    ContentUnavailableView(tr("todosTitle"), systemImage: "checklist", description: Text(tr("todosEmpty")))
                }
            }
            .navigationTitle(tr("todosTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("close")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(tr("addTodo"), systemImage: "plus") { adding = true }
                }
            }
            .sheet(isPresented: $adding) {
                AddTodoSheet().environment(\.layoutDirection, Localizer.shared.layoutDirection)
            }
            .task { await askForNotificationsIfDated(groups.open.flatMap(\.entries)) }
        }
    }

    private func askForNotificationsIfDated(_ open: [TodoEntry]) async {
        if open.contains(where: { $0.item.dueDate != nil || $0.item.remindAt != nil }) {
            await todos.requestPermission()
            todos.sync()
        }
    }

    /// The open to-dos by when they're due, and the done ones.
    static func groups(_ entries: [TodoEntry], now: Date = Date()) -> (open: [(key: String, entries: [TodoEntry])], done: [TodoEntry]) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var overdue: [TodoEntry] = [], todayList: [TodoEntry] = [], upcoming: [TodoEntry] = [], undated: [TodoEntry] = []
        for e in entries where !e.item.done {
            guard let day = TodoRules.day(e.item, now: now) else { undated.append(e); continue }
            if day < today { overdue.append(e) }
            else if day == today { todayList.append(e) }
            else { upcoming.append(e) }
        }
        let byDate: (TodoEntry, TodoEntry) -> Bool = {
            ($0.item.dueDate ?? $0.item.remindAt ?? .distantFuture) < ($1.item.dueDate ?? $1.item.remindAt ?? .distantFuture)
        }
        let open: [(key: String, entries: [TodoEntry])] = [
            ("todosOverdue", overdue.sorted(by: byDate)),
            ("todosToday", todayList.sorted(by: byDate)),
            ("todosUpcoming", upcoming.sorted(by: byDate)),
            ("todosNoDate", undated),
        ].filter { !$0.1.isEmpty }
        return (open, entries.filter(\.item.done))
    }
}

/// One to-do: tick it off, see when it's due and reminds, and change that.
struct TodoRow: View {
    let entry: TodoEntry
    @Environment(TodoStore.self) private var todos
    @Environment(AppSettings.self) private var settings
    @State private var pickingReminder = false

    var body: some View {
        let item = entry.item
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button {
                withAnimation { todos.toggle(entry) }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(Brand.brand)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr(item.done ? "markNotDone" : "markDone"))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.text)
                    .strikethrough(item.done)
                    .foregroundStyle(item.done ? Brand.inkMuted : Brand.ink)
                FlowLayout(spacing: 6) {
                    if let due = item.dueDate {
                        chip(Self.dueText(due, hasTime: item.dueHasTime), icon: "calendar", late: due < Date() && !item.done)
                    }
                    if item.repeats != .none {
                        chip(tr(item.repeats.titleKey), icon: "repeat")
                    }
                    if let at = TodoRules.reminderTime(item, lead: TimeInterval(settings.reminderLeadMinutes * 60), auto: settings.autoReminders, now: Date()), at > Date() {
                        chip(Self.dueText(at, hasTime: true), icon: "bell")
                    }
                }
                if let name = entry.recordingName {
                    Text(tr("fromRecording", ["name": name]))
                        .font(.caption)
                        .foregroundStyle(Brand.inkMuted)
                }
            }
        }
        .swipeActions {
            Button(tr("deleteAction"), systemImage: "trash", role: .destructive) { todos.delete(entry) }
        }
        .contextMenu {
            Button(tr(item.remindAt == nil ? "setReminder" : "changeReminder"), systemImage: "bell") { pickingReminder = true }
            if item.remindAt != nil || TodoRules.reminderTime(item, lead: 0, auto: settings.autoReminders, now: Date()) != nil {
                Button(tr("removeReminder"), systemImage: "bell.slash") { todos.setReminder(entry, at: nil) }
            }
            if item.dueDate != nil {
                Menu(tr("repeatAction"), systemImage: "repeat") {
                    ForEach(RepeatRule.allCases) { rule in
                        Button(tr(rule.titleKey)) { todos.setRepeat(entry, rule) }
                    }
                }
            }
            Button(tr("deleteTodo"), systemImage: "trash", role: .destructive) { todos.delete(entry) }
        }
        .sheet(isPresented: $pickingReminder) {
            ReminderPicker(initial: item.remindAt ?? item.dueDate ?? Date().addingTimeInterval(3600)) { date in
                todos.setReminder(entry, at: date)
                Task { await todos.requestPermission() }
            }
            .environment(\.layoutDirection, Localizer.shared.layoutDirection)
        }
    }

    private func chip(_ text: String, icon: String, late: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
        }
            .font(.caption)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(late ? Brand.recordDot : Brand.brand)
            .background((late ? Brand.recordDot : Brand.brand).opacity(0.12), in: .capsule)
    }

    /// "Today", "Tomorrow" or the date, with the time when it has one.
    static func dueText(_ date: Date, hasTime: Bool) -> String {
        let cal = Calendar.current
        let day = cal.isDateInToday(date) ? tr("dueToday")
            : cal.isDateInTomorrow(date) ? tr("dueTomorrow")
            : date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(Localizer.shared.locale))
        guard hasTime else { return day }
        let comma = Localizer.shared.isRightToLeft ? "،" : ","
        return "\(day)\(comma) \(date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Localizer.shared.locale)))"
    }
}

/// Picks when to be reminded.
struct ReminderPicker: View {
    @State var date: Date
    var onSet: (Date) -> Void
    @Environment(\.dismiss) private var dismiss

    init(initial: Date, onSet: @escaping (Date) -> Void) {
        _date = State(initialValue: max(initial, Date().addingTimeInterval(60)))
        self.onSet = onSet
    }

    var body: some View {
        NavigationStack {
            DatePicker(tr("setReminder"), selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle(tr("setReminder"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(tr("cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("save")) {
                            onSet(date)
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A to-do typed in by hand: what, when, and whether it repeats.
struct AddTodoSheet: View {
    var day: Date?
    @Environment(TodoStore.self) private var todos
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var hasTime = false
    @State private var date = Date()
    @State private var repeats = RepeatRule.none
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField(tr("todoHint"), text: $text, axis: .vertical)
                    .focused($focused)
                Section {
                    DatePicker(selection: $date, displayedComponents: hasTime ? [.date, .hourAndMinute] : [.date]) {
                        Image(systemName: "calendar").foregroundStyle(Brand.brand)
                    }
                    Toggle(isOn: $hasTime) { Label(tr("addTime"), systemImage: "clock") }
                    Picker(selection: $repeats) {
                        ForEach(RepeatRule.allCases) { Text(tr($0.titleKey)).tag($0) }
                    } label: {
                        Label(tr("repeatAction"), systemImage: "repeat")
                    }
                }
            }
            .navigationTitle(tr("addTodo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("save")) {
                        todos.add(text: text, due: date, hasTime: hasTime, repeats: repeats)
                        Task { await todos.requestPermission() }
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                focused = true
                if let day {
                    date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
