import 'package:convora/app.dart';
import 'package:convora/features/recording/phone_audio.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Fakes fakes;

  setUp(() => fakes = Fakes()..phoneAudio.supported = true);

  group('controller', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: fakes.overrides)
        ..listen(recordingControllerProvider, (_, _) {});
      addTearDown(container.dispose);
    });

    RecordingController ctrl() =>
        container.read(recordingControllerProvider.notifier);
    RecordingState state() => container.read(recordingControllerProvider);
    void pick(RecordSource source) =>
        container.read(settingsProvider.notifier).setRecordSource(source);
    RecordSource saved() => container.read(settingsProvider).recordSource;

    test('the mic by default', () async {
      await ctrl().start();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(state().source, RecordSource.mic);
    });

    test('phone + mic: the capture mixes in the mic, and pause, resume and '
        'stop go to it', () async {
      pick(RecordSource.phoneAndMic);
      await ctrl().start();
      expect(state().status, RecordingStatus.recording);
      expect(state().source, RecordSource.phoneAndMic);
      expect(fakes.phoneAudio.startedWithMic, [true]);
      expect(fakes.recorder.calls, isEmpty);
      // Android needs the mic permission for playback capture too.
      expect(fakes.recorder.permissionRequests, 1);

      ctrl()
        ..pause()
        ..resume();
      final done = await ctrl().stop();
      expect(done.path, '/fake/phone_audio.m4a');
      expect(fakes.phoneAudio.calls, ['start', 'pause', 'resume', 'stop']);
    });

    test('phone only: the capture leaves the mic out', () async {
      pick(RecordSource.phone);
      await ctrl().start();
      expect(state().source, RecordSource.phone);
      expect(fakes.phoneAudio.startedWithMic, [false]);
      expect(fakes.recorder.calls, isEmpty);
    });

    for (final source in [RecordSource.phone, RecordSource.phoneAndMic]) {
      test('${source.name} turned down on Android: the mic records', () async {
        fakes.phoneAudio.decline = true;
        pick(source);
        await ctrl().start();
        expect(state().status, RecordingStatus.recording);
        expect(state().source, RecordSource.mic);
        expect(state().phoneAudioDeclined, isTrue);
        expect(fakes.recorder.calls, ['start']);
        expect(saved(), RecordSource.mic);
      });
    }

    test('not supported: the mic records and the setting stays', () async {
      fakes.phoneAudio.supported = false;
      pick(RecordSource.phone);
      await ctrl().start();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(state().phoneAudioDeclined, isFalse);
      expect(saved(), RecordSource.phone);
    });

    test('switching while recording starts over each time', () async {
      await ctrl().start();
      await ctrl().setSource(RecordSource.phoneAndMic);
      expect(fakes.recorder.calls, ['start', 'cancel']);
      expect(state().source, RecordSource.phoneAndMic);

      await ctrl().setSource(RecordSource.phone);
      expect(fakes.phoneAudio.calls, ['start', 'cancel', 'start']);
      expect(fakes.phoneAudio.startedWithMic, [true, false]);
      expect(state().source, RecordSource.phone);

      await ctrl().setSource(RecordSource.mic);
      expect(fakes.phoneAudio.calls, ['start', 'cancel', 'start', 'cancel']);
      expect(fakes.recorder.calls, ['start', 'cancel', 'start']);
      expect(state().source, RecordSource.mic);
    });

    test(
      'Phone + mic: mute leaves the mic out and resets on start over',
      () async {
        pick(RecordSource.phoneAndMic);
        await ctrl().start();
        ctrl().toggleMicMuted();
        await pumpEventQueue();
        expect(state().micMuted, isTrue);
        ctrl().toggleMicMuted();
        await pumpEventQueue();
        expect(state().micMuted, isFalse);
        expect(fakes.phoneAudio.calls, ['start', 'mute', 'unmute']);

        ctrl().toggleMicMuted();
        await ctrl().setSource(RecordSource.phoneAndMic);
        expect(state().micMuted, isFalse);
      },
    );

    test('mute does nothing without a mic in the phone recording', () async {
      pick(RecordSource.phone);
      await ctrl().start();
      ctrl().toggleMicMuted();
      expect(state().micMuted, isFalse);
      expect(fakes.phoneAudio.calls, ['start']);
    });

    test('switching before recording only changes the setting', () async {
      await ctrl().setSource(RecordSource.phone);
      expect(fakes.recorder.calls, isEmpty);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(saved(), RecordSource.phone);
    });
  });

  test('the setting survives a save and load', () {
    for (final source in RecordSource.values) {
      final settings = AppSettings(recordSource: source);
      expect(AppSettings.fromJson(settings.toJson()).recordSource, source);
    }
    expect(const AppSettings().recordSource, RecordSource.mic);
  });

  test("1.4.0's Phone audio switch becomes Phone + mic", () {
    expect(
      AppSettings.fromJson(const {'phoneAudio': true}).recordSource,
      RecordSource.phoneAndMic,
    );
    expect(
      AppSettings.fromJson(const {'phoneAudio': false}).recordSource,
      RecordSource.mic,
    );
  });

  test('levelFromPeak maps a linear peak onto the waveform', () {
    expect(levelFromPeak(0), 0);
    expect(levelFromPeak(1), 1);
    expect(levelFromPeak(0.01), closeTo(0.2, 0.001)); // -40 dBFS
  });

  group('ChannelPhoneAudioRecorder', () {
    const channel = MethodChannel('test/phone_audio');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('asks Android whether it is supported, once', () async {
      var asked = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked++;
        return call.method == 'supported';
      });
      final recorder = ChannelPhoneAudioRecorder(
        FakeRecorderService(),
        channel: channel,
      );
      expect(await recorder.isSupported(), isTrue);
      expect(await recorder.isSupported(), isTrue);
      expect(asked, 1);
      recorder.dispose();
    });

    test('is not supported without the native side', () async {
      final recorder = ChannelPhoneAudioRecorder(
        FakeRecorderService(),
        channel: channel,
      );
      expect(await recorder.isSupported(), isFalse);
      recorder.dispose();
    });

    test('stop returns the file Android wrote', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'stop' ? '/data/rec.m4a' : null,
      );
      final recorder = ChannelPhoneAudioRecorder(
        FakeRecorderService(),
        channel: channel,
      );
      expect(await recorder.stop(), '/data/rec.m4a');
      recorder.dispose();
    });
  });

  group('recording screen', () {
    Future<void> pumpRecorder(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/record';
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String option) async {
      await tester.tap(find.text('Mic'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    testWidgets("hidden where phone audio can't be recorded", (tester) async {
      fakes.phoneAudio.supported = false;
      await pumpRecorder(tester);
      expect(find.byTooltip('Record from: Mic'), findsNothing);
    });

    testWidgets('offers the three sources, each explained', (tester) async {
      await pumpRecorder(tester);
      await tester.tap(find.byTooltip('Record from: Mic'));
      await tester.pumpAndSettle();
      expect(find.text('Your voice and the room'), findsOneWidget);
      expect(
        find.text('What the phone plays, plus your voice'),
        findsOneWidget,
      );
      expect(
        find.text('Only what the phone plays, like a screen recording'),
        findsOneWidget,
      );
    });

    testWidgets('phone only: explains it, then records without the mic', (
      tester,
    ) async {
      await pumpRecorder(tester);
      expect(fakes.recorder.calls, ['start']);

      await choose(tester, 'Phone only');
      expect(find.text('Record only phone audio?'), findsOneWidget);
      expect(find.textContaining('Nothing from the room'), findsOneWidget);
      expect(find.textContaining('WhatsApp, Zoom and Meet'), findsOneWidget);
      // Only a moment in, so nothing worth warning about is lost.
      expect(find.textContaining('will start over'), findsNothing);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start', 'cancel']);
      expect(fakes.phoneAudio.startedWithMic, [false]);
      expect(find.byTooltip('Record from: Phone only'), findsOneWidget);
    });

    testWidgets('phone + mic: records the phone with the mic', (tester) async {
      await pumpRecorder(tester);
      await choose(tester, 'Phone + mic');
      expect(find.text('Record phone audio too?'), findsOneWidget);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(fakes.phoneAudio.startedWithMic, [true]);
    });

    testWidgets('Mute mic shows only in Phone + mic', (tester) async {
      await pumpRecorder(tester);
      expect(find.text('Mute mic'), findsNothing);
      await choose(tester, 'Phone + mic');
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mute mic'));
      await tester.pumpAndSettle();
      expect(find.text('Unmute mic'), findsOneWidget);
      expect(fakes.phoneAudio.calls, ['start', 'mute']);
    });

    testWidgets('a call or meeting shows why it may record silence', (
      tester,
    ) async {
      await pumpRecorder(tester);
      expect(find.textContaining('A call or meeting is on'), findsNothing);
      fakes.calls.active = true;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.textContaining('A call or meeting is on'), findsOneWidget);
      fakes.calls.active = false;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.textContaining('A call or meeting is on'), findsNothing);
    });

    testWidgets("the source notes don't suggest speakerphone", (tester) async {
      await pumpRecorder(tester);
      await choose(tester, 'Phone + mic');
      expect(find.textContaining('on speaker'), findsNothing);
      expect(find.textContaining('share the file to Convora'), findsOneWidget);
    });

    testWidgets('cancel leaves the recording alone', (tester) async {
      await pumpRecorder(tester);
      await choose(tester, 'Phone only');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(find.byTooltip('Record from: Mic'), findsOneWidget);
    });

    testWidgets('turned down on Android: says only the mic is recording', (
      tester,
    ) async {
      fakes.phoneAudio.decline = true;
      await pumpRecorder(tester);
      await choose(tester, 'Phone only');
      await tester.tap(find.text('Turn on'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Recording your mic only'), findsOneWidget);
      expect(fakes.recorder.calls, ['start', 'cancel', 'start']);
      // Let the toast go away.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });
}
