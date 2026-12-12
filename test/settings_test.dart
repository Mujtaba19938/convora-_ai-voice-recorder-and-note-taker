import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/settings/settings_tab.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  Future<void> pumpApp(WidgetTester tester) async {
    // Tall enough that the whole Settings list is on screen.
    tester.view.physicalSize = const Size(390, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
  }

  Future<void> recordAndSave(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  setUp(() => fakes = Fakes());

  group('AppSettings', () {
    test('round-trips through JSON and defaults missing fields', () {
      const s = AppSettings(
        userName: 'Sara',
        autoProcess: false,
        audioQuality: AudioQuality.high,
        onboardingDone: true,
        useCases: {UseCase.lectures, UseCase.salesCalls},
        summaryStyle: SummaryStyle.brief,
      );
      final back = AppSettings.fromJson(s.toJson());
      expect(back.onboardingDone, isTrue);
      expect(back.useCases, {UseCase.lectures, UseCase.salesCalls});
      expect(back.summaryStyle, SummaryStyle.brief);
      expect(back.userName, 'Sara');
      expect(back.autoProcess, isFalse);
      expect(back.audioQuality, AudioQuality.high);

      final empty = AppSettings.fromJson(const {});
      expect(empty.userName, '');
      expect(empty.autoProcess, isTrue);
      expect(empty.audioQuality, AudioQuality.standard);
      expect(empty.onboardingDone, isFalse);
      expect(empty.useCases, isEmpty);
      expect(empty.summaryStyle, SummaryStyle.balanced);

      // Unknown names from a newer or older build are dropped.
      final odd = AppSettings.fromJson(const {
        'useCases': ['meetings', 'karaoke'],
        'summaryStyle': 'haiku',
      });
      expect(odd.useCases, {UseCase.meetings});
      expect(odd.summaryStyle, SummaryStyle.balanced);
    });

    test('formatBytes', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2 KB');
      expect(formatBytes(5 * 1024 * 1024 + 300000), '5.3 MB');
    });
  });

  testWidgets('saved settings load on start', (tester) async {
    fakes.settings.saved = const AppSettings(
      userName: 'Sara Khan',
      onboardingDone: true,
    );
    await pumpApp(tester);
    expect(find.text('Sara Khan'), findsOneWidget);
  });

  testWidgets('no on-time row when reminders already come on time', (
    tester,
  ) async {
    await pumpApp(tester);
    await openSettings(tester);
    expect(find.text('Reminders on time'), findsNothing);
  });

  testWidgets('the on-time row asks Android when reminders may be late', (
    tester,
  ) async {
    fakes.reminders.exactAllowed = false;
    await pumpApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Reminders on time'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Reminders on time'));
    await tester.pumpAndSettle();
    expect(fakes.reminders.exactAsks, 1);
  });

  testWidgets('the reminder check shows what could stop a reminder', (
    tester,
  ) async {
    fakes.reminders.exactAllowed = false;
    await pumpApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Check reminders'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Check reminders'));
    await tester.pumpAndSettle();

    expect(find.text('Allowed'), findsWidgets);
    expect(find.text('Not allowed: reminders may come late'), findsOneWidget);
    expect(find.text('No reminders waiting'), findsOneWidget);
    expect(find.text('Time zone: Asia/Karachi'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Allow'));
    await tester.pumpAndSettle();
    expect(fakes.reminders.exactAsks, 1);

    expect(find.text('Send a test reminder'), findsNothing);
  });

  testWidgets('the reminder check shows the last problem', (tester) async {
    fakes.reminders.scheduleError = Exception('boom');
    fakes.todos.saved = [
      ManualTodo(
        id: 'm1',
        item: ActionItem(text: 'Call', remindAt: DateTime(2026, 12, 9, 9)),
        createdAt: DateTime(2026, 12, 8),
      ),
    ];
    await pumpApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Check reminders'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Check reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Last problem'), findsOneWidget);
    expect(find.textContaining('boom'), findsWidgets);
  });

  testWidgets('the morning summary can be turned on and timed', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Morning summary'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Morning summary time'), findsNothing);
    await tester.tap(find.text('Morning summary'));
    await tester.pumpAndSettle();
    expect(fakes.settings.saved.morningSummary, isTrue);
    expect(
      find.textContaining(RegExp(r"^At 8:00\sAM, a list of the day's")),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Morning summary time'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Morning summary time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(fakes.settings.saved.morningSummaryMinutes, 8 * 60);
  });

  testWidgets('setting your name updates Home and is saved', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);
    await tester.tap(find.text('Your name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Sara Khan ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(fakes.settings.saved.userName, 'Sara Khan');
    await tester.tap(find.bySemanticsLabel('Record'));
    await tester.pumpAndSettle();
    expect(find.text('Sara Khan'), findsOneWidget);
    expect(find.text('SK'), findsOneWidget);
  });

  testWidgets('turning auto-processing off skips AI after saving', (
    tester,
  ) async {
    await pumpApp(tester);
    await openSettings(tester);
    await tester.tap(find.text('Transcribe & summarize automatically'));
    await tester.pumpAndSettle();
    expect(fakes.settings.saved.autoProcess, isFalse);

    await recordAndSave(tester);
    expect(fakes.store.saved, hasLength(1));
    expect(fakes.ai.calls, isEmpty);
  });

  testWidgets('high quality is used for the next recording', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);
    await tester.tap(find.text('High'));
    await tester.pumpAndSettle();
    expect(find.textContaining('About 1 MB a minute'), findsOneWidget);

    await recordAndSave(tester);
    expect(fakes.recorder.startedQuality, AudioQuality.high);
  });

  testWidgets('blocked mic offers Open settings', (tester) async {
    fakes = Fakes(permission: MicPermission.permanentlyDenied);
    await pumpApp(tester);
    await openSettings(tester);
    expect(find.textContaining('Blocked'), findsOneWidget);
    await tester.ensureVisible(find.text('Open settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    expect(fakes.recorder.calls, contains('openSettings'));
  });

  testWidgets('storage shows usage and Delete all clears everything', (
    tester,
  ) async {
    fakes.store.bytesPerFile = 3 * 1024 * 1024;
    await pumpApp(tester);
    await recordAndSave(tester);

    await openSettings(tester);
    await tester.scrollUntilVisible(find.text('1 recording'), 300);
    expect(find.text('1 recording'), findsOneWidget);
    expect(find.text('3.0 MB of audio'), findsOneWidget);

    await tester.ensureVisible(find.text('Delete all recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();

    expect(fakes.store.saved, isEmpty);
    expect(fakes.store.deletedAudio, ['/fake/recording_1.m4a']);
    expect(find.text('0 recordings'), findsOneWidget);
  });
}
