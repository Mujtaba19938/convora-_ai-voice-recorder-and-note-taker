// A walk through Convora on an iPhone simulator, for screenshots and a screen
// recording. CI runs it on a Mac (.github/workflows/ios-preview.yml).
//
// The screens are real; the services behind them are the test fakes, filled
// with sample recordings, so the tour needs no account, microphone or
// network, and every run shows the same thing.

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers.dart';

final _now = DateTime(2026, 12, 8, 21, 40);

List<Recording> sampleRecordings() => [
  Recording(
    id: 'sync',
    name: 'Weekly team sync',
    duration: const Duration(minutes: 32, seconds: 14),
    createdAt: _now.subtract(const Duration(hours: 3)),
    filePath: '/sample/sync.m4a',
    aiStatus: AiStatus.done,
    starred: true,
    folder: 'Work',
    transcript:
        'Sara: Let us start with the launch. The iPhone build is ready for '
        'testing.\nAli: Great. I will send it to the beta group tomorrow.\n'
        'Sara: And the pricing page needs the new plans before Friday.',
    summary: AiSummary(
      title: 'Weekly team sync',
      overview:
          'The team agreed to start iPhone beta testing this week and to '
          'update the pricing page before the launch on Friday.',
      keyPoints: const [
        'The iPhone build is ready for beta testing',
        'Pricing page needs the new plans',
        'Launch stays on Friday',
      ],
      actionItems: [
        ActionItem(
          text: 'Send the iPhone build to the beta group',
          due: _now.add(const Duration(days: 1)),
        ),
        ActionItem(
          text: 'Update the pricing page',
          due: _now.add(const Duration(days: 3)),
        ),
      ],
    ),
  ),
  Recording(
    id: 'lecture',
    name: 'Biology lecture: cell division',
    duration: const Duration(minutes: 48, seconds: 2),
    createdAt: _now.subtract(const Duration(days: 1, hours: 2)),
    filePath: '/sample/lecture.m4a',
    aiStatus: AiStatus.done,
    folder: 'Study',
    transcript:
        'Today we look at mitosis and meiosis, and why cells divide in two '
        'different ways.',
    summary: const AiSummary(
      title: 'Cell division: mitosis and meiosis',
      overview:
          'Mitosis makes two identical cells for growth and repair; meiosis '
          'makes four different cells for reproduction.',
      keyPoints: [
        'Mitosis: one division, two identical cells',
        'Meiosis: two divisions, four varied cells',
      ],
      actionItems: [ActionItem(text: 'Read chapter 12 before Thursday')],
    ),
  ),
  Recording(
    id: 'idea',
    name: 'Voice note: app ideas',
    duration: const Duration(minutes: 2, seconds: 40),
    createdAt: _now.subtract(const Duration(days: 3)),
    filePath: '/sample/idea.m4a',
    aiStatus: AiStatus.done,
    transcript: 'An idea: let people share a summary straight to their team.',
    summary: const AiSummary(
      title: 'Share summaries with the team',
      overview: 'An idea for sharing a recording summary in one tap.',
      keyPoints: ['One-tap sharing of summaries'],
    ),
  ),
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Lets animations finish, without waiting forever on one that loops.
  Future<void> settle(WidgetTester tester) async {
    try {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 4),
      );
      // pumpAndSettle reports a timeout as a FlutterError.
      // ignore: avoid_catching_errors
    } on FlutterError {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  var shot = 0;
  Future<void> screenshot(WidgetTester tester, String name) async {
    await settle(tester);
    shot++;
    await binding.takeScreenshot('${shot.toString().padLeft(2, '0')}_$name');
  }

  // A failed step is logged and the tour goes on, so one changed label
  // doesn't cost every later screenshot.
  Future<void> step(String name, Future<void> Function() body) async {
    try {
      await body();
    } on Object catch (e) {
      debugPrint('Tour step "$name" failed: $e');
    }
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label).first);
    await settle(tester);
  }

  Future<void> pause(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 900));

  testWidgets('first run: welcome', (tester) async {
    final fakes = Fakes(onboarded: false, signedIn: false, accounts: false);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await screenshot(tester, 'welcome');
    await pause(tester);
  });

  testWidgets('a tour of the app', (tester) async {
    final fakes = Fakes(accounts: false, signedIn: false)
      ..android = false
      ..store.saved = sampleRecordings();
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await screenshot(tester, 'home');
    await pause(tester);

    await step('history', () async {
      await tab(tester, 'History');
      await screenshot(tester, 'history');
      await pause(tester);
    });

    await step('recording', () async {
      await tester.tap(find.text('Weekly team sync').first);
      await screenshot(tester, 'recording_details');
      await pause(tester);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await screenshot(tester, 'recording_summary');
      await pause(tester);
      // Swipe in from the left edge to go back, as on any iPhone app.
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final gesture = await tester.startGesture(Offset(2, size.height / 2));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(Offset(size.width / 14, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester);
    });

    await step('action sheet', () async {
      await tester.longPress(find.text('Weekly team sync').first);
      await screenshot(tester, 'action_sheet');
      await pause(tester);
      await tester.tap(find.text('Rename recording'));
      await screenshot(tester, 'rename_alert');
      await pause(tester);
      await tester.tap(find.text('Cancel').last);
      await settle(tester);
    });

    await step('calendar', () async {
      await tab(tester, 'Calendar');
      await screenshot(tester, 'calendar');
      await pause(tester);
    });

    await step('ai', () async {
      await tab(tester, 'AI');
      await screenshot(tester, 'ai_chat');
      await pause(tester);
    });

    await step('settings', () async {
      await tab(tester, 'Settings');
      await screenshot(tester, 'settings');
      // The other tabs' lists are built too, offstage: scroll the one shown.
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -900),
      );
      await screenshot(tester, 'settings_more');
      await pause(tester);
    });

    await step('recorder', () async {
      await tab(tester, 'Record');
      await tester.tap(find.bySemanticsLabel('Start recording').first);
      // The recorder's level meter never settles: pump frames instead.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      shot++;
      await binding.takeScreenshot(
        '${shot.toString().padLeft(2, '0')}_recorder',
      );
      await pause(tester);
    });
  });

  testWidgets('dark mode', (tester) async {
    final fakes = Fakes(accounts: false, signedIn: false)
      ..android = false
      ..store.saved = sampleRecordings();
    fakes.settings.saved = fakes.settings.saved.copyWith(darkMode: true);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await screenshot(tester, 'home_dark');
    await pause(tester);
    await step('history dark', () async {
      await tab(tester, 'History');
      await screenshot(tester, 'history_dark');
    });
    await step('settings dark', () async {
      await tab(tester, 'Settings');
      await screenshot(tester, 'settings_dark');
    });
  });
}
