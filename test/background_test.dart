import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  setUp(() => fakes = Fakes());

  test('the service is not stopped when the app leaves the screen', () {
    // stopWithTask: true makes this plugin stop the service as soon as the
    // app is no longer visible, so the phone locking cut the recording.
    PluginBackgroundService();
    expect(FlutterForegroundTask.foregroundTaskOptions?.stopWithTask, isNull);
    expect(
      FlutterForegroundTask.foregroundTaskOptions?.allowAutoRestart,
      false,
    );
  });

  group('the notification', () {
    late ProviderContainer container;

    BackgroundKeeper keeper() =>
        container.read(backgroundKeeperProvider.notifier);

    // Made inside each test, so its timers follow the test's fake clock.
    void open() {
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container
        ..read(recordingsProvider)
        ..read(backgroundKeeperProvider);
    }

    testWidgets('shows while recording, with the time, Pause and Stop', (
      tester,
    ) async {
      open();
      keeper().track(
        const RecordingState(
          status: RecordingStatus.recording,
          elapsed: Duration(minutes: 1, seconds: 5),
        ),
      );
      await tester.pump();
      expect(fakes.background.shown, (
        title: 'Recording',
        text: '01:05',
        toggle: (id: NoticeButtons.pause, label: 'Pause'),
        markLabel: 'Mark',
        stopLabel: 'Stop',
        microphone: true,
      ));

      keeper().track(
        const RecordingState(
          status: RecordingStatus.paused,
          elapsed: Duration(minutes: 1, seconds: 5),
        ),
      );
      await tester.pump();
      expect(fakes.background.shown?.title, 'Paused');
      expect(fakes.background.shown?.toggle, (
        id: NoticeButtons.resume,
        label: 'Resume',
      ));
      expect(fakes.background.starts, 1);

      // Gone a little after the recording ends, when nothing else runs.
      keeper().track(null);
      await tester.pump(const Duration(seconds: 1));
      expect(fakes.background.shown, isNotNull);
      await tester.pump(BackgroundKeeper.linger);
      expect(fakes.background.shown, isNull);
      expect(fakes.background.stops, 1);
    });

    testWidgets('stays while a recording is transcribed', (tester) async {
      open();
      final id = container
          .read(recordingsProvider.notifier)
          .add(name: 'Standup', duration: Duration.zero, filePath: '/a.m4a');
      keeper().track(const RecordingState(status: RecordingStatus.recording));
      await tester.pump();

      container
          .read(recordingsProvider.notifier)
          .update(id, (r) => r.copyWith(aiStatus: AiStatus.transcribing));
      keeper().track(null);
      await tester.pump(const Duration(minutes: 1));
      expect(fakes.background.shown?.title, 'Transcribing');
      expect(fakes.background.shown?.text, 'Standup');
      expect(fakes.background.shown?.toggle, isNull);
      expect(fakes.background.shown?.stopLabel, isNull);
      expect(fakes.background.shown?.markLabel, isNull);

      container
          .read(recordingsProvider.notifier)
          .update(id, (r) => r.copyWith(aiStatus: AiStatus.done));
      await tester.pump(BackgroundKeeper.linger + const Duration(seconds: 1));
      expect(fakes.background.shown, isNull);
    });

    testWidgets('started again if Android stopped it', (tester) async {
      open();
      keeper().track(const RecordingState(status: RecordingStatus.recording));
      await tester.pump();
      fakes.background.killBySystem();

      keeper().recheck();
      await tester.pump();
      expect(fakes.background.shown?.microphone, isTrue);
      expect(fakes.background.starts, 2);
    });

    testWidgets('a failed start leaves recording alone and tries again', (
      tester,
    ) async {
      open();
      fakes.background.failStart = true;
      keeper().track(const RecordingState(status: RecordingStatus.recording));
      await tester.pump();
      expect(fakes.background.shown, isNull);

      // Changes meanwhile don't hammer Android with retries.
      keeper().track(
        const RecordingState(
          status: RecordingStatus.recording,
          elapsed: Duration(seconds: 1),
        ),
      );
      await tester.pump();
      expect(fakes.background.starts, 1);

      fakes.background.failStart = false;
      await tester.pump(BackgroundKeeper.retryAfter);
      expect(fakes.background.shown?.text, '00:01');
      expect(fakes.background.starts, 2);
    });
  });

  group('the app', () {
    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Stop on the notification saves and transcribes', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Start recording'));
      await tester.pumpAndSettle();
      expect(fakes.background.shown?.microphone, isTrue);

      fakes.clock.advance(const Duration(minutes: 3));
      fakes.recorder.emit(0.5);
      await tester.pump();
      expect(fakes.background.shown?.text, '03:00');

      // Pause and Resume from the notification drive the recording.
      fakes.background.press(NoticeButtons.pause);
      await tester.pump();
      await tester.pump();
      expect(find.text('Paused'), findsOneWidget);
      expect(fakes.background.shown?.title, 'Paused');
      fakes.background.press(NoticeButtons.resume);
      await tester.pump();
      await tester.pump();
      expect(fakes.background.shown?.title, 'Recording');

      fakes.background.press(NoticeButtons.stop);
      await tester.pumpAndSettle();

      expect(find.text('Name This Recording'), findsNothing);
      expect(find.text('Tap to start'), findsOneWidget);
      final saved = fakes.store.saved.single;
      expect(saved.name, 'Recording Dec 8');
      expect(saved.duration, const Duration(minutes: 3));
      expect(fakes.ai.calls.first, 'transcribe:/fake/recording_1.m4a');

      await tester.pump(BackgroundKeeper.linger);
      expect(fakes.background.shown, isNull);
    });

    testWidgets('asks once to allow recording with the phone locked', (
      tester,
    ) async {
      fakes.backgroundPermissions.allowed = false;
      await pumpApp(tester);
      expect(
        find.text('Keep recording when your phone is locked'),
        findsOneWidget,
      );
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(fakes.backgroundPermissions.requests, 1);
      expect(fakes.settings.saved.backgroundAsked, isTrue);

      // Not again on the next open, even if it was turned off since.
      fakes.backgroundPermissions.allowed = false;
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester);
      expect(
        find.text('Keep recording when your phone is locked'),
        findsNothing,
      );
    });

    testWidgets('Not now asks nothing of Android', (tester) async {
      fakes.backgroundPermissions.allowed = false;
      await pumpApp(tester);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(fakes.backgroundPermissions.requests, 0);
      expect(fakes.settings.saved.backgroundAsked, isTrue);
    });

    testWidgets('no question when it is already allowed', (tester) async {
      await pumpApp(tester);
      expect(
        find.text('Keep recording when your phone is locked'),
        findsNothing,
      );
      expect(fakes.settings.saved.backgroundAsked, isFalse);
    });

    testWidgets('Settings shows it and can ask again', (tester) async {
      fakes.settings.saved = const AppSettings(
        onboardingDone: true,
        backgroundAsked: true,
      );
      fakes.backgroundPermissions.allowed = false;
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Recording with the phone locked'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Not allowed'), findsOneWidget);

      await tester.tap(find.text('Recording with the phone locked'));
      await tester.pumpAndSettle();
      expect(fakes.backgroundPermissions.requests, 1);
      expect(find.textContaining('Allowed.'), findsOneWidget);
    });
  });
}
