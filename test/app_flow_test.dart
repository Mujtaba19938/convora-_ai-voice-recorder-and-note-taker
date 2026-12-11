import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/home/home_screen.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openRecorder(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pumpAndSettle();
  }

  setUp(() => fakes = Fakes());

  test('greeting follows the time of day', () {
    final l = lookupAppLocalizations(const Locale('en'));
    expect(HomeTab.greetingFor(l, DateTime(2026, 1, 1, 8)), 'Good morning,');
    expect(HomeTab.greetingFor(l, DateTime(2026, 1, 1, 14)), 'Good afternoon,');
    expect(HomeTab.greetingFor(l, DateTime(2026, 1, 1, 21)), 'Good evening,');
  });

  testWidgets('home shows greeting, CTA and empty weekly activity', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Good evening,'), findsOneWidget);
    expect(find.text('Welcome to Convora'), findsOneWidget);
    expect(find.text('Tap to start'), findsOneWidget);
    expect(find.text('0m'), findsOneWidget);
  });

  testWidgets('record → pause → stop → save stores the audio file', (
    tester,
  ) async {
    await pumpApp(tester);
    await openRecorder(tester);

    expect(find.text('Recording'), findsOneWidget);
    expect(fakes.recorder.calls, ['start']);

    fakes.clock.advance(const Duration(minutes: 2, seconds: 30));
    fakes.recorder.emit(0.6);
    await tester.pump();
    expect(find.text('02:30'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Name This Recording'), findsOneWidget);
    expect(find.text('00:02:30'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Play preview'));
    await tester.pump();
    expect(fakes.playback.played, ['/fake/recording_1.m4a']);

    await tester.enterText(find.byType(TextField), 'Team standup');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('2m'), findsOneWidget);
    expect(fakes.store.saved.single.filePath, '/fake/recording_1.m4a');
    expect(fakes.store.saved.single.name, 'Team standup');

    // Saving starts transcription and summarizing on its own.
    expect(fakes.ai.calls, ['transcribe:/fake/recording_1.m4a', 'summarize']);
    expect(fakes.store.saved.single.summary?.title, 'Beta launch plan');

    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    // The name typed on the save sheet leads; the AI's title is under it.
    expect(find.text('Team standup'), findsOneWidget);
    expect(find.textContaining('Beta launch plan'), findsOneWidget);
    expect(find.text('Summary ready'), findsOneWidget);

    // Open the detail: summary first, transcript one tap away.
    await tester.tap(find.text('Team standup'));
    await tester.pumpAndSettle();
    expect(find.text('Key points'), findsOneWidget);
    expect(find.text('Beta ships Friday'), findsOneWidget);
    expect(find.text('Prepare release notes'), findsOneWidget);

    await tester.tap(find.text('Transcript').first);
    await tester.pumpAndSettle();
    expect(find.text('We agreed to ship the beta on Friday.'), findsOneWidget);
  });

  testWidgets('failed summary shows Try again, which recovers', (tester) async {
    fakes.ai.summarizeError = const AiServerFailure('Summary failed.');
    await pumpApp(tester);
    await openRecorder(tester);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    expect(find.text('AI failed'), findsOneWidget);

    await tester.tap(find.text('Recording Dec 8'));
    await tester.pumpAndSettle();
    expect(find.text('Summary failed.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Key points'), findsOneWidget);
    // The transcript was kept, so only the summary was retried.
    expect(
      fakes.ai.calls.where((c) => c.startsWith('transcribe')),
      hasLength(1),
    );
  });

  testWidgets('AI tab lists summaries under Summaries', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Record something'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Record'));
    await tester.pumpAndSettle();
    await openRecorder(tester);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Summaries'));
    await tester.pumpAndSettle();
    expect(find.text('Beta launch plan'), findsOneWidget);
    expect(
      find.text('The team agreed to ship the beta on Friday.'),
      findsOneWidget,
    );
  });

  testWidgets('cancel in the save sheet deletes the audio', (tester) async {
    await pumpApp(tester);
    await openRecorder(tester);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(fakes.store.saved, isEmpty);
    expect(fakes.store.deletedAudio, ['/fake/recording_1.m4a']);
    expect(find.text('Tap to start'), findsOneWidget);
  });

  testWidgets('closing the save sheet keeps the recording', (tester) async {
    await pumpApp(tester);
    await openRecorder(tester);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    expect(fakes.store.saved.single.name, 'Recording Dec 8');
    expect(find.text('Tap to start'), findsOneWidget);
  });

  testWidgets('denied mic shows the access card; Allow asks again', (
    tester,
  ) async {
    fakes = Fakes(permission: MicPermission.denied);
    await pumpApp(tester);
    await openRecorder(tester);

    expect(find.text('Microphone access needed'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);

    fakes.recorder.permission = MicPermission.granted;
    await tester.tap(find.text('Allow microphone'));
    await tester.pumpAndSettle();

    expect(find.text('Recording'), findsOneWidget);
    expect(fakes.recorder.calls, ['start']);
  });

  testWidgets('blocked mic offers Open settings', (tester) async {
    fakes = Fakes(permission: MicPermission.permanentlyDenied);
    await pumpApp(tester);
    await openRecorder(tester);

    expect(find.text('Microphone is turned off'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(fakes.recorder.calls, ['openSettings']);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Tap to start'), findsOneWidget);
  });

  testWidgets('back while recording cancels the take', (tester) async {
    await pumpApp(tester);
    await openRecorder(tester);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();

    expect(fakes.recorder.calls.last, 'cancel');
    expect(fakes.store.saved, isEmpty);
  });
}
