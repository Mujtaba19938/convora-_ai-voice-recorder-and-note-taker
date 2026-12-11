import 'dart:async';
import 'dart:convert';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Fakes' clock: Tue 8 Dec 2026, 21:40.
final now = DateTime(2026, 12, 8, 21, 40);

Recording recordingWith(
  String id,
  List<ActionItem> items, {
  String? name,
  int minutesAgo = 0,
}) => Recording(
  id: id,
  name: name ?? 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: now.subtract(Duration(minutes: minutesAgo)),
  transcript: 'text',
  summary: AiSummary(title: 'T $id', overview: 'O', actionItems: items),
  aiStatus: AiStatus.done,
);

/// Opens [path] on top of the app shell.
void open(WidgetTester tester, String path) =>
    unawaited(GoRouter.of(tester.element(find.byType(AppShell))).push(path));

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('ActionItem JSON', () {
    test('summaries saved before 0.12 still load their action items', () {
      final s = AiSummary.fromJson(const {
        'title': 'T',
        'overview': 'O',
        'keyPoints': ['k'],
        'actionItems': ['Send the invoice', ' '],
      });
      expect(s.actionItems, [const ActionItem(text: 'Send the invoice')]);
    });

    test('backend tasks with due dates are read', () {
      final s = AiSummary.fromJson(const {
        'title': 'T',
        'overview': 'O',
        'keyPoints': <String>[],
        'tasks': [
          {'text': 'Call Ali', 'due': '2026-12-11T15:00'},
          {'text': 'Book hall', 'due': '2026-12-12'},
          {'text': 'Think', 'due': null},
          {'text': 'Bad date', 'due': '2026-13-40'},
        ],
        'actionItems': ['ignored when tasks are there'],
      });
      expect(s.actionItems.map((a) => a.text), [
        'Call Ali',
        'Book hall',
        'Think',
        'Bad date',
      ]);
      expect(s.actionItems[0].due, DateTime(2026, 12, 11, 15));
      expect(s.actionItems[0].dueHasTime, isTrue);
      expect(s.actionItems[1].due, DateTime(2026, 12, 12));
      expect(s.actionItems[1].dueHasTime, isFalse);
      expect(s.actionItems[2].due, isNull);
      expect(s.actionItems[3].due, isNull);
    });

    test('done and reminder survive a save and load', () {
      final s = AiSummary(
        title: 'T',
        overview: 'O',
        actionItems: [
          ActionItem(
            text: 'a',
            due: DateTime(2026, 12, 11, 15),
            dueHasTime: true,
            done: true,
            remindAt: DateTime(2026, 12, 11, 9, 30),
          ),
          ActionItem(text: 'b', due: DateTime(2026, 12, 12)),
        ],
      );
      final back = AiSummary.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>,
      );
      expect(back.actionItems, s.actionItems);
      expect(back.toPlainText(), contains('✓ a\n• b'));
    });
  });

  test('summarize sends when the recording was made', () async {
    late http.Request sent;
    final service = HttpAiService(
      baseUrl: 'https://example.test',
      apiKey: 'pk',
      client: MockClient((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'title': 'T',
            'overview': 'O',
            'keyPoints': <String>[],
            'tasks': [
              {'text': 'Call Ali', 'due': '2026-12-11'},
            ],
            'actionItems': ['Call Ali'],
          }),
          200,
        );
      }),
    );
    final summary = await service.summarize(
      'hello',
      recordedAt: DateTime(2026, 12, 8, 21, 40),
    );
    expect(
      (jsonDecode(sent.body) as Map<String, Object?>)['recordedAt'],
      'Tue 2026-12-08 21:40',
    );
    expect(summary.actionItems.single.due, DateTime(2026, 12, 11));
  });

  test('the processor tells the AI when the recording was made', () async {
    final fakes = Fakes();
    fakes.store.saved = [
      Recording(
        id: 'r1',
        name: 'Standup',
        duration: const Duration(minutes: 1),
        createdAt: DateTime(2026, 12, 7, 10),
        filePath: '/a.m4a',
        transcript: 'hello',
      ),
    ];
    final container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
    await container.read(recordingsProvider.notifier).ready;
    await container.read(aiProcessorProvider.notifier).process('r1');
    expect(fakes.ai.summarizedAt, [DateTime(2026, 12, 7, 10)]);
  });

  group('labels and groups', () {
    test('days read as Today, Tomorrow or a date, with a time when said', () {
      expect(
        whenLabel(l, DateTime(2026, 12, 8), withTime: false, now: now),
        'Today',
      );
      expect(
        whenLabel(l, DateTime(2026, 12, 9, 15), withTime: true, now: now),
        'Tomorrow, 3:00\u202fPM',
      );
      expect(
        whenLabel(l, DateTime(2026, 12, 11), withTime: false, now: now),
        'Fri, Dec 11',
      );
    });

    test('to-dos fall into overdue, today, upcoming, no date and done', () {
      expect(
        todoGroup(ActionItem(text: 'a', due: DateTime(2026, 12, 7)), now),
        TodoGroup.overdue,
      );
      expect(
        todoGroup(ActionItem(text: 'a', due: DateTime(2026, 12, 8)), now),
        TodoGroup.today,
      );
      expect(
        todoGroup(ActionItem(text: 'a', due: DateTime(2026, 12, 9)), now),
        TodoGroup.upcoming,
      );
      // A reminder counts as when it's due.
      expect(
        todoGroup(
          ActionItem(
            text: 'a',
            due: DateTime(2026, 12, 7),
            remindAt: DateTime(2026, 12, 10, 9),
          ),
          now,
        ),
        TodoGroup.upcoming,
      );
      expect(todoGroup(const ActionItem(text: 'a'), now), TodoGroup.noDate);
      expect(
        todoGroup(const ActionItem(text: 'a', done: true), now),
        TodoGroup.done,
      );
    });

    test('reminder ids are stable and differ per item', () {
      expect(reminderId('r1', 0), reminderId('r1', 0));
      expect(reminderId('r1', 0), isNot(reminderId('r1', 1)));
      expect(reminderId('r1', 0), greaterThanOrEqualTo(1000));
    });
  });

  group('ReminderKeeper', () {
    late Fakes fakes;
    late ProviderContainer container;

    Future<void> settle() async {
      await pumpEventQueue();
      await container.read(reminderKeeperProvider.notifier).flush();
      await pumpEventQueue();
    }

    Future<void> open(List<Recording> recordings) async {
      fakes.store.saved = recordings;
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.listen(reminderKeeperProvider, (_, _) {});
      await container.read(recordingsProvider.notifier).ready;
      await settle();
    }

    RecordingsRepository repo() => container.read(recordingsProvider.notifier);

    setUp(() => fakes = Fakes());

    test('schedules open to-dos whose reminder is ahead', () async {
      await open([
        recordingWith('r1', [
          ActionItem(text: 'Call Ali', remindAt: DateTime(2026, 12, 9, 9)),
          ActionItem(text: 'Old', remindAt: DateTime(2026, 12, 8, 9)),
          ActionItem(
            text: 'Done',
            done: true,
            remindAt: DateTime(2026, 12, 9, 9),
          ),
          const ActionItem(text: 'No reminder'),
        ], name: 'Standup'),
      ]);
      final scheduled = fakes.reminders.scheduled.values.toList();
      expect(scheduled, hasLength(1));
      expect(scheduled.single.id, reminderId('r1', 0));
      expect(scheduled.single.title, 'Call Ali');
      expect(scheduled.single.body, 'From "Standup"');
      expect(scheduled.single.at, DateTime(2026, 12, 9, 9));
      expect(scheduled.single.recordingId, 'r1');
    });

    test('drops reminders the to-dos no longer want at start', () async {
      fakes.reminders.scheduled[42424] = (
        id: 42424,
        at: DateTime(2026, 12, 9),
        title: 'stale',
        body: '',
        recordingId: 'gone',
      );
      await open([]);
      expect(fakes.reminders.scheduled, isEmpty);
    });

    test('setting, ticking done and deleting update the phone', () async {
      await open([
        recordingWith('r1', [const ActionItem(text: 'a')]),
        recordingWith('r2', [
          ActionItem(text: 'b', remindAt: DateTime(2026, 12, 10, 8)),
        ]),
      ]);
      expect(fakes.reminders.scheduled.keys, [reminderId('r2', 0)]);

      repo().updateTask(
        'r1',
        0,
        (a) => a.copyWith(remindAt: DateTime(2026, 12, 9, 18)),
      );
      await settle();
      expect(fakes.reminders.scheduled.keys.toSet(), {
        reminderId('r1', 0),
        reminderId('r2', 0),
      });
      expect(
        repo().byId('r1')!.summary!.actionItems.single.remindAt,
        DateTime(2026, 12, 9, 18),
      );

      repo().updateTask('r1', 0, (a) => a.copyWith(done: true));
      await settle();
      expect(fakes.reminders.scheduled.keys, [reminderId('r2', 0)]);

      repo().remove('r2');
      await settle();
      expect(fakes.reminders.scheduled, isEmpty);
    });

    test('reminders come on the minute when Android allows it', () async {
      fakes.reminders.exactAllowed = false;
      await open([
        recordingWith('r1', [
          ActionItem(text: 'Call Ali', remindAt: DateTime(2026, 12, 9, 9)),
        ]),
      ]);
      final id = reminderId('r1', 0);
      expect(fakes.reminders.exact[id], isFalse);

      // Coming back from Android's settings with it allowed re-schedules.
      fakes.reminders.exactAllowed = true;
      container.read(reminderKeeperProvider.notifier).recheckExact();
      await settle();
      expect(fakes.reminders.exact[id], isTrue);
      expect(fakes.reminders.scheduled.keys, [id]);

      // Nothing changed: nothing is scheduled again.
      fakes.reminders.scheduled.clear();
      container.read(reminderKeeperProvider.notifier).recheckExact();
      await settle();
      expect(fakes.reminders.scheduled, isEmpty);
    });

    test('a scheduling error is kept for the reminder check', () async {
      fakes.reminders.scheduleError = Exception('exact_alarms_not_permitted');
      await open([
        recordingWith('r1', [
          ActionItem(text: 'Call Ali', remindAt: DateTime(2026, 12, 9, 9)),
        ]),
      ]);
      expect(
        container.read(reminderProblemProvider),
        contains('exact_alarms_not_permitted'),
      );
    });

    test(
      'test reminders (ids under 1000) survive the start-up clean-up',
      () async {
        fakes.reminders.scheduled[998] = (
          id: 998,
          at: DateTime(2026, 12, 8, 21, 41),
          title: 'test',
          body: '',
          recordingId: '',
        );
        await open([]);
        expect(fakes.reminders.scheduled.keys, [998]);
      },
    );

    test('ticks are saved', () async {
      await open([
        recordingWith('r1', [const ActionItem(text: 'a')]),
      ]);
      repo().updateTask('r1', 0, (a) => a.copyWith(done: true));
      await repo().flush();
      expect(fakes.store.saved.single.summary!.actionItems.single.done, isTrue);
    });
  });

  group('screens', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the Home button counts open to-dos and lists them by day', (
      tester,
    ) async {
      fakes.store.saved = [
        recordingWith('r1', [
          ActionItem(text: 'Pay rent', due: DateTime(2026, 12, 7)),
          ActionItem(
            text: 'Call Ali',
            due: DateTime(2026, 12, 11, 15),
            dueHasTime: true,
          ),
          const ActionItem(text: 'Old task', done: true),
        ], name: 'Monday call'),
        recordingWith(
          'r2',
          [const ActionItem(text: 'Read notes')],
          name: 'Lecture',
          minutesAgo: 5,
        ),
      ];
      await pumpApp(tester);

      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byTooltip('To-dos'));
      await tester.pumpAndSettle();

      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('No date'), findsOneWidget);
      expect(find.text('Done (1)'), findsOneWidget);
      expect(find.text('Fri, Dec 11, 3:00\u202fPM'), findsOneWidget);
      expect(find.text('From Monday call'), findsNWidgets(2));
      // Done ones stay folded away until asked for.
      expect(find.text('Old task'), findsNothing);
      await tester.tap(find.text('Done (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Old task'), findsOneWidget);

      // Ticking one off moves it to Done.
      await tester.tap(find.bySemanticsLabel('Mark done').first);
      await tester.pumpAndSettle();
      expect(find.text('Done (2)'), findsOneWidget);

      // A row opens its recording.
      await tester.tap(find.text('Read notes'));
      await tester.pumpAndSettle();
      expect(find.text('T r2'), findsOneWidget);
    });

    testWidgets('a recording ticks its action items off', (tester) async {
      fakes.store.saved = [
        recordingWith('r1', [const ActionItem(text: 'Send the invoice')]),
      ];
      await pumpApp(tester);
      open(tester, '/recording/r1');
      await tester.pumpAndSettle();

      expect(find.text('Send the invoice'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      final style = tester.widget<Text>(find.text('Send the invoice')).style;
      expect(style?.decoration, TextDecoration.lineThrough);
      expect(fakes.store.saved.single.summary!.actionItems.single.done, isTrue);
    });

    testWidgets('the bell sets a reminder on the phone', (tester) async {
      fakes.store.saved = [
        recordingWith('r1', [const ActionItem(text: 'Send the invoice')]),
      ];
      await pumpApp(tester);
      open(tester, '/recording/r1');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Set reminder'));
      await tester.pumpAndSettle();
      // Date picker starts on tomorrow; take it, then 9:00\u202fAM.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(fakes.reminders.permissionRequests, 1);
      expect(
        fakes.store.saved.single.summary!.actionItems.single.remindAt,
        DateTime(2026, 12, 9, 9),
      );
      expect(
        find.text("I'll remind you Tomorrow, 9:00\u202fAM."),
        findsOneWidget,
      );
      expect(find.text('Reminder: Tomorrow, 9:00\u202fAM'), findsOneWidget);
      expect(find.byTooltip('Change reminder'), findsOneWidget);
      expect(fakes.reminders.scheduled.values.single.title, 'Send the invoice');
    });

    testWidgets('without notification permission nothing is set', (
      tester,
    ) async {
      fakes.reminders.allowed = false;
      fakes.store.saved = [
        recordingWith('r1', [const ActionItem(text: 'Send the invoice')]),
      ];
      await pumpApp(tester);
      open(tester, '/recording/r1');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Set reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Notifications are off'), findsOneWidget);
      expect(
        fakes.store.saved.single.summary!.actionItems.single.remindAt,
        isNull,
      );
    });

    testWidgets('tapping a reminder opens its recording', (tester) async {
      fakes.store.saved = [
        recordingWith('r1', [
          ActionItem(text: 'Call Ali', remindAt: DateTime(2026, 12, 9, 9)),
        ]),
      ];
      await pumpApp(tester);
      fakes.reminders.tap('r1');
      await tester.pumpAndSettle();
      expect(find.text('T r1'), findsOneWidget);
    });

    testWidgets('opening the app from a reminder opens its recording', (
      tester,
    ) async {
      fakes.reminders.launchedFrom = 'r1';
      fakes.store.saved = [
        recordingWith('r1', [const ActionItem(text: 'Call Ali')]),
      ];
      await pumpApp(tester);
      expect(find.text('T r1'), findsOneWidget);
    });
  });
}
