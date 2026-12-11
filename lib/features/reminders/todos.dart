import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Which to-do: an action item of a recording, or one the user typed in.
@immutable
sealed class TodoRef {
  const new();

  /// A stable key for widgets and notification ids.
  String get key;
}

/// Action item [index] of recording [recordingId].
final class RecordingTodo extends TodoRef {
  const new(this.recordingId, this.index);

  final String recordingId;
  final int index;

  @override
  String get key => '$recordingId#$index';

  @override
  bool operator ==(Object other) =>
      other is RecordingTodo &&
      other.recordingId == recordingId &&
      other.index == index;

  @override
  int get hashCode => Object.hash(recordingId, index);
}

/// The hand-added to-do [id].
final class ManualTodoRef extends TodoRef {
  const new(this.id);

  final String id;

  @override
  String get key => 'm:$id';

  @override
  bool operator ==(Object other) => other is ManualTodoRef && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// One to-do with where it came from; `recording` is null when the user
/// added it by hand.
typedef TodoEntry = ({TodoRef ref, ActionItem item, Recording? recording});

/// Every to-do: the recordings' action items, newest recording first, then
/// the hand-added ones, newest first.
List<TodoEntry> allTodos(
  List<Recording> recordings, [
  List<ManualTodo> manual = const [],
]) => [
  for (final r in recordings)
    for (final (i, item)
        in (r.summary?.actionItems ?? const <ActionItem>[]).indexed)
      (ref: RecordingTodo(r.id, i), item: item, recording: r),
  for (final t in manual)
    (ref: ManualTodoRef(t.id), item: t.item, recording: null),
];

/// Every to-do, a repeating one at its current occurrence (see
/// [currentOccurrence]).
final allTodosProvider = Provider<List<TodoEntry>>((ref) {
  final now = ref.read(clockProvider)();
  return [
    for (final t in allTodos(
      ref.watch(recordingsProvider),
      ref.watch(manualTodosProvider),
    ))
      (
        ref: t.ref,
        item: currentOccurrence(t.item, now),
        recording: t.recording,
      ),
  ];
});

/// The next time [from] comes round for [repeat], at the same time of day.
/// Every weekday skips Saturday and Sunday; every month keeps the day,
/// or the month's last day when it's shorter.
DateTime nextRepeat(DateTime from, Repeat repeat) {
  DateTime days(int n) =>
      DateTime(from.year, from.month, from.day + n, from.hour, from.minute);
  switch (repeat) {
    case Repeat.none:
      return from;
    case Repeat.daily:
      return days(1);
    case Repeat.weekly:
      return days(7);
    case Repeat.weekdays:
      var next = days(1);
      while (next.weekday > DateTime.friday) {
        next = DateTime(
          next.year,
          next.month,
          next.day + 1,
          next.hour,
          next.minute,
        );
      }
      return next;
    case Repeat.monthly:
      final last = DateTime(from.year, from.month + 2, 0).day;
      return DateTime(
        from.year,
        from.month + 1,
        from.day > last ? last : from.day,
        from.hour,
        from.minute,
      );
  }
}

/// [item] moved on to its next occurrence: due, and a picked reminder with
/// it, one repeat later. Unchanged when it doesn't repeat.
ActionItem advanceRepeat(ActionItem item) {
  final due = item.due;
  if (!item.repeats || due == null) return item;
  final next = nextRepeat(due, item.repeat);
  final remindAt = item.remindAt;
  return item.copyWith(
    done: false,
    due: next,
    remindAt: remindAt?.add(next.difference(due)),
  );
}

/// The occurrence of a repeating [item] that's current on [now]'s day:
/// days already gone roll on, so yesterday's standup shows as today's.
/// A weekday to-do first set on a weekend moves to Monday.
ActionItem currentOccurrence(ActionItem item, DateTime now) {
  if (!item.repeats || item.done) return item;
  final today = DateTime(now.year, now.month, now.day);
  var current = item;
  for (var i = 0; i < 4000; i++) {
    final due = current.due!;
    final day = DateTime(due.year, due.month, due.day);
    final offDay =
        item.repeat == Repeat.weekdays && due.weekday > DateTime.friday;
    if (!day.isBefore(today) && !offDay) break;
    current = advanceRepeat(current);
  }
  return current;
}

/// The days in [from]..[to] (inclusive, whole days) a repeating [item]
/// falls on, starting from its current occurrence on [now].
Iterable<DateTime> repeatDays(
  ActionItem item,
  DateTime now, {
  required DateTime from,
  required DateTime to,
}) sync* {
  if (!item.repeats || item.done) return;
  var current = currentOccurrence(item, now);
  for (var i = 0; i < 400; i++) {
    final due = current.due!;
    final day = DateTime(due.year, due.month, due.day);
    if (day.isAfter(to)) return;
    if (!day.isBefore(from)) yield day;
    current = advanceRepeat(current);
  }
}

/// How many to-dos are still open; the Home button's badge.
final openTodoCountProvider = Provider<int>(
  (ref) => ref.watch(allTodosProvider).where((t) => !t.item.done).length,
);

/// The hour a to-do with a day but no time reminds the user.
const dayReminderHour = 9;

/// When [item] reminds the user, or null for never.
///
/// A time the user picked wins. Otherwise, when [auto] is on, a timed to-do
/// reminds [lead] before it's due and a day-only one at 9 AM that day.
/// Done to-dos and ones whose reminder was turned off never remind.
///
/// Given [now], a timed to-do due sooner than [lead] reminds when it's due
/// instead of not at all, e.g. a meeting added five minutes before.
DateTime? reminderTime(
  ActionItem item, {
  required Duration lead,
  required bool auto,
  DateTime? now,
}) {
  if (now != null && item.repeats && !item.done) {
    // The first occurrence whose reminder is still ahead.
    var current = currentOccurrence(item, now);
    DateTime? at;
    for (var i = 0; i < 400; i++) {
      at = _reminderTimeOnce(current, lead: lead, auto: auto, now: now);
      if (at == null || at.isAfter(now)) return at;
      current = advanceRepeat(current);
    }
    return at;
  }
  return _reminderTimeOnce(item, lead: lead, auto: auto, now: now);
}

/// The next [count] reminders [item] asks for after [now], each with the
/// occurrence it's for: one at most, unless it repeats.
List<({DateTime at, ActionItem occurrence})> upcomingReminders(
  ActionItem item, {
  required Duration lead,
  required bool auto,
  required DateTime now,
  int count = 1,
}) {
  if (!item.repeats || item.done) {
    final at = reminderTime(item, lead: lead, auto: auto, now: now);
    return [if (at != null && at.isAfter(now)) (at: at, occurrence: item)];
  }
  final out = <({DateTime at, ActionItem occurrence})>[];
  var current = currentOccurrence(item, now);
  for (var i = 0; i < 400 && out.length < count; i++) {
    final at = _reminderTimeOnce(current, lead: lead, auto: auto, now: now);
    if (at == null) break;
    if (at.isAfter(now)) out.add((at: at, occurrence: current));
    current = advanceRepeat(current);
  }
  return out;
}

DateTime? _reminderTimeOnce(
  ActionItem item, {
  required Duration lead,
  required bool auto,
  DateTime? now,
}) {
  if (item.done || item.reminderOff) return null;
  if (item.remindAt case final at?) return at;
  final due = item.due;
  if (!auto || due == null) return null;
  if (item.dueHasTime) {
    final early = due.subtract(lead);
    if (now != null && !early.isAfter(now) && due.isAfter(now)) return due;
    return early;
  }
  return DateTime(due.year, due.month, due.day, dayReminderHour);
}

/// The day a to-do belongs to on the calendar: its due day, else the day
/// of a reminder the user picked. Null for undated to-dos.
DateTime? todoDay(ActionItem item) {
  final at = item.due ?? item.remindAt;
  return at == null ? null : DateTime(at.year, at.month, at.day);
}

/// Changes to-dos wherever they live.
class TodoActions {
  const new(this._ref);

