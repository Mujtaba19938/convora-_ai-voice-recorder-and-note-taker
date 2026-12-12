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
    void turnOn() =>
        container.read(settingsProvider.notifier).setPhoneAudio(enabled: true);

    test('off by default: only the mic records', () async {
      await ctrl().start();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(state().phoneAudio, isFalse);
    });

    test(
      'on: phone audio records, and pause, resume and stop go to it',
      () async {
        turnOn();
        await ctrl().start();
        expect(state().status, RecordingStatus.recording);
        expect(state().phoneAudio, isTrue);
        expect(fakes.recorder.calls, isEmpty);
        // The mic permission is still asked for: the mic is mixed in.
        expect(fakes.recorder.permissionRequests, 1);

        ctrl()
          ..pause()
          ..resume();
        final done = await ctrl().stop();
        expect(done.path, '/fake/phone_audio.m4a');
        expect(fakes.phoneAudio.calls, ['start', 'pause', 'resume', 'stop']);
      },
    );

    test(
      'turned down on Android: the mic records and the switch turns off',
      () async {
        fakes.phoneAudio.decline = true;
        turnOn();
        await ctrl().start();
        expect(state().status, RecordingStatus.recording);
        expect(state().phoneAudio, isFalse);
        expect(state().phoneAudioDeclined, isTrue);
        expect(fakes.recorder.calls, ['start']);
        expect(container.read(settingsProvider).phoneAudio, isFalse);
      },
    );

    test('not supported: the mic records and the setting stays', () async {
      fakes.phoneAudio.supported = false;
      turnOn();
      await ctrl().start();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(state().phoneAudioDeclined, isFalse);
      expect(container.read(settingsProvider).phoneAudio, isTrue);
    });

    test(
      'switching while recording starts over with the other source',
      () async {
        await ctrl().start();
        await ctrl().setPhoneAudio(enabled: true);
        expect(fakes.recorder.calls, ['start', 'cancel']);
        expect(fakes.phoneAudio.calls, ['start']);
        expect(state().phoneAudio, isTrue);

        await ctrl().setPhoneAudio(enabled: false);
        expect(fakes.phoneAudio.calls, ['start', 'cancel']);
        expect(fakes.recorder.calls, ['start', 'cancel', 'start']);
        expect(state().phoneAudio, isFalse);
      },
    );

    test('switching before recording only changes the setting', () async {
      await ctrl().setPhoneAudio(enabled: true);
      expect(fakes.recorder.calls, isEmpty);
      expect(fakes.phoneAudio.calls, isEmpty);
      expect(container.read(settingsProvider).phoneAudio, isTrue);
    });
  });

  test('the setting survives a save and load', () {
    const settings = AppSettings(phoneAudio: true);
    expect(AppSettings.fromJson(settings.toJson()).phoneAudio, isTrue);
    expect(const AppSettings().phoneAudio, isFalse);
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

    testWidgets("hidden where phone audio can't be recorded", (tester) async {
      fakes.phoneAudio.supported = false;
      await pumpRecorder(tester);
      expect(find.text('Phone audio'), findsNothing);
    });

    testWidgets('turning it on explains it, then records phone audio', (
      tester,
    ) async {
      await pumpRecorder(tester);
      expect(fakes.recorder.calls, ['start']);

      await tester.tap(find.text('Phone audio'));
      await tester.pumpAndSettle();
      expect(find.text('Record phone audio too?'), findsOneWidget);
      expect(find.textContaining('WhatsApp, Zoom and Meet'), findsOneWidget);
      // Only a moment in, so nothing worth warning about is lost.
      expect(find.textContaining('will start over'), findsNothing);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start', 'cancel']);
      expect(fakes.phoneAudio.calls, ['start']);
      expect(find.bySemanticsLabel('Phone audio'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Phone audio')),
        isSemantics(isButton: true, hasToggledState: true, isToggled: true),
      );
    });

    testWidgets('cancel leaves the recording alone', (tester) async {
      await pumpRecorder(tester);
      await tester.tap(find.text('Phone audio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start']);
      expect(fakes.phoneAudio.calls, isEmpty);
    });

    testWidgets('turned down on Android: says only the mic is recording', (
      tester,
    ) async {
      fakes.phoneAudio.decline = true;
      await pumpRecorder(tester);
      await tester.tap(find.text('Phone audio'));
      await tester.pumpAndSettle();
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
