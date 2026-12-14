import Foundation

/// How often a to-do comes back once done. Same names as Android.
enum RepeatRule: String, CaseIterable, Identifiable, Sendable {
    case none, daily, weekdays, weekly, monthly

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .none: "repeatNone"
        case .daily: "repeatDaily"
        case .weekdays: "repeatWeekdays"
        case .weekly: "repeatWeekly"
        case .monthly: "repeatMonthly"
        }
    }
}

/// Day-only to-dos remind at this hour.
let dayReminderHour = 9

extension ActionItem {
    /// When it's due; with `dueHasTime` false, only the day counts.
    var dueDate: Date? { ActionItem.parseDue(due)?.date }
    var dueHasTime: Bool { ActionItem.parseDue(due)?.hasTime ?? false }

    var remindAt: Date? {
        get { remindAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
        set { remindAtMs = newValue.map { Int($0.timeIntervalSince1970 * 1000) } }
    }

    var repeats: RepeatRule {
        get { RepeatRule(rawValue: repeatRule ?? "none") ?? .none }
        set { repeatRule = newValue == .none ? nil : newValue.rawValue }
    }

    /// Sets the due date, as "yyyy-MM-dd" or "yyyy-MM-ddTHH:mm" in local
    /// time, as Android writes it.
    mutating func setDue(_ date: Date?, hasTime: Bool) {
        guard let date else {
            due = nil
            return
        }
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        due = hasTime ? day + String(format: "T%02d:%02d", c.hour ?? 0, c.minute ?? 0) : day
    }

    /// Reads Android's due format, or a full ISO date from older data.
    static func parseDue(_ text: String?) -> (date: Date, hasTime: Bool)? {
        guard let text, !text.isEmpty else { return nil }
        let parts = text.split(separator: "T", maxSplits: 1)
        let day = parts[0].split(separator: "-").compactMap { Int($0) }
        guard day.count == 3 else { return nil }
        var c = DateComponents(year: day[0], month: day[1], day: day[2])
        var hasTime = false
        if parts.count == 2 {
            let time = parts[1].prefix(5).split(separator: ":").compactMap { Int($0) }
            if time.count == 2 {
                c.hour = time[0]
                c.minute = time[1]
                hasTime = true
            }
        }
        guard let date = Calendar.current.date(from: c) else { return nil }
        return (date, hasTime)
    }
}

/// Rules shared with Android's `lib/features/reminders/todos.dart`.
enum TodoRules {
    /// [from] moved on by one [rule] step, keeping the time of day.
    static func nextRepeat(_ from: Date, _ rule: RepeatRule) -> Date {
        let cal = Calendar.current
        switch rule {
        case .none: return from
        case .daily: return cal.date(byAdding: .day, value: 1, to: from)!
        case .weekly: return cal.date(byAdding: .day, value: 7, to: from)!
        case .monthly: return cal.date(byAdding: .month, value: 1, to: from)!
        case .weekdays:
            var next = cal.date(byAdding: .day, value: 1, to: from)!
            while cal.isDateInWeekend(next) { next = cal.date(byAdding: .day, value: 1, to: next)! }
            return next
        }
    }

    /// The next occurrence of a repeating [item], not done.
    static func advance(_ item: ActionItem) -> ActionItem {
        guard item.repeats != .none, let due = item.dueDate else { return item }
        let next = nextRepeat(due, item.repeats)
        var out = item
        out.done = false
        out.setDue(next, hasTime: item.dueHasTime)
        if let remind = item.remindAt { out.remindAt = remind.addingTimeInterval(next.timeIntervalSince(due)) }
        return out
    }

    /// The occurrence of a repeating [item] that's current on [now]'s day:
    /// past days roll on, and a weekday to-do set on a weekend moves to
    /// Monday.
    static func current(_ item: ActionItem, now: Date) -> ActionItem {
        guard item.repeats != .none, !item.done else { return item }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var current = item
        for _ in 0..<4000 {
            guard let due = current.dueDate else { break }
            let offDay = item.repeats == .weekdays && cal.isDateInWeekend(due)
            if cal.startOfDay(for: due) >= today, !offDay { break }
            current = advance(current)
        }
        return current
    }

    /// When [item] reminds, or nil for never. A picked time wins; with
    /// [auto], a timed to-do reminds [lead] before (or when due, if that's
    /// sooner) and a day-only one at 9 AM.
    static func reminderTime(_ item: ActionItem, lead: TimeInterval, auto: Bool, now: Date) -> Date? {
        if item.repeats != .none, !item.done {
            var current = current(item, now: now)
            var at: Date?
            for _ in 0..<400 {
                at = reminderOnce(current, lead: lead, auto: auto, now: now)
                guard let found = at, found <= now else { return at }
                current = advance(current)
            }
            return at
        }
        return reminderOnce(item, lead: lead, auto: auto, now: now)
    }

    private static func reminderOnce(_ item: ActionItem, lead: TimeInterval, auto: Bool, now: Date) -> Date? {
        if item.done || item.reminderOff { return nil }
        if let at = item.remindAt { return at }
        guard auto, let due = item.dueDate else { return nil }
        if item.dueHasTime {
            let early = due.addingTimeInterval(-lead)
            if early <= now, due > now { return due }
            return early
        }
        return Calendar.current.date(bySettingHour: dayReminderHour, minute: 0, second: 0, of: due)
    }

    /// The day a to-do sits on in the calendar: its due day, else its
    /// reminder's day.
    static func day(_ item: ActionItem, now: Date = Date()) -> Date? {
        let shown = current(item, now: now)
        guard let at = shown.dueDate ?? shown.remindAt else { return nil }
        return Calendar.current.startOfDay(for: at)
    }

    /// Whether [item] falls on [day] (a repeating one on any of its days).
    static func falls(_ item: ActionItem, on day: Date, now: Date) -> Bool {
        let cal = Calendar.current
        guard item.repeats != .none, !item.done else {
            return self.day(item, now: now).map { cal.isDate($0, inSameDayAs: day) } ?? false
        }
        var current = current(item, now: now)
        for _ in 0..<400 {
            guard let due = current.dueDate else { return false }
            if cal.isDate(due, inSameDayAs: day) { return true }
            if cal.startOfDay(for: due) > day { return false }
            current = advance(current)
        }
        return false
    }
}

/// A to-do typed in by hand (not from a recording), saved as Android's
/// `ManualTodo`: `{"id", "item", "createdAtMs"}`.
struct ManualTodo: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var item: ActionItem
    var createdAtMs: Int
}

/// Any to-do, from a recording's summary or typed in by hand.
struct TodoEntry: Identifiable, Hashable {
    enum Source: Hashable {
        case recording(id: String, index: Int)
        case manual(id: String)
    }

    var source: Source
    var item: ActionItem
    /// The recording it came from; nil for one typed in.
    var recordingName: String?

    var id: String {
        switch source {
        case .recording(let id, let index): "\(id)/\(index)"
        case .manual(let id): "manual/\(id)"
        }
    }
}
