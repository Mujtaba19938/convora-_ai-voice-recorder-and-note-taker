import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Fakes' clock: Tue 8 Dec 2026, 21:40.
final now = DateTime(2026, 12, 8, 21, 40);
const half = Duration(minutes: 30);

/// "Standup" every weekday at 10 AM, first set for Thu 3 Dec.
final standup = ActionItem(
  text: 'Standup',
  due: DateTime(2026, 12, 3, 10),
  dueHasTime: true,
  repeat: Repeat.weekdays,
);

TodoEntry manual(String id, ActionItem item) =>
    (ref: ManualTodoRef(id), item: item, recording: null);

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('repeat dates', () {
    test('each kind comes round at the same time of day', () {
      final fri = DateTime(2026, 12, 11, 9, 30);
      expect(nextRepeat(fri, Repeat.daily), DateTime(2026, 12, 12, 9, 30));
      expect(nextRepeat(fri, Repeat.weekdays), DateTime(2026, 12, 14, 9, 30));
      expect(nextRepeat(fri, Repeat.weekly), DateTime(2026, 12, 18, 9, 30));
      expect(nextRepeat(fri, Repeat.monthly), DateTime(2027, 1, 11, 9, 30));
      // A month too short for the day ends on its last day.
      expect(
        nextRepeat(DateTime(2027, 1, 31), Repeat.monthly),
        DateTime(2027, 2, 28),
      );
      expect(
        nextRepeat(DateTime(2026, 12, 31, 8), Repeat.daily),
        DateTime(2027, 1, 1, 8),
      );
    });

    test('days gone by roll on to today', () {
      expect(currentOccurrence(standup, now).due, DateTime(2026, 12, 8, 10));
      // A weekday one first set on a Saturday moves to Monday.
      final sat = standup.copyWith(due: DateTime(2026, 12, 12, 10));
      expect(currentOccurrence(sat, now).due, DateTime(2026, 12, 14, 10));
      // One that doesn't repeat stays put.
      final once = ActionItem(text: 'a', due: DateTime(2026, 12, 2));
      expect(currentOccurrence(once, now), once);
    });

    test('a repeating to-do reminds before its next occurrence', () {
      // Today's 10 AM is gone; tomorrow's reminder is 9:30.
      expect(
        reminderTime(standup, lead: half, auto: true, now: now),
        DateTime(2026, 12, 9, 9, 30),
      );
      final next = upcomingReminders(
        standup,
        lead: half,
        auto: true,
        now: now,
        count: 4,
      ).map((r) => r.at);
      expect(next, [
        DateTime(2026, 12, 9, 9, 30),
        DateTime(2026, 12, 10, 9, 30),
        DateTime(2026, 12, 11, 9, 30),
        DateTime(2026, 12, 14, 9, 30), // over the weekend
      ]);
    });

    test('repeatDays lists the days in a range', () {
      final days = repeatDays(
        standup,
        now,
        from: DateTime(2026, 12, 10),
        to: DateTime(2026, 12, 15),
      );
      expect(days, [
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 11),
        DateTime(2026, 12, 14),
        DateTime(2026, 12, 15),
      ]);
    });

    test('repeat survives JSON, and needs a day', () {
      expect(ActionItem.fromJson(standup.toJson()), standup);
      expect(standup.toJson()['repeat'], 'weekdays');
      final once = ActionItem(text: 'a', due: DateTime(2026, 12, 9));
      expect(once.toJson().containsKey('repeat'), isFalse);
      expect(
        ActionItem.fromJson(const {'text': 'a', 'repeat': 'daily'})!.repeat,
        Repeat.none,
      );
    });
  });

  group('morning summary', () {
    test("lists each morning's to-dos, skipping empty days", () {
      final todos = [
        manual(
          'a',
          ActionItem(
            text: 'Meeting',
            due: DateTime(2026, 12, 9, 18, 5),
            dueHasTime: true,
          ),
        ),
        manual('b', ActionItem(text: 'Groceries', due: DateTime(2026, 12, 9))),
        manual('c', ActionItem(text: 'Dentist', due: DateTime(2026, 12, 11))),
        manual(
          'd',
          ActionItem(text: 'Done', due: DateTime(2026, 12, 9), done: true),
        ),
      ];
      final out = morningSummaries(todos, now, l, minutes: 8 * 60);
      expect(out.map((r) => r.at), [
        DateTime(2026, 12, 9, 8),
        DateTime(2026, 12, 11, 8),
      ]);
      expect(out.first.title, 'Today: 2 to-dos');
      expect(
        out.first.body,
        matches(RegExp(r'^6:05\sPM  Meeting\nGroceries$')),
      );
      expect(out.last.title, 'Today: 1 to-do');
      expect(out.first.id, isNot(out.last.id));
    });

    test('repeating to-dos show on each day they come round', () {
      final out = morningSummaries(
        [manual('s', standup)],
        now,
        l,
        minutes: 7 * 60 + 30,
      );
      // Wed to Mon: the weekend is skipped.
      expect(out.map((r) => r.at.day), [9, 10, 11, 14]);
      expect(out.first.at, DateTime(2026, 12, 9, 7, 30));
    });
  });

  group('the keeper', () {
    late Fakes fakes;
    late ProviderContainer container;

    Future<void> open() async {
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.listen(reminderKeeperProvider, (_, _) {});
      await container.read(manualTodosProvider.notifier).ready;
      await pumpEventQueue();
      await container.read(reminderKeeperProvider.notifier).flush();
      await pumpEventQueue();
    }

    setUp(() => fakes = Fakes());

    test('sets a week of reminders for a daily to-do', () async {
      fakes.todos.saved = [
        ManualTodo(
          id: 'm1',
          item: ActionItem(
            text: 'Pills',
            due: DateTime(2026, 12, 1, 22),
            dueHasTime: true,
            repeat: Repeat.daily,
          ),
          createdAt: now,
        ),
      ];
      await open();
      final times = fakes.reminders.scheduled.values.map((r) => r.at).toList()
        ..sort();
      expect(times, hasLength(repeatRemindersAhead));
      // Tonight's 10 PM is under 30 minutes away: it reminds at 10.
      expect(times.first, DateTime(2026, 12, 8, 22));
      expect(times[1], DateTime(2026, 12, 9, 21, 30));
      expect(fakes.reminders.scheduled.keys.toSet(), hasLength(7));
    });

    test('sets morning summaries only when turned on', () async {
      fakes.todos.saved = [
        ManualTodo(
          id: 'm1',
          item: ActionItem(text: 'Groceries', due: DateTime(2026, 12, 10)),
          createdAt: now,
        ),
      ];
      await open();
      expect(fakes.reminders.scheduled.values.map((r) => r.title), [
        'Groceries',
      ]);

      container
          .read(settingsProvider.notifier)
          .setMorningSummary(enabled: true);
      await pumpEventQueue();
      await container.read(reminderKeeperProvider.notifier).flush();
      final morning = fakes.reminders.scheduled.values
          .where((r) => r.title == 'Today: 1 to-do')
          .single;
      expect(morning.at, DateTime(2026, 12, 10, 8));
      expect(morning.body, 'Groceries');
    });
  });

  group('screens', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> pumpCalendar(WidgetTester tester) async {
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

    testWidgets('a to-do can be set to repeat when added', (tester) async {
      await pumpCalendar(tester);
      await tester.tap(find.byTooltip('Add to-do'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Water plants');
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every week'));
      await tester.pumpAndSettle();
      expect(find.text('Every week'), findsOneWidget); // the chip
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(fakes.todos.saved.single.item.repeat, Repeat.weekly);
      expect(find.text('Water plants'), findsOneWidget);
      expect(find.text('Every week'), findsOneWidget); // on the to-do
      // It's on the calendar each Tuesday.
      expect(
        find.bySemanticsLabel('Tuesday, December 15, 1 to-do'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Tuesday, December 22, 1 to-do'),
        findsOneWidget,
      );
    });

    testWidgets('ticking a repeating to-do moves it to the next time', (
      tester,
    ) async {
      fakes.todos.saved = [
        ManualTodo(
          id: 'm1',
          item: ActionItem(
            text: 'Pills',
            due: DateTime(2026, 12, 8, 22),
            dueHasTime: true,
            repeat: Repeat.daily,
          ),
          createdAt: now,
        ),
      ];
      await pumpCalendar(tester);
      expect(find.text('Pills'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(RegExp(r'^Done\. Next: Tomorrow, 10:00\sPM$')),
        findsOneWidget,
      );
      final saved = fakes.todos.saved.single.item;
      expect(saved.done, isFalse);
      expect(saved.due, DateTime(2026, 12, 9, 22));
    });
  });
}
