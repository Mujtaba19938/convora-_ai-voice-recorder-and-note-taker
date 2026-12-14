import Foundation
import WidgetKit
import Observation
import UserNotifications

/// Every to-do, from recordings and typed in, and the reminders for them.
@Observable
final class TodoStore {
    private(set) var manual: [ManualTodo] = []

    private let store: RecordingStore
    private let settings: AppSettings
    private let notifier: Notifier
    private var file: URL { store.folder.appending(path: "manual_todos.json") }

    init(store: RecordingStore, settings: AppSettings, notifier: Notifier) {
        self.store = store
        self.settings = settings
        self.notifier = notifier
        if let data = try? Data(contentsOf: file) {
            manual = (try? JSONDecoder().decode([ManualTodo].self, from: data)) ?? []
        }
    }

    /// All to-dos; repeating ones as their current occurrence.
    func entries(now: Date = Date()) -> [TodoEntry] {
        var out: [TodoEntry] = []
        for r in store.sorted {
            for (i, item) in (r.summary?.actionItems ?? []).enumerated() {
                out.append(TodoEntry(source: .recording(id: r.id, index: i), item: TodoRules.current(item, now: now), recordingName: r.displayName))
            }
        }
        for m in manual {
            out.append(TodoEntry(source: .manual(id: m.id), item: TodoRules.current(m.item, now: now), recordingName: nil))
        }
        return out
    }

    var openCount: Int { entries().filter { !$0.item.done }.count }

    /// Asks to show notifications (once; iOS remembers the answer), then
    /// sets the reminders.
    func requestPermission() async {
        _ = await notifier.requestPermission()
        sync()
    }

