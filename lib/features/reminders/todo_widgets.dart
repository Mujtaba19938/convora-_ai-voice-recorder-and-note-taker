import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Where a to-do falls on the to-dos screen.
enum TodoGroup { overdue, today, upcoming, noDate, done }

TodoGroup todoGroup(ActionItem item, DateTime now) {
  if (item.done) return TodoGroup.done;
  final at = item.remindAt ?? item.due;
  if (at == null) return TodoGroup.noDate;
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  if (day.isBefore(today)) return TodoGroup.overdue;
  if (day == today) return TodoGroup.today;
  return TodoGroup.upcoming;
}

/// One to-do: a checkbox, its text, its due day and reminder, and a bell.
class TodoTile extends ConsumerWidget {
  const new({
    required this.todo,
    required this.item,
    super.key,
    this.source,
    this.onOpen,
  });

  final TodoRef todo;
  final ActionItem item;

  /// Where it came from, shown under the text: "From …" or "Added by you".
  final String? source;

  /// Opens the recording, when the tile is tappable. A hand-added to-do
  /// offers to delete itself instead.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final now = ref.watch(clockProvider)();
    final settings = ref.watch(settingsProvider);
    final actions = ref.read(todoActionsProvider);
    final muted = text.bodySmall?.copyWith(color: tokens.inkMuted);
    final remindAt = reminderTime(
      item,
      lead: settings.reminderLead,
      auto: settings.autoReminders,
    );
    final reminderAhead = remindAt != null && remindAt.isAfter(now);
    final manual = switch (todo) {
      final ManualTodoRef m => m,
      RecordingTodo() => null,
    };
    final onTap =
        onOpen ??
        (manual == null
            ? null
            : () => unawaited(_manualActions(context, ref, manual)));

    return InkWell(
      onTap: onTap,
      onLongPress: manual == null
          ? null
          : () => unawaited(_manualActions(context, ref, manual)),
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: item.done,
              semanticLabel: item.done ? l.markNotDone : l.markDone,
              onChanged: (v) =>
                  actions.update(todo, (a) => a.copyWith(done: v ?? false)),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: Space.sm + 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.text,
                      style: text.bodyMedium?.copyWith(
                        decoration: item.done
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.done ? tokens.inkMuted : null,
                      ),
                    ),
                    if (source != null) Text(source!, style: muted),
                    if (!item.done && (item.due != null || reminderAhead))
                      Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: Wrap(
                          spacing: Space.xs,
                          runSpacing: Space.xs,
                          children: [
                            if (item.due != null)
                              _Chip(
                                icon: Icons.event_outlined,
                                label: whenLabel(
                                  l,
                                  item.due!,
                                  withTime: item.dueHasTime,
                                  now: now,
                                ),
                                late:
                                    todoGroup(
                                      item.copyWith(clearReminder: true),
                                      now,
                                    ) ==
                                    TodoGroup.overdue,
                              ),
                            if (reminderAhead)
                              _Chip(
                                icon: Icons.notifications_active_outlined,
                                label: l.reminderAt(
                                  whenLabel(
                                    l,
                                    remindAt,
                                    withTime: true,
                                    now: now,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (!item.done)
              IconButton(
                tooltip: reminderAhead ? l.changeReminder : l.setReminder,
                icon: Icon(
                  reminderAhead
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded,
                  color: reminderAhead ? tokens.brand : tokens.inkMuted,
                ),
                onPressed: () =>
                    unawaited(editReminder(context, ref, todo, item)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The menu for a hand-added to-do: delete it, with undo.
Future<void> _manualActions(
  BuildContext context,
  WidgetRef ref,
  ManualTodoRef todo,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final actions = ref.read(todoActionsProvider);
  final delete = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListTile(
        leading: const Icon(Icons.delete_outline_rounded),
        title: Text(l.deleteTodo),
        onTap: () => Navigator.pop(sheet, true),
      ),
    ),
  );
  if (delete != true) return;
  final gone = actions.remove(todo);
  if (gone == null) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(l.todoDeleted),
      action: SnackBarAction(
        label: l.undo,
        onPressed: () => actions.restore(gone),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const new({required this.icon, required this.label, this.late = false});

  final IconData icon;
  final String label;
  final bool late;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final color = late ? tokens.recordDot : tokens.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sets, changes or removes the reminder for [todo], automatic or picked.
Future<void> editReminder(
  BuildContext context,
  WidgetRef ref,
  TodoRef todo,
  ActionItem item,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final actions = ref.read(todoActionsProvider);
  final now = ref.read(clockProvider)();
  final settings = ref.read(settingsProvider);

  final current = reminderTime(
    item,
    lead: settings.reminderLead,
    auto: settings.autoReminders,
  );
  if (current != null && current.isAfter(now)) {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_calendar_outlined),
              title: Text(l.changeReminder),
              onTap: () => Navigator.pop(sheet, false),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_off_outlined),
              title: Text(l.removeReminder),
              onTap: () => Navigator.pop(sheet, true),
            ),
          ],
        ),
      ),
    );
    if (remove == null || !context.mounted) return;
    if (remove) {
      actions.update(
        todo,
        (a) => a.copyWith(clearReminder: true, reminderOff: true),
      );
      return;
    }
  }

  // Start from the reminder, the due time, or tomorrow at 9.
  final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9);
  var initial = (current != null && current.isAfter(now))
      ? current
      : item.due == null
      ? tomorrow9
      : item.dueHasTime
      ? item.due!
      : DateTime(item.due!.year, item.due!.month, item.due!.day, 9);
  if (!initial.isAfter(now)) initial = tomorrow9;

  final day = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: DateTime(now.year + 5),
  );
  if (day == null || !context.mounted) return;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null || !context.mounted) return;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (!at.isAfter(ref.read(clockProvider)())) {
    messenger.showSnackBar(SnackBar(content: Text(l.reminderInPast)));
    return;
  }

  // This is the one-time ask too; the reminder keeper won't ask again.
  ref.read(settingsProvider.notifier).markRemindersAsked();
  final allowed = await ref.read(reminderSchedulerProvider).requestPermission();
  if (!context.mounted) return;
  if (!allowed) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(l.remindersBlocked),
        action: SnackBarAction(
          label: l.openSettings,
          onPressed: () => unawaited(
            ref.read(backgroundPermissionsProvider).openAppSettings(),
          ),
        ),
      ),
    );
    return;
  }
  actions.update(todo, (a) => a.copyWith(remindAt: at));
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        l.reminderSet(
          whenLabel(l, at, withTime: true, now: ref.read(clockProvider)()),
        ),
      ),
    ),
  );
}