  final Ref _ref;

  void update(TodoRef todo, ActionItem Function(ActionItem item) change) {
    switch (todo) {
      case RecordingTodo(:final recordingId, :final index):
        _ref
            .read(recordingsProvider.notifier)
            .updateTask(recordingId, index, change);
      case ManualTodoRef(:final id):
        _ref.read(manualTodosProvider.notifier).update(id, change);
    }
  }

  /// Ticks [todo] done, or for a repeating one moves it on to the next
  /// occurrence after [shown] (the one the user ticked); returns that
  /// next occurrence, or null when it doesn't repeat.
  ActionItem? complete(TodoRef todo, ActionItem shown) {
    if (!shown.repeats) {
      update(todo, (a) => a.copyWith(done: true));
      return null;
    }
    // From the occurrence ticked, or the current one if that's later.
    final current = _ref
        .read(allTodosProvider)
        .where((t) => t.ref == todo)
        .firstOrNull
        ?.item;
    final currentDue = current?.due;
    final from = currentDue != null && currentDue.isAfter(shown.due!)
        ? current!
        : shown;
    final next = advanceRepeat(from);
    update(todo, (a) => a.copyWith(due: next.due, remindAt: next.remindAt));
    return next;
  }

  /// Adds a to-do by hand and returns where it is.
  ManualTodoRef add(ActionItem item) =>
      ManualTodoRef(_ref.read(manualTodosProvider.notifier).add(item));

  /// Deletes a hand-added to-do; returns it, for undo.
  ManualTodo? remove(ManualTodoRef todo) {
    final repo = _ref.read(manualTodosProvider.notifier);
    final gone = _ref
        .read(manualTodosProvider)
        .where((t) => t.id == todo.id)
        .firstOrNull;
    repo.remove(todo.id);
    return gone;
  }

  /// Puts back a to-do deleted with [remove].
  void restore(ManualTodo todo) =>
      _ref.read(manualTodosProvider.notifier).restore(todo);
}

final todoActionsProvider = Provider<TodoActions>(TodoActions.new);

/// "Today", "Tomorrow" or "Fri 12 Dec", with ", 3:00 PM" when [withTime].
String whenLabel(
  AppLocalizations l,
  DateTime at, {
  required bool withTime,
  required DateTime now,
}) {
  final days = DateTime.utc(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final dayText = switch (days) {
    0 => l.dueToday,
    1 => l.dueTomorrow,
    _ => formatDate(l, DateFormat.MMMEd, at),
  };
  if (!withTime) return dayText;
  return l.dayAndTime(dayText, formatDate(l, DateFormat.jm, at));
}

/// [at] in [pattern] for the app language, falling back to en_US.
String formatDate(
  AppLocalizations l,
  DateFormat Function(String locale) pattern,
  DateTime at,
) {
  try {
    return pattern(l.localeName).format(at);
  } on Object {
    // Locale data not loaded yet: only en_US is built into intl.
    return pattern('en_US').format(at);
  }
}