    @discardableResult
    func add(text: String, due: Date?, hasTime: Bool, repeats: RepeatRule) -> ManualTodo {
        var item = ActionItem(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        item.setDue(due, hasTime: hasTime)
        if due != nil { item.repeats = repeats }
        let todo = ManualTodo(id: UUID().uuidString, item: item, createdAtMs: Int(Date().timeIntervalSince1970 * 1000))
        manual.append(todo)
        saved()
        return todo
    }

    /// Ticks [entry] off; a repeating one moves on to its next occurrence
    /// instead. Ticking a done one opens it again.
    func toggle(_ entry: TodoEntry) {
        change(entry) { item in
            if !item.done, item.repeats != .none {
                item = TodoRules.advance(TodoRules.current(item, now: Date()))
            } else {
                item.done.toggle()
            }
        }
    }

    func delete(_ entry: TodoEntry) {
        switch entry.source {
        case .manual(let id):
            manual.removeAll { $0.id == id }
            saved()
        case .recording(let id, let index):
            store.update(id) { r in
                guard let items = r.summary?.actionItems, items.indices.contains(index) else { return }
                r.summary?.actionItems.remove(at: index)
            }
            sync()
        }
    }

    /// Reminds at [date], or turns the reminder off (nil).
    func setReminder(_ entry: TodoEntry, at date: Date?) {
        change(entry) { item in
            item.remindAt = date
            item.reminderOff = date == nil
        }
    }

    func setRepeat(_ entry: TodoEntry, _ rule: RepeatRule) {
        change(entry) { $0.repeats = rule }
    }

    func setDue(_ entry: TodoEntry, _ date: Date?, hasTime: Bool) {
        change(entry) { $0.setDue(date, hasTime: hasTime) }
    }

    private func change(_ entry: TodoEntry, _ edit: (inout ActionItem) -> Void) {
        switch entry.source {
        case .manual(let id):
            guard let i = manual.firstIndex(where: { $0.id == id }) else { return }
            edit(&manual[i].item)
            saved()
        case .recording(let id, let index):
            store.update(id) { r in
                guard let items = r.summary?.actionItems, items.indices.contains(index) else { return }
                edit(&r.summary!.actionItems[index])
            }
            sync()
        }
    }

    private func saved() {
        if let data = try? JSONEncoder().encode(manual) {
            try? data.write(to: file, options: .atomic)
        }
        sync()
    }

    /// Makes the phone's waiting notifications match the to-dos.
    func sync(now: Date = Date()) {
        let planned = Self.plan(
            entries(now: now),
            now: now,
            lead: TimeInterval(settings.reminderLeadMinutes * 60),
            auto: settings.autoReminders,
            morning: settings.morningSummary ? settings.morningSummaryMinutes : nil
        )
        notifier.replaceAll(with: planned)
        // The home-screen widget shows the open to-dos too.
        if SharedFolder.write(Self.widgetSnapshot(entries(now: now))) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// What the widget shows: the open to-dos, dated ones soonest first.
    static func widgetSnapshot(_ entries: [TodoEntry]) -> WidgetSnapshot {
        let open = entries.filter { !$0.item.done }.sorted { a, b in
            switch (a.item.dueDate, b.item.dueDate) {
            case let (x?, y?): x < y
            case (_?, nil): true
            default: false
            }
        }
        return WidgetSnapshot(
            openTodos: open.count,
            next: open.prefix(3).map(\.item.text),
            recordLabel: tr("tabRecord"),
            todosTitle: tr("todosTitle"),
            countText: tr("todosOpenCount", ["count": open.count]),
            emptyText: tr("todosEmpty").components(separatedBy: "\n").first ?? "",
            rightToLeft: Localizer.shared.isRightToLeft
        )
    }

    /// A notification to show at a time.
    struct Planned: Equatable {
        var id: String
        var at: Date
        var title: String
        var body: String
    }

    /// iOS keeps at most 64 waiting notifications per app.
    static let limit = 60

    /// The reminders for [entries] after [now], soonest first, and a
    /// morning summary on each of the next 7 days with something on.
    static func plan(_ entries: [TodoEntry], now: Date, lead: TimeInterval, auto: Bool, morning: Int?) -> [Planned] {
        var out: [Planned] = []
        for e in entries {
            guard let at = TodoRules.reminderTime(e.item, lead: lead, auto: auto, now: now), at > now else { continue }
            let when = e.item.dueDate.map { $0.formatted(date: .abbreviated, time: e.item.dueHasTime ? .shortened : .omitted) }
            let source = e.recordingName.map { tr("reminderFrom", ["name": $0]) }
            out.append(Planned(
                id: "todo~\(e.id)",
                at: at,
                title: e.item.text,
                body: [when, source].compactMap { $0 }.joined(separator: " · ")
            ))
        }
        if let minutes = morning {
            let cal = Calendar.current
            for d in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: d, to: cal.startOfDay(for: now)),
                      let at = cal.date(byAdding: .minute, value: minutes, to: day), at > now else { continue }
                let onDay = entries.filter { !$0.item.done && TodoRules.falls($0.item, on: day, now: now) }
                guard !onDay.isEmpty else { continue }
                let sorted = onDay.sorted {
                    let a = $0.item.dueHasTime ? $0.item.dueDate! : day.addingTimeInterval(86_400)
                    let b = $1.item.dueHasTime ? $1.item.dueDate! : day.addingTimeInterval(86_400)
                    return a < b
                }
                var lines = sorted.prefix(6).map { e in
                    e.item.dueHasTime
                        ? "\(e.item.dueDate!.formatted(date: .omitted, time: .shortened))  \(e.item.text)"
                        : e.item.text
                }
                if sorted.count > 6 { lines.append(tr("morningMore", ["count": sorted.count - 6])) }
                out.append(Planned(
                    id: "morning~\(Int(day.timeIntervalSince1970))",
                    at: at,
                    title: tr("morningTitle", ["count": onDay.count]),
                    body: lines.joined(separator: "\n")
                ))
            }
        }
        return Array(out.sorted { $0.at < $1.at }.prefix(limit))
    }
}

/// Shows notifications at set times. Swapped for a fake in tests.
protocol Notifier {
    func requestPermission() async -> Bool
    func replaceAll(with planned: [TodoStore.Planned])
}

/// Shows nothing: the demo's to-dos never notify.
struct SilentNotifier: Notifier {
    func requestPermission() async -> Bool { false }
    func replaceAll(with planned: [TodoStore.Planned]) {}
}

/// The phone's notification centre.
struct SystemNotifier: Notifier {
    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func replaceAll(with planned: [TodoStore.Planned]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for p in planned {
            let content = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.at)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger))
        }
    }
}
