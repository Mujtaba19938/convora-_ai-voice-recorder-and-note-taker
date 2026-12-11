import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/lock/app_lock.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const segments = [
  TranscriptSegment(
    start: Duration.zero,
    end: Duration(seconds: 4),
    text: 'Welcome everyone.',
  ),
  TranscriptSegment(
    start: Duration(seconds: 12),
    end: Duration(seconds: 18),
    text: 'The budget is approved.',
  ),
];

Recording rec({List<Duration> marks = const []}) => Recording(
  id: 'r1',
  name: 'Team call',
  duration: const Duration(minutes: 1),
  createdAt: DateTime(2026, 12, 8, 21),
  filePath: '/audio/r1.m4a',
  transcript: 'Welcome everyone. The budget is approved.',
  summary: const AiSummary(title: 'Team call', overview: 'Budget.'),
  aiStatus: AiStatus.done,
  segments: segments,
  marks: marks,
);

void main() {
  late Fakes fakes;

  setUp(() => fakes = Fakes());

  Future<void> pumpApp(WidgetTester tester, {String? openAt}) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (openAt != null) {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = openAt;
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
    }
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  group('one-tap recording (convora://app/record)', () {
    testWidgets('opening the app there starts recording; saving goes home', (
      tester,
    ) async {
      await pumpApp(tester, openAt: '/record');
      expect(fakes.recorder.calls, ['start']);
      expect(find.text('Stop'), findsOneWidget);

      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(fakes.store.saved, hasLength(1));
      // Nothing was underneath, so it lands on the home screen.
      expect(find.text('Stop'), findsNothing);
      expect(find.bySemanticsLabel('History'), findsOneWidget);
    });

    testWidgets('back with nothing underneath goes home too', (tester) async {
      await pumpApp(tester, openAt: '/record');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start', 'cancel']);
      expect(find.bySemanticsLabel('History'), findsOneWidget);
    });

    testWidgets('from a running app, the link opens the recorder', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.binding.handlePushRoute('/record');
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start']);
    });

    testWidgets('before sign-up it goes to the welcome screen instead', (
      tester,
    ) async {
      fakes = Fakes(onboarded: false, signedIn: false);
      await pumpApp(tester, openAt: '/record');
      expect(fakes.recorder.calls, isEmpty);
      expect(find.text('Stop'), findsNothing);
    });

    testWidgets('with the app lock on, it records under the lock screen', (
      tester,
    ) async {
      fakes.settings.saved = const AppSettings(
        onboardingDone: true,
        appLock: true,
      );
      fakes.deviceAuth.results.add(AuthResult.failed);
      await pumpApp(tester, openAt: '/record');
      expect(find.text('Convora is locked'), findsOneWidget);
      expect(find.text('Stop'), findsNothing);
      expect(fakes.recorder.calls, ['start']);

      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(find.text('Stop'), findsOneWidget);
    });
  });

  group('marks', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: fakes.overrides)
        ..listen(recordingControllerProvider, (_, _) {});
      addTearDown(container.dispose);
    });

    RecordingController ctrl() =>
        container.read(recordingControllerProvider.notifier);

    test('mark the time into the recording, across a pause', () async {
      expect(ctrl().mark(), isFalse, reason: 'not recording yet');
      await ctrl().start();
      fakes.clock.advance(const Duration(seconds: 5));
      expect(ctrl().mark(), isTrue);
      fakes.clock.advance(const Duration(milliseconds: 500));
      expect(ctrl().mark(), isFalse, reason: 'same moment');
      fakes.clock.advance(const Duration(seconds: 2));
      ctrl().pause();
      fakes.clock.advance(const Duration(minutes: 1));
      expect(ctrl().mark(), isTrue);
      ctrl().resume();
      fakes.clock.advance(const Duration(seconds: 3));
      expect(ctrl().mark(), isTrue);

      final finished = await ctrl().stop();
      expect(finished.marks, const [
        Duration(seconds: 5),
        Duration(milliseconds: 7500),
        Duration(milliseconds: 10500),
      ]);
      expect(container.read(recordingControllerProvider).marks, hasLength(3));
    });

    test('a new recording starts with no marks', () async {
      await ctrl().start();
      fakes.clock.advance(const Duration(seconds: 2));
      ctrl().mark();
      ctrl().discard();
      await ctrl().start();
      expect(container.read(recordingControllerProvider).marks, isEmpty);
    });

    test('saved as milliseconds; bad or missing entries are skipped', () {
      final r = rec(marks: const [Duration(seconds: 3)]);
      expect(r.toJson()['marks'], [3000]);
      expect(Recording.fromJson(r.toJson()).marks, r.marks);
      expect(rec().toJson().containsKey('marks'), isFalse);
      expect(Recording.fromJson(rec().toJson()).marks, isEmpty);
      expect(parseMarks([9000, 'x', -1, 2000]), const [
        Duration(seconds: 2),
        Duration(seconds: 9),
      ]);
      expect(parseMarks('nope'), isEmpty);
    });
  });

  group('marking on the recording screen', () {
    Future<void> openRecorder(WidgetTester tester) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Record'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Start recording'));
      await tester.pumpAndSettle();
    }

    testWidgets('the Mark button counts marks and they are saved', (
      tester,
    ) async {
      await openRecorder(tester);
      fakes.clock.advance(const Duration(seconds: 4));
      await tester.tap(find.text('Mark'));
      await tester.pump();
      expect(find.text('1 mark'), findsOneWidget);
      fakes.clock.advance(const Duration(seconds: 6));
      // From the notification, e.g. with the phone locked.
      fakes.background.press(NoticeButtons.mark);
      await tester.pump();
      await tester.pump();
      expect(find.text('2 marks'), findsOneWidget);

      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(fakes.store.saved.single.marks, const [
        Duration(seconds: 4),
        Duration(seconds: 10),
      ]);
    });

    testWidgets('a stop from the notification keeps the marks', (tester) async {
      await openRecorder(tester);
      fakes.clock.advance(const Duration(seconds: 3));
      fakes.background.press(NoticeButtons.mark);
      await tester.pump();
      fakes.background.press(NoticeButtons.stop);
      await tester.pumpAndSettle();
      expect(fakes.store.saved.single.marks, const [Duration(seconds: 3)]);
    });

    testWidgets('the notification has a Mark button while recording', (
      tester,
    ) async {
      await openRecorder(tester);
      expect(fakes.background.shown?.markLabel, 'Mark');
    });
  });

  group('recording screen afterwards', () {
    Future<void> openRecording(WidgetTester tester) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Team call'));
      await tester.pumpAndSettle();
    }

    testWidgets('marks are listed; a tap plays from just before one', (
      tester,
    ) async {
      fakes.store.saved = [
        rec(marks: const [Duration(seconds: 13)]),
      ];
      await openRecording(tester);
      expect(find.text('Marked moments'), findsOneWidget);
      await tester.tap(find.byTooltip('Play from 0:13'));
      await tester.pumpAndSettle();
      expect(fakes.playback.startedAt, [const Duration(seconds: 11)]);
    });

    testWidgets('no marks, no list', (tester) async {
      fakes.store.saved = [rec()];
      await openRecording(tester);
      expect(find.text('Marked moments'), findsNothing);
    });

    testWidgets('the marked line of the transcript is flagged', (tester) async {
      fakes.store.saved = [
        rec(marks: const [Duration(seconds: 13)]),
      ];
      await openRecording(tester);
      await tester.tap(find.text('Transcript'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('^Play from 0:12, Mark')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Play from 0:00\n')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.flag_rounded), findsNWidgets(2));
    });

    testWidgets('the player: skip, pause and speed', (tester) async {
      fakes.store.saved = [rec()];
      await openRecording(tester);
      expect(find.byTooltip('Back 10 seconds'), findsNothing);

      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back 10 seconds'), findsOneWidget);

      fakes.playback.positionNotifier.value = const Duration(seconds: 55);
      await tester.pump();
      await tester.tap(find.byTooltip('Forward 10 seconds'));
      await tester.pump();
      fakes.playback.positionNotifier.value = const Duration(seconds: 3);
      await tester.pump();
      await tester.tap(find.byTooltip('Back 10 seconds'));
      await tester.pump();
      expect(fakes.playback.seeks, const [Duration(minutes: 1), Duration.zero]);

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(fakes.playback.playing.value, isFalse);
      await tester.tap(find.byTooltip('Resume'));
      await tester.pump();
      expect(fakes.playback.playing.value, isTrue);

      expect(find.text('1×'), findsOneWidget);
      await tester.tap(find.text('1×'));
      await tester.pumpAndSettle();
      expect(find.text('1.25×'), findsOneWidget);
      expect(fakes.playback.speed, 1.25);
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.playbackSpeed, 1.25);
    });

    testWidgets('the speed picked last time is used again', (tester) async {
      fakes.settings.saved = const AppSettings(
        onboardingDone: true,
        playbackSpeed: 1.5,
      );
      fakes.store.saved = [rec()];
      await openRecording(tester);
      expect(fakes.playback.speed, 1.5);
    });

    test('speed labels', () {
      expect(AppSettings.fromJson(const {'playbackSpeed': 3}).playbackSpeed, 1);
      expect(
        AppSettings.fromJson(const {'playbackSpeed': 0.75}).playbackSpeed,
        0.75,
      );
    });
  });
}
