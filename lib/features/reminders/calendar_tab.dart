import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/add_todo_sheet.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// To-dos laid out by day: a month grid with a dot on each day that has
/// some, and the chosen day's to-dos under it.
class CalendarTab extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends ConsumerState<CalendarTab> {
  late DateTime _selected;

  /// The first of the month shown.
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _selected = DateTime(now.year, now.month, now.day);
    _month = DateTime(now.year, now.month);
  }

  void _showMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  void _select(DateTime day) => setState(() {
    _selected = day;
    _month = DateTime(day.year, day.month);
  });

  Future<void> _add() async {
    final added = await showAddTodoSheet(context, day: _selected);
    if (added == null || !mounted) return;
    // Show the day the to-do landed on, in case the user changed it.
    final item = ref
        .read(allTodosProvider)
        .where((t) => t.ref == added)
        .firstOrNull
        ?.item;
    if (item == null) return;
    if (todoDay(item) case final day?) _select(day);
    // Say when the reminder will come, and make sure it can.
    final l = context.l10n;
    final toast = Toaster.of(context);
    try {
      final now = ref.read(clockProvider)();
      final settings = ref.read(settingsProvider);
      final at = reminderTime(
        item,
        lead: settings.reminderLead,
        auto: settings.autoReminders,
        now: now,
      );
      if (at == null || !at.isAfter(now)) {
        // Nothing will come: say why rather than staying quiet.
        if (item.due != null && settings.autoReminders) {
          unawaited(toast.show(l.reminderPassed, kind: ToastKind.info));
        } else if (!settings.autoReminders) {
          unawaited(toast.show(l.remindersOffNote, kind: ToastKind.info));
        }
        return;
      }
      if (!await ensureReminderWillArrive(context, ref)) return;
      unawaited(
        toast.show(l.reminderSet(whenLabel(l, at, withTime: true, now: now))),
      );
    } on Object catch (e) {
      debugPrint('Setting a reminder failed: $e');
      unawaited(toast.show(l.reminderFailed('$e'), kind: ToastKind.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final now = ref.watch(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final todos = ref.watch(allTodosProvider);

    final byDay = <DateTime, List<TodoEntry>>{};
    var undated = 0;
    // The grid shows up to a week either side of the month.
    final gridFrom = DateTime(_month.year, _month.month, -6);
    final gridTo = DateTime(_month.year, _month.month + 1, 7);
    for (final t in todos) {
      final day = todoDay(t.item);
      if (day == null) {
        if (!t.item.done) undated++;
      } else if (t.item.repeats && !t.item.done) {
        // Every day it comes round on, each shown at that day's time.
        final due = t.item.due!;
        for (final d in repeatDays(t.item, now, from: gridFrom, to: gridTo)) {
          final at = DateTime(d.year, d.month, d.day, due.hour, due.minute);
          final item = d == day ? t.item : t.item.copyWith(due: at);
          final entry = (ref: t.ref, item: item, recording: t.recording);
          byDay.putIfAbsent(d, () => []).add(entry);
        }
      } else {
        byDay.putIfAbsent(day, () => []).add(t);
      }
    }
    final dayTodos = [...?byDay[_selected]]
      ..sort((a, b) {
        if (a.item.done != b.item.done) return a.item.done ? 1 : -1;
        return (a.item.due ?? a.item.remindAt!).compareTo(
          b.item.due ?? b.item.remindAt!,
        );
      });

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.xl,
          Space.lg,
          navPillClearance + MediaQuery.paddingOf(context).bottom + Space.md,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l.tabCalendar, style: text.headlineMedium),
                ),
              ),
              CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: l.addTodo,
                background: tokens.brand,
                foreground: Colors.white,
                onPressed: () => unawaited(_add()),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          GlassSurface(
            tint: tokens.surfaceCard.withValues(alpha: 0.85),
            padding: const EdgeInsets.all(Space.sm),
            child: _MonthGrid(
              month: _month,
              selected: _selected,
              today: today,
              byDay: byDay,
              onSelect: _select,
              onMonth: _showMonth,
            ),
          ),
          const SizedBox(height: Space.lg),
          Semantics(
            header: true,
            child: Text(
              _selected == today
                  ? l.dueToday
                  : formatDate(l, DateFormat.MMMMEEEEd, _selected),
              style: text.titleSmall,
            ),
          ),
          const SizedBox(height: Space.sm),
          if (dayTodos.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Text(
                l.calendarEmptyDay,
                style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
              ),
            )
          else
            GlassSurface(
              tint: tokens.surfaceCard.withValues(alpha: 0.85),
              padding: const EdgeInsets.all(Space.xs),
              child: Column(
                children: [
                  for (final t in dayTodos)
                    TodoTile(
                      key: ValueKey(t.ref.key),
                      todo: t.ref,
                      item: t.item,
                      source: switch (t.recording) {
                        final r? => l.fromRecording(r.name),
                        null => l.addedByYou,
                      },
                      onOpen: switch (t.recording) {
                        final r? => () => context.push('/recording/${r.id}'),
                        null => null,
                      },
                    ),
                ],
              ),
            ),
          if (undated > 0) ...[
            const SizedBox(height: Space.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionChip(
                avatar: Icon(Icons.checklist_rounded, color: tokens.brand),
                label: Text(l.calendarNoDate(undated)),
                onPressed: () => context.push('/todos'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const new({
    required this.month,
    required this.selected,
    required this.today,
    required this.byDay,
    required this.onSelect,
    required this.onMonth,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final Map<DateTime, List<TodoEntry>> byDay;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onMonth;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final material = MaterialLocalizations.of(context);
    final firstDow = material.firstDayOfWeekIndex; // 0 = Sunday
    // Urdu's narrow weekday names are Latin letters in CLDR; its short
    // ones are words that still fit a column.
    final weekdayPattern = l.localeName.startsWith('ur') ? 'EEE' : 'EEEEE';

    // Days before the 1st that fill the first week.
    final lead = (month.weekday % 7 - firstDow + 7) % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final weeks = ((lead + daysInMonth) / 7).ceil();

    // Day [n] of the month; 0 and below are last month's, past the end
    // next month's.
    Widget cell(int n) => _DayCell(
      day: DateTime(month.year, month.month, n),
      inMonth: n >= 1 && n <= daysInMonth,
      selected: selected,
      today: today,
      todos: byDay,
      onSelect: onSelect,
    );

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: l.previousMonth,
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => onMonth(-1),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  formatDate(l, DateFormat.yMMMM, month),
                  textAlign: TextAlign.center,
                  style: text.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: l.nextMonth,
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => onMonth(1),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    child: Text(
                      // 1 Jan 2023 was a Sunday, index 0.
                      formatDate(
                        l,
                        (locale) => DateFormat(weekdayPattern, locale),
                        DateTime(2023, 1, 1 + (firstDow + i) % 7),
                      ),
                      textAlign: TextAlign.center,
                      style: text.labelSmall?.copyWith(color: tokens.inkMuted),
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (var w = 0; w < weeks; w++)
          Row(
            children: [
              for (var d = 0; d < 7; d++)
                Expanded(child: cell(1 - lead + w * 7 + d)),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const new({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.today,
    required this.todos,
    required this.onSelect,
  });

  final DateTime day;
  final bool inMonth;
  final DateTime selected;
  final DateTime today;
  final Map<DateTime, List<TodoEntry>> todos;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final isSelected = day == selected;
    final isToday = day == today;
    final entries = todos[day] ?? const <TodoEntry>[];
    final open = entries.where((t) => !t.item.done).length;

    // Red when something open is overdue, brand for open, grey when all
    // are done; the count is also in the cell's label.
    final dot = entries.isEmpty
        ? null
        : open == 0
        ? tokens.inkMuted
        : day.isBefore(today)
        ? tokens.recordDot
        : tokens.brand;

    final fg = isSelected
        ? Colors.white
        : inMonth
        ? tokens.ink
        : tokens.inkMuted.withValues(alpha: 0.6);

    return Semantics(
      button: true,
      selected: isSelected,
      label: l.calendarDay(
        formatDate(l, DateFormat.MMMMEEEEd, day),
        entries.length,
      ),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelect(day),
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? tokens.brand : null,
                  border: isToday && !isSelected
                      ? Border.all(color: tokens.brand, width: 1.5)
                      : null,
                ),
                child: Text(
                  '${day.day}',
                  style: text.bodyMedium?.copyWith(
                    color: fg,
                    fontWeight: isToday || isSelected ? FontWeight.w700 : null,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dot ?? Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
