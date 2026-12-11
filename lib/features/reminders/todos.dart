import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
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

final allTodosProvider = Provider<List<TodoEntry>>(
  (ref) =>
      allTodos(ref.watch(recordingsProvider), ref.watch(manualTodosProvider)),
);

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
