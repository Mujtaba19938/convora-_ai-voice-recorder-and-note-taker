import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Fakes' clock: Tue 8 Dec 2026, 21:40.
final now = DateTime(2026, 12, 8, 21, 40);

Recording recordingWith(String id, List<ActionItem> items, {String? name}) =>
    Recording(
      id: id,
      name: name ?? 'Recording $id',
      duration: const Duration(minutes: 1),
      createdAt: now,
      transcript: 'text',
      summary: AiSummary(title: 'T $id', overview: 'O', actionItems: items),
      aiStatus: AiStatus.done,
    );

/// "Meeting with Ali" tomorrow at 7 PM.
final meeting = ActionItem(
  text: 'Meeting with Ali',
  due: DateTime(2026, 12, 9, 19),
  dueHasTime: true,
);

/// "Buy groceries" on Mon 14 Dec, no time.
final groceries = ActionItem(
  text: 'Buy groceries',
  due: DateTime(2026, 12, 14),
);

void main() {
  group('reminderTime', () {
    const half = Duration(minutes: 30);

    test('a timed to-do reminds the lead time before it', () {
      expect(
        reminderTime(meeting, lead: half, auto: true),
        DateTime(2026, 12, 9, 18, 30),
      );
      expect(
        reminderTime(meeting, lead: const Duration(minutes: 15), auto: true),
        DateTime(2026, 12, 9, 18, 45),
      );
      expect(
        reminderTime(meeting, lead: const Duration(hours: 1), auto: true),
        DateTime(2026, 12, 9, 18),
      );
    });

    test('a meeting sooner than the lead reminds at its own time', () {
      // 21:40 now; the meeting is at 21:45, inside the 30-minute lead.
      final soon = ActionItem(
        text: 'Call',
        due: DateTime(2026, 12, 8, 21, 45),
        dueHasTime: true,
      );
      expect(
        reminderTime(soon, lead: half, auto: true, now: now),
        DateTime(2026, 12, 8, 21, 45),
      );
      // Without a clock it keeps the plain lead time.
      expect(
        reminderTime(soon, lead: half, auto: true),
        DateTime(2026, 12, 8, 21, 15),
      );
      // One that has already started keeps its past time, which is dropped.
      final started = ActionItem(
        text: 'Call',
        due: DateTime(2026, 12, 8, 21, 30),
        dueHasTime: true,
      );
      expect(
        reminderTime(started, lead: half, auto: true, now: now),
        DateTime(2026, 12, 8, 21),
      );
      // Far enough away, the lead time stands.
      expect(
        reminderTime(meeting, lead: half, auto: true, now: now),
        DateTime(2026, 12, 9, 18, 30),
      );
      // Day-only and picked times don't move.
      expect(
        reminderTime(groceries, lead: half, auto: true, now: now),
        DateTime(2026, 12, 14, 9),
      );
      final picked = soon.copyWith(remindAt: DateTime(2026, 12, 8, 21, 42));
      expect(
        reminderTime(picked, lead: half, auto: true, now: now),
        DateTime(2026, 12, 8, 21, 42),
      );
    });

    test('a day-only to-do reminds at 9 AM that day', () {
      expect(
        reminderTime(groceries, lead: half, auto: true),
        DateTime(2026, 12, 14, 9),
      );
    });

    test('undated, done and switched-off to-dos never remind', () {
      expect(
        reminderTime(const ActionItem(text: 'a'), lead: half, auto: true),
        isNull,
      );
      expect(
        reminderTime(meeting.copyWith(done: true), lead: half, auto: true),
        isNull,
      );
      expect(
        reminderTime(
          meeting.copyWith(reminderOff: true),
          lead: half,
          auto: true,
        ),
        isNull,
      );
    });

    test('a picked time wins, and is all that is left with auto off', () {
      final picked = meeting.copyWith(remindAt: DateTime(2026, 12, 9, 12));
      expect(
        reminderTime(picked, lead: half, auto: true),
        DateTime(2026, 12, 9, 12),
      );
      expect(
        reminderTime(picked, lead: half, auto: false),
        DateTime(2026, 12, 9, 12),
      );
      expect(reminderTime(meeting, lead: half, auto: false), isNull);
    });

    test('picking a time turns a switched-off reminder back on', () {
      final off = meeting.copyWith(reminderOff: true);
      expect(off.copyWith(remindAt: DateTime(2026, 12, 9)).reminderOff, false);
      expect(off.copyWith(done: true).reminderOff, true);
    });

    test('reminderOff survives JSON', () {
      final off = meeting.copyWith(reminderOff: true);
      expect(ActionItem.fromJson(off.toJson()), off);
      expect(meeting.toJson().containsKey('reminderOff'), isFalse);
    });

    test('todoDay is the due day, else the picked reminder day', () {
      expect(todoDay(meeting), DateTime(2026, 12, 9));
      expect(
        todoDay(ActionItem(text: 'a', remindAt: DateTime(2026, 12, 20, 8))),
        DateTime(2026, 12, 20),
      );
      expect(todoDay(const ActionItem(text: 'a')), isNull);
    });
  });

  group('automatic reminders', () {
    late Fakes fakes;
    late ProviderContainer container;

    Future<void> settle() async {
      await pumpEventQueue();
      await container.read(reminderKeeperProvider.notifier).flush();
      await pumpEventQueue();
    }

    Future<void> start(List<Recording> recordings) async {
      fakes.store.saved = recordings;
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.listen(reminderKeeperProvider, (_, _) {});
      await container.read(recordingsProvider.notifier).ready;
      await settle();
    }

    Reminder only() => fakes.reminders.scheduled.values.single;

    setUp(() => fakes = Fakes());

    test('a meeting in 5 minutes still gets its reminder', () async {
      await start([
        recordingWith('r1', [
          ActionItem(
            text: 'Quick sync',
            due: DateTime(2026, 12, 8, 21, 45),
            dueHasTime: true,
          ),
          ActionItem(
            text: 'Started already',
            due: DateTime(2026, 12, 8, 21, 30),
            dueHasTime: true,
          ),
        ]),
      ]);
      expect(only().title, 'Quick sync');
      expect(only().at, DateTime(2026, 12, 8, 21, 45));
    });

    test('a meeting tomorrow at 7 PM reminds at 6:30 PM by itself', () async {
      await start([
        recordingWith('r1', [meeting], name: 'Standup'),
      ]);
      expect(only().at, DateTime(2026, 12, 9, 18, 30));
      expect(only().id, reminderId('r1', 0));
      expect(only().title, 'Meeting with Ali');
      expect(only().body, 'Today, 7:00 PM · From "Standup"');
    });

    test('groceries on the 14th remind at 9 AM that day', () async {
      await start([
        recordingWith('r1', [groceries], name: 'Errands'),
      ]);
      expect(only().at, DateTime(2026, 12, 14, 9));
      expect(only().body, 'Today · From "Errands"');
    });

    test('asks to show notifications once, the first time', () async {
      await start([
        recordingWith('r1', [meeting, groceries]),
      ]);
      expect(fakes.reminders.permissionRequests, 1);
      await container.read(settingsProvider.notifier).flush();
      expect(fakes.settings.saved.remindersAsked, isTrue);

      container
          .read(todoActionsProvider)
          .add(ActionItem(text: 'x', due: DateTime(2026, 12, 20)));
      await settle();
      expect(fakes.reminders.permissionRequests, 1);
    });

    test('no dated to-dos, no permission prompt', () async {
      await start([
        recordingWith('r1', [const ActionItem(text: 'Someday')]),
      ]);
      expect(fakes.reminders.scheduled, isEmpty);
      expect(fakes.reminders.permissionRequests, 0);
    });

    test('changing the lead time or turning auto off reschedules', () async {
      await start([
        recordingWith('r1', [meeting]),
      ]);
      final settings = container.read(settingsProvider.notifier)
        ..setReminderLead(60);
      await settle();
      expect(only().at, DateTime(2026, 12, 9, 18));

      settings.setAutoReminders(enabled: false);
      await settle();
      expect(fakes.reminders.scheduled, isEmpty);
    });

    test('Remove reminder switches off the automatic one', () async {
      await start([
        recordingWith('r1', [meeting]),
      ]);
      expect(fakes.reminders.scheduled, hasLength(1));
      container
          .read(todoActionsProvider)
          .update(
            const RecordingTodo('r1', 0),
            (a) => a.copyWith(clearReminder: true, reminderOff: true),
          );
      await settle();
      expect(fakes.reminders.scheduled, isEmpty);
    });

    test('hand-added to-dos remind, and stop when deleted', () async {
      await start([]);
      final actions = container.read(todoActionsProvider);
      final added = actions.add(
        ActionItem(
          text: 'Finish homework',
          due: DateTime(2026, 12, 10, 17),
          dueHasTime: true,
        ),
      );
      await settle();
      expect(only().id, reminderId(added.key, 0));
      expect(only().at, DateTime(2026, 12, 10, 16, 30));
      expect(only().body, 'Today, 5:00 PM · Added by you');
      expect(only().recordingId, '');

      actions.remove(added);
      await settle();
      expect(fakes.reminders.scheduled, isEmpty);
    });
  });

  group('hand-added to-dos', () {
    test('are saved, changed, deleted and restored', () async {
      final fakes = Fakes();
      var container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      final repo = container.read(manualTodosProvider.notifier);
      await repo.ready;

      final id = repo.add(const ActionItem(text: 'Study for exams'));
      repo.update(id, (a) => a.copyWith(done: true));
      await repo.flush();
      expect(fakes.todos.saved.single.item.done, isTrue);

      final gone = container
          .read(todoActionsProvider)
          .remove(ManualTodoRef(id));
      await repo.flush();
      expect(fakes.todos.saved, isEmpty);
      container.read(todoActionsProvider).restore(gone!);
      await repo.flush();
      expect(fakes.todos.saved.single.item.text, 'Study for exams');

      // A fresh start loads them back.
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      await container.read(manualTodosProvider.notifier).ready;
      expect(container.read(manualTodosProvider).single.id, id);
      expect(container.read(allTodosProvider).single.ref, ManualTodoRef(id));
    });
  });

  group('Calendar tab', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Calendar'));
      await tester.pumpAndSettle();
    }

    testWidgets('marks the days to-dos fall on and lists the one tapped', (
      tester,
    ) async {
      fakes.store.saved = [
        recordingWith('r1', [meeting, groceries], name: 'Week plan'),
      ];
      await pumpApp(tester);

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Nothing on this day.'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Monday, December 14, 1 to-do'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Wednesday, December 9, 1 to-do'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Tuesday, December 15, no to-dos'),
        findsOneWidget,
      );

      await tester.tap(find.bySemanticsLabel('Monday, December 14, 1 to-do'));
      await tester.pumpAndSettle();
      expect(find.text('Buy groceries'), findsOneWidget);
      expect(find.text('From Week plan'), findsOneWidget);
      expect(find.text('Reminder: Mon, Dec 14, 9:00 AM'), findsOneWidget);
      expect(find.text('Meeting with Ali'), findsNothing);

      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
    });

    testWidgets('+ adds a to-do with a time and schedules its reminder', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(
        find.bySemanticsLabel('Thursday, December 10, no to-dos'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Add to-do'));
      await tester.pumpAndSettle();
      expect(find.text('Thu, Dec 10'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Finish homework');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // 9:00 AM
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Finish homework'), findsOneWidget);
      expect(find.text('Added by you'), findsOneWidget);
      expect(find.text('Reminder: Thu, Dec 10, 8:30 AM'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Thursday, December 10, 1 to-do'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(
        fakes.reminders.scheduled.values.single.at,
        DateTime(2026, 12, 10, 8, 30),
      );
    });

    Future<void> addTimedTodoWith(
      WidgetTester tester,
      void Function() beforeSave,
    ) async {
      await pumpApp(tester);
      await tester.tap(
        find.bySemanticsLabel('Thursday, December 10, no to-dos'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add to-do'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Finish homework');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // 9:00 AM
      await tester.pumpAndSettle();
      beforeSave();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    Future<void> addTimedTodo(WidgetTester tester) =>
        addTimedTodoWith(tester, () {});

    testWidgets('adding a timed to-do says when the reminder comes', (
      tester,
    ) async {
      await addTimedTodo(tester);
      // The time may use a narrow space before AM, as intl writes it.
      expect(
        find.textContaining(
          RegExp(r"^I'll remind you Thu, Dec 10, 8:30\sAM\.$"),
        ),
        findsOneWidget,
      );
      expect(find.text('Get reminders right on time?'), findsNothing);
    });

    testWidgets('asks once for on-time reminders when Android holds them', (
      tester,
    ) async {
      fakes.reminders.exactAllowed = false;
      await addTimedTodo(tester);
      expect(find.text('Get reminders right on time?'), findsOneWidget);
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(fakes.reminders.exactAsks, 1);
      expect(fakes.settings.saved.exactAlarmAsked, isTrue);
      expect(find.textContaining("I'll remind you"), findsOneWidget);

      // Not again, even though it's still off.
      await tester.tap(find.textContaining("I'll remind you")); // close it
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add to-do'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Second');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Get reminders right on time?'), findsNothing);
      expect(fakes.reminders.exactAsks, 1);
    });

    testWidgets('a time that has passed says no reminder will come', (
      tester,
    ) async {
      await pumpApp(tester);
      // Today, Tue 8 Dec, at 9:00 AM: long gone at 21:40.
      await tester.tap(find.byTooltip('Add to-do'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Too late');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text("That time has already passed, so there's no reminder."),
        findsOneWidget,
      );
      expect(fakes.reminders.scheduled, isEmpty);
    });

    testWidgets('a reminder that fails to set says why', (tester) async {
      fakes.reminders.exactAllowed = false;
      await addTimedTodoWith(tester, () {
        fakes.reminders.scheduleError = Exception('no alarms');
      });
      // The on-time dialog first; then the keeper's error is recorded.
      if (find.text('Not now').evaluate().isNotEmpty) {
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
      }
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell).first),
      );
      expect(container.read(reminderProblemProvider), contains('no alarms'));
    });

    testWidgets('blocked notifications say so and offer settings', (
      tester,
    ) async {
      fakes.reminders.allowed = false;
      await addTimedTodo(tester);
      expect(
        find.text(
          "Notifications are off for Convora, so it can't remind you. "
          'Turn them on in settings.',
        ),
        findsOneWidget,
      );
      expect(find.text('Open settings'), findsOneWidget);
      expect(find.textContaining("I'll remind you"), findsNothing);
    });

    testWidgets('a hand-added to-do can be deleted and brought back', (
      tester,
    ) async {
      fakes.todos.saved = [
        ManualTodo(
          id: 'm1',
          item: ActionItem(text: 'Call mom', due: DateTime(2026, 12, 8)),
          createdAt: now,
        ),
      ];
      await pumpApp(tester);
      expect(find.text('Call mom'), findsOneWidget);

      await tester.tap(find.text('Call mom'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete to-do'));
      await tester.pumpAndSettle();
      expect(find.text('Call mom'), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Call mom'), findsOneWidget);
    });

    testWidgets('undated to-dos are a chip away', (tester) async {
      fakes.store.saved = [
        recordingWith('r1', [const ActionItem(text: 'Someday')]),
      ];
      await pumpApp(tester);
      await tester.tap(find.text('No date (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Someday'), findsOneWidget);
      expect(find.text('To-dos'), findsOneWidget);
    });
  });

  testWidgets('Settings sets how long before reminders come', (tester) async {
    final fakes = Fakes();
    tester.view.physicalSize = const Size(390, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('30 minutes before'), findsOneWidget);
    await tester.tap(find.text('Remind me before'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour before'));
    await tester.pumpAndSettle();
    expect(find.text('1 hour before'), findsOneWidget);
    expect(fakes.settings.saved.reminderLeadMinutes, 60);
    expect(
      AppSettings.fromJson(fakes.settings.saved.toJson()).reminderLead,
      const Duration(hours: 1),
    );
  });
}
