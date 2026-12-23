import 'dart:async';
import 'dart:io';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/catch_up.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/offline/clean_transcript.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/phone_speech.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  AiProcessor processor() => container.read(aiProcessorProvider.notifier);
  OfflineMode offline() => container.read(offlineModeProvider.notifier);
  OfflineState state() => container.read(offlineModeProvider);
  Recording byId(String id) => repo().byId(id)!;

  void start() {
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container
      ..read(recordingsProvider)
      // As the app does; without a listener it would hear of no changes.
      ..listen(offlineModeProvider, (_, _) {});
  }

  /// Offline mode turned on earlier, its download done.
  Future<void> startReady() async {
    fakes.speechModel.present = true;
    fakes.settings.saved = fakes.settings.saved.copyWith(offlineMode: true);
    start();
    await offline().ready;
  }

  String add(String name, {int hour = 9}) => repo().add(
    name: name,
    duration: const Duration(minutes: 3),
    filePath: '/$name.m4a',
    at: DateTime(2026, 12, 8, hour),
  );

  setUp(() {
    fakes = Fakes();
    fakes.speech.isSupported = true;
  });

  group('the download', () {
    test('turning it on downloads the model once', () async {
      start();
      expect(await offline().turnOn(), isTrue);
      await pumpEventQueue();
      expect(state().isReady, isTrue);
      expect(fakes.settings.saved.offlineMode, isTrue);

      offline().turnOff();
      expect(state().isReady, isFalse);
      await offline().turnOn();
      expect(state().isReady, isTrue);
      expect(fakes.speechModel.downloads, 1);
    });

    test('mobile data is asked about first', () async {
      fakes.speech.metered = true;
      start();
      expect(await offline().turnOn(), isFalse);
      expect(state().on, isFalse);
      expect(fakes.speechModel.downloads, 0);

      expect(await offline().turnOn(allowMetered: true), isTrue);
      await pumpEventQueue();
      expect(state().isReady, isTrue);
    });

    test('a phone with too little memory or space is told so', () async {
      fakes.speech.totalMemory = 2 * 1024 * 1024 * 1024;
      start();
      await offline().turnOn();
      expect(state().problem, OfflineProblem.phoneTooSmall);
      expect(state().on, isFalse);

      fakes.speech
        ..totalMemory = 8 * 1024 * 1024 * 1024
        ..freeSpace = 100;
      await offline().turnOn();
      expect(state().problem, OfflineProblem.noSpace);
      expect(fakes.speechModel.downloads, 0);
    });

    test('a cut-off download goes on when the app comes back, but not over '
        'mobile data', () async {
      start();
      fakes.speechModel.error = const HttpException('gone');
      fakes.speechModel.have = 1000;
      await offline().turnOn();
      await pumpEventQueue();
      expect(state().problem, OfflineProblem.connection);
      expect(state().bytes, 1000);
      expect(state().on, isTrue);

      fakes.speech.metered = true;
      await offline().resume();
      expect(fakes.speechModel.downloads, 1);

      fakes.speech.metered = false;
      await offline().resume();
      await pumpEventQueue();
      expect(state().isReady, isTrue);
    });

    test('turning it off stops the download, and on again goes on', () async {
      start();
      fakes.speechModel.gate = Completer();
      await offline().turnOn();
      fakes.speechModel.report!(5000);
      offline().turnOff();
      // Straight away, before the first one has stopped.
      final again = offline().turnOn();
      fakes.speechModel.gate = null;
      await again;
      await pumpEventQueue();
      expect(fakes.speechModel.downloads, 2);
      expect(state().isReady, isTrue);
    });

    test('deleting it frees the space and turns it off', () async {
      await startReady();
      await offline().delete();
      expect(fakes.speechModel.present, isFalse);
      expect(state().on, isFalse);
      expect(state().model, isNull);
      expect(fakes.settings.saved.offlineMode, isFalse);
    });

    testWidgets('shows a notification meanwhile', (tester) async {
      start();
      container.read(backgroundKeeperProvider);
      fakes.speechModel.gate = Completer();
      await offline().turnOn();
      fakes.speechModel.report!(fakes.speechModel.size ~/ 4);
      await tester.pump();
      expect(fakes.background.shown?.title, 'Downloading offline mode');
      expect(fakes.background.shown?.text, '25%');
      fakes.speechModel.gate!.complete();
      await tester.pump(BackgroundKeeper.linger + const Duration(seconds: 1));
      expect(fakes.background.shown, isNull);
    });
  });

  group('the plan', () {
    PlanInfo info(Plan plan) =>
        PlanInfo(plan: plan, limits: PlanLimits.of(plan));

    test('Free has no offline mode', () async {
      fakes.billing.plan = info(Plan.free);
      start();
      await container.read(planProvider.future);
      await offline().turnOn();
      expect(state().on, isFalse);
      expect(fakes.speechModel.downloads, 0);
    });

    test('going back to Free turns it off but keeps the download', () async {
      await startReady();
      await container.read(planProvider.future);
      expect(state().isReady, isTrue);
      fakes.billing.plan = info(Plan.free);
      await container.read(planProvider.notifier).refresh();
      await pumpEventQueue();
      expect(state().on, isFalse);
      expect(fakes.settings.saved.offlineMode, isFalse);
      expect(state().model, isNotNull);

      fakes.billing.plan = info(Plan.pro);
      await container.read(planProvider.notifier).refresh();
      await offline().turnOn();
      expect(state().isReady, isTrue);
      expect(fakes.speechModel.downloads, 0);
    });

    test("a plan that can't be looked up stops only the download", () async {
      fakes.billing.error = const BillingFailure('offline');
      await startReady();
      await container.read(planProvider.future);
      expect(container.read(knownPlanProvider), isNull);
      expect(state().isReady, isTrue);
      offline().turnOff();
      await offline().turnOn();
      expect(state().isReady, isTrue);

      await offline().delete();
      fakes.billing.error = const BillingFailure('offline');
      await offline().turnOn();
      expect(state().problem, OfflineProblem.planUnknown);
      expect(state().on, isFalse);
      // The next look finds it.
      await offline().turnOn();
      await pumpEventQueue();
      expect(state().isReady, isTrue);
    });
  });

  group('without internet', () {
    setUp(() => fakes.connection.isOnline = false);

    test('the phone transcribes, and the summary waits', () async {
      await startReady();
      final id = add('a');
      await processor().process(id, language: SpokenLanguage.urdu);
      expect(fakes.speech.heard, ['/a.m4a']);
      expect(fakes.speech.languages, ['ur']);
      expect(byId(id).transcript, 'Heard on the phone.');
      expect(byId(id).aiStatus, AiStatus.waiting);
      expect(fakes.ai.calls, isEmpty);
      expect(state().working, isEmpty);
      expect(state().lastRun?.sound, const Duration(minutes: 3));

      // Back online, only the summary is made.
      fakes.connection.isOnline = true;
      container.read(catchUpProvider);
      await container.read(catchUpProvider.notifier).run();
      expect(byId(id).aiStatus, AiStatus.done);
      expect(byId(id).summary, isNotNull);
      expect(fakes.ai.calls.where((c) => c.startsWith('transcribe')), isEmpty);
    });

    test('languages the model lost wait for the internet', () async {
      fakes.ai.transcribeError = const AiNetworkFailure();
      await startReady();
      final id = add('a');
      await processor().process(id, language: SpokenLanguage.arabic);
      expect(fakes.speech.heard, isEmpty);
      expect(byId(id).aiStatus, AiStatus.waiting);
      expect(processor().canTranscribeHere(byId(id)), isFalse);
      // Told that it was Urdu after all.
      await processor().redo(id, language: SpokenLanguage.urdu);
      expect(fakes.speech.languages, ['ur']);
    });

    test('in Arabic, the language has to be picked', () async {
      fakes.settings.saved = fakes.settings.saved.copyWith(
        appLanguage: AppLanguage.arabic,
      );
      await startReady();
      final id = add('a');
      expect(processor().canTranscribeHere(byId(id)), isFalse);
      container
          .read(settingsProvider.notifier)
          .setSpokenLanguage(SpokenLanguage.english);
      expect(processor().canTranscribeHere(byId(id)), isTrue);
    });

    test('with internet, the server is used as before', () async {
      fakes.connection.isOnline = true;
      await startReady();
      final id = add('a');
      await processor().process(id);
      expect(fakes.speech.heard, isEmpty);
      expect(byId(id).aiStatus, AiStatus.done);
    });

    test('off, a recording waits as before', () async {
      start();
      fakes.ai.transcribeError = const AiNetworkFailure();
      final id = add('a');
      await processor().process(id);
      expect(byId(id).aiStatus, AiStatus.waiting);
      expect(fakes.speech.heard, isEmpty);
    });

    test('ones already waiting are transcribed once it is ready', () async {
      start();
      container.read(catchUpProvider);
      final ids = [add('late', hour: 11), add('early', hour: 8)];
      for (final id in ids) {
        fakes.ai.transcribeError = const AiNetworkFailure();
        await processor().process(id);
      }
      await offline().turnOn();
      await pumpEventQueue(times: 50);
      expect(fakes.speech.heard, ['/early.m4a', '/late.m4a']);
      for (final id in ids) {
        expect(byId(id).transcript, isNotNull);
        expect(byId(id).aiStatus, AiStatus.waiting);
      }
    });

    test('one the phone fails at is left for the internet', () async {
      await startReady();
      fakes.speech.error = const SpeechException(SpeechError.failed);
      final id = add('a');
      await processor().process(id);
      expect(byId(id).aiStatus, AiStatus.waiting);
      expect(byId(id).transcript, isNull);

      container.read(catchUpProvider);
      await container.read(catchUpProvider.notifier).run();
      await container.read(catchUpProvider.notifier).run();
      expect(fakes.speech.heard, hasLength(1));

      fakes.connection.isOnline = true;
      await container.read(catchUpProvider.notifier).run();
      expect(byId(id).aiStatus, AiStatus.done);
    });

    test('too little free memory leaves it for the internet', () async {
      fakes.speech.freeMemory = 200 * 1024 * 1024;
      await startReady();
      final id = add('a');
      await processor().process(id);
      expect(fakes.speech.heard, isEmpty);
      expect(byId(id).aiStatus, AiStatus.waiting);
    });

    test('silence says so instead of waiting', () async {
      await startReady();
      fakes.speech.transcript = '';
      final id = add('a');
      await processor().process(id);
      expect(byId(id).aiStatus, AiStatus.failed);
      expect(byId(id).aiError, contains('speech'));
    });

    test('deleting the recording stops the work', () async {
      await startReady();
      fakes.speech.gate = Completer();
      final id = add('a');
      final work = processor().process(id);
      await pumpEventQueue();
      expect(state().working, {id: 0});
      repo().remove(id);
      await work;
      expect(state().working, isEmpty);
    });

    test('two at once take turns', () async {
      await startReady();
      final gate = fakes.speech.gate = Completer();
      final a = processor().process(add('a'));
      final b = processor().process(add('b', hour: 10));
      await pumpEventQueue();
      expect(fakes.speech.heard, ['/a.m4a']);
      expect(state().working, hasLength(2));
      gate.complete();
      await Future.wait([a, b]);
      expect(fakes.speech.heard, ['/a.m4a', '/b.m4a']);
    });

    test('turning it off midway leaves the recording waiting', () async {
      await startReady();
      fakes.speech.gate = Completer();
      final id = add('a');
      final work = processor().process(id);
      await pumpEventQueue();
      offline().turnOff();
      await work;
      expect(byId(id).aiStatus, AiStatus.waiting);
      expect(processor().canTranscribeHere(byId(id)), isFalse);
    });

    test('transcribing again works here, but never drops a summary', () async {
      await startReady();
      final id = add('a');
      await processor().process(id);
      await processor().redo(id, language: SpokenLanguage.urdu);
      expect(fakes.speech.languages, [null, 'ur']);

      repo().update(id, (r) => r.copyWith(summary: fakes.ai.summary));
      await expectLater(processor().redo(id), throwsA(isA<AiNetworkFailure>()));
      expect(byId(id).summary, isNotNull);
    });

    testWidgets('progress shows in the notification', (tester) async {
      await startReady();
      container.read(backgroundKeeperProvider);
      fakes.speech.gate = Completer();
      final work = processor().process(add('Standup'));
      await tester.pump();
      fakes.speech.report!(42);
      await tester.pump();
      expect(fakes.background.shown?.title, 'Transcribing');
      expect(fakes.background.shown?.text, 'Standup · 42%');
      fakes.speech.gate!.complete();
      await work;
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('in the app', () {
    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('is turned on in Settings, asking about mobile data', (
      tester,
    ) async {
      fakes.speech.metered = true;
      await pumpApp(tester);
      await tester.tap(find.text('Transcribe without internet'));
      await tester.pumpAndSettle();
      expect(find.text('Use mobile data?'), findsOneWidget);
      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ready. Urdu and English'), findsOneWidget);

      await tester.tap(find.text('Delete the download'));
      await tester.pumpAndSettle();
      expect(find.textContaining('One download of 474 MB'), findsOneWidget);
      expect(find.text('Delete the download'), findsNothing);
    });

    testWidgets('on Free leads to the plans', (tester) async {
      fakes.billing.plan = PlanInfo.free();
      await pumpApp(tester);
      expect(find.textContaining('Part of Pro and Ultra'), findsOneWidget);
      await tester.tap(find.text('Transcribe without internet'));
      await tester.pumpAndSettle();
      expect(
        find.text('Transcribing without internet, on your phone'),
        findsNWidgets(2),
      );
    });

    testWidgets("isn't offered where it can't work", (tester) async {
      fakes.speech.isSupported = false;
      await pumpApp(tester);
      expect(find.text('Offline mode'), findsNothing);
    });
  });

  test('made-up music and repeated lines are dropped', () {
    TranscriptSegment line(int at, String text) => TranscriptSegment(
      start: Duration(seconds: at),
      end: Duration(seconds: at + 1),
      text: text,
    );
    final clean = cleanTranscript([
      line(0, '[موسیقی]'),
      line(1, 'السلام علیکم'),
      line(2, '♪'),
      for (var i = 3; i < 9; i++) line(i, 'شکریہ۔'),
      line(9, 'Music is my job.'),
    ]);
    expect(clean.text, 'السلام علیکم شکریہ۔ شکریہ۔ Music is my job.');
    expect(clean.segments, hasLength(4));
  });
}
