import 'package:convora/app.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/features/recording/phone_audio.dart';
import 'package:convora/features/recording/record_source_sheet.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

    test('phone only: length and marks follow the file once silences are '
        'left out', () async {
      pick(RecordSource.phone);
      await ctrl().start();
      fakes.clock.advance(const Duration(seconds: 10));
      ctrl().mark(); // 10 s, after the 7 s gap at the start
      fakes.clock.advance(const Duration(seconds: 27));
      fakes.phoneAudio.gaps = const [
        (at: Duration.zero, length: Duration(seconds: 7)),
        (at: Duration(seconds: 32), length: Duration(seconds: 5)),
      ];
      final done = await ctrl().stop();
      expect(done.duration, const Duration(seconds: 25));
      expect(done.marks, [const Duration(seconds: 3)]);
    });

    test('phone + mic keeps every second, so nothing moves', () async {
      pick(RecordSource.phoneAndMic);
      await ctrl().start();
      fakes.clock.advance(const Duration(seconds: 12));
      fakes.phoneAudio.gaps = const [
        (at: Duration.zero, length: Duration(seconds: 7)),
      ];
      final done = await ctrl().stop();
      expect(done.duration, const Duration(seconds: 12));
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
        await ctrl().setSource(RecordSource.phoneAndMic, force: true);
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

    test('Phone + mic reduces room noise unless turned off', () async {
      pick(RecordSource.phoneAndMic);
      await ctrl().start();
      expect(fakes.phoneAudio.startedWithGate, [true]);
      container
          .read(settingsProvider.notifier)
          .setReduceRoomNoise(enabled: false);
      await ctrl().setSource(RecordSource.phoneAndMic, force: true);
      expect(fakes.phoneAudio.startedWithGate, [true, false]);
    });

    test('picking the same source again changes nothing', () async {
      await ctrl().start();
      await ctrl().setSource(RecordSource.mic);
      expect(fakes.recorder.calls, ['start']);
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
    const saved = AppSettings(reduceRoomNoise: false, recordSourceChosen: true);
    final back = AppSettings.fromJson(saved.toJson());
    expect(back.reduceRoomNoise, isFalse);
    expect(back.recordSourceChosen, isTrue);
    // Room noise is reduced, and the sheet not yet shown, until changed.
    expect(const AppSettings().reduceRoomNoise, isTrue);
    expect(const AppSettings().recordSourceChosen, isFalse);
  });

  test('the two switches map onto the three sources, never neither', () {
    expect(sourceFor(phone: false, mic: true), RecordSource.mic);
    expect(sourceFor(phone: true, mic: true), RecordSource.phoneAndMic);
    expect(sourceFor(phone: true, mic: false), RecordSource.phone);
    expect(sourceFor(phone: false, mic: false), RecordSource.mic);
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

  group('fileTime', () {
    const gaps = [
      (at: Duration(seconds: 2), length: Duration(seconds: 3)),
      (at: Duration(seconds: 10), length: Duration(seconds: 4)),
    ];
    Duration t(int s) => fileTime(Duration(seconds: s), gaps);

    test('before, inside and after the gaps', () {
      expect(t(1), const Duration(seconds: 1));
      expect(t(2), const Duration(seconds: 2));
      expect(t(4), const Duration(seconds: 2)); // inside: where the gap was
      expect(t(5), const Duration(seconds: 2));
      expect(t(8), const Duration(seconds: 5));
      expect(t(12), const Duration(seconds: 7));
      expect(t(20), const Duration(seconds: 13));
    });

    test('no gaps changes nothing', () {
      expect(
        fileTime(const Duration(seconds: 9), const []),
        const Duration(seconds: 9),
      );
    });
  });

  group('recording screen', () {
    Future<void> pumpRecorder(WidgetTester tester, {bool chosen = true}) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/record';
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      if (chosen) {
        fakes.settings.saved = fakes.settings.saved.copyWith(
          recordSourceChosen: true,
        );
      }
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      if (chosen) {
        await tester.pumpAndSettle();
      } else {
        // Nothing records behind the first-time sheet, so the screen's
        // "getting ready" spinner keeps turning: pump, don't settle.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    Finder switchFor(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byWidgetPredicate((w) => w is GlassSwitchTile),
    );

    // Not pumpAndSettle: once there's sound, the glow never stands still.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> openSheet(WidgetTester tester, String current) async {
      await tester.tap(find.byTooltip('Record from: $current'));
      await settle(tester);
    }

    Future<void> toggle(WidgetTester tester, String title) async {
      await tester.tap(switchFor(title));
      await settle(tester);
    }

    Future<void> press(WidgetTester tester, String button) async {
      await tester.tap(find.widgetWithText(FilledButton, button));
      await tester.pumpAndSettle();
    }

    bool isOn(WidgetTester tester, String title) =>
        tester.widget<GlassSwitchTile>(switchFor(title)).value;

    testWidgets("hidden where phone audio can't be recorded", (tester) async {
      fakes.phoneAudio.supported = false;
      await pumpRecorder(tester, chosen: false);
      expect(find.byTooltip('Record from: Mic'), findsNothing);
      // No sheet either, and recording starts straight away.
      expect(find.text('Record phone audio'), findsNothing);
      expect(fakes.recorder.calls, ['start']);
    });

    testWidgets('the first time, the sheet comes before recording starts', (
      tester,
    ) async {
      await pumpRecorder(tester, chosen: false);
      expect(find.text('Record phone audio'), findsOneWidget);
      expect(fakes.recorder.calls, isEmpty);
      expect(fakes.phoneAudio.calls, isEmpty);

      await tester.tap(switchFor('Record phone audio'));
      // The sheet slides open, then grows for the room-noise switch.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Start'));
      await tester.pumpAndSettle();
      expect(fakes.phoneAudio.startedWithMic, [true]);
      expect(fakes.phoneAudio.startedWithGate, [true]);
      expect(fakes.recorder.calls, isEmpty);
      expect(find.byTooltip('Record from: Phone + mic'), findsOneWidget);
    });

    testWidgets('only the first time', (tester) async {
      fakes.settings.saved = fakes.settings.saved.copyWith(
        recordSourceChosen: true,
      );
      await pumpRecorder(tester, chosen: false);
      expect(find.text('Record phone audio'), findsNothing);
      expect(fakes.recorder.calls, ['start']);
    });

    testWidgets('dismissing the first-time sheet records the mic', (
      tester,
    ) async {
      await pumpRecorder(tester, chosen: false);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(fakes.recorder.calls, ['start']);
      // Shown once: it doesn't come back.
      expect(fakes.settings.saved.recordSourceChosen, isTrue);
    });

    testWidgets('the chip opens two switches, mic on by default', (
      tester,
    ) async {
      await pumpRecorder(tester);
      await openSheet(tester, 'Mic');
      expect(isOn(tester, 'Record phone audio'), isFalse);
      expect(isOn(tester, 'Record microphone'), isTrue);
      // Room noise only matters with both on.
      expect(find.text('Reduce room noise'), findsNothing);
      expect(
        find.textContaining('Only the microphone records'),
        findsOneWidget,
      );
    });

    testWidgets('phone only: records without the mic', (tester) async {
      await pumpRecorder(tester);
      expect(fakes.recorder.calls, ['start']);
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      await toggle(tester, 'Record microphone');
      expect(find.textContaining('WhatsApp, Zoom and Meet'), findsOneWidget);
      expect(find.textContaining('“Start now”'), findsOneWidget);
      // Only a moment in, so nothing worth warning about is lost.
      expect(find.textContaining('will start over'), findsNothing);
      await press(tester, 'Start');
      expect(fakes.recorder.calls, ['start', 'cancel']);
      expect(fakes.phoneAudio.startedWithMic, [false]);
      expect(find.byTooltip('Record from: Phone only'), findsOneWidget);
    });

    testWidgets("can't turn both off", (tester) async {
      await pumpRecorder(tester);
      await openSheet(tester, 'Mic');
      // Turning the mic off with phone audio off turns phone audio on.
      await toggle(tester, 'Record microphone');
      expect(isOn(tester, 'Record phone audio'), isTrue);
      expect(isOn(tester, 'Record microphone'), isFalse);
      // And the other way round.
      await toggle(tester, 'Record phone audio');
      expect(isOn(tester, 'Record microphone'), isTrue);
      expect(isOn(tester, 'Record phone audio'), isFalse);
    });

    testWidgets('phone + mic: reduce room noise, on by default', (
      tester,
    ) async {
      await pumpRecorder(tester);
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      expect(isOn(tester, 'Reduce room noise'), isTrue);
      expect(find.text('Keeps the mic quiet until you speak.'), findsOneWidget);
      await toggle(tester, 'Reduce room noise');
      await press(tester, 'Start');
      expect(fakes.phoneAudio.startedWithMic, [true]);
      expect(fakes.phoneAudio.startedWithGate, [false]);
      expect(fakes.settings.saved.reduceRoomNoise, isFalse);
    });

    testWidgets('changing only room noise in phone + mic starts over', (
      tester,
    ) async {
      fakes.settings.saved = fakes.settings.saved.copyWith(
        recordSource: RecordSource.phoneAndMic,
      );
      await pumpRecorder(tester);
      expect(fakes.phoneAudio.startedWithGate, [true]);
      await openSheet(tester, 'Phone + mic');
      await toggle(tester, 'Reduce room noise');
      await press(tester, 'Start');
      expect(fakes.phoneAudio.startedWithGate, [true, false]);
    });

    testWidgets('a long recording warns, inside the sheet, that it starts '
        'over', (tester) async {
      await pumpRecorder(tester);
      fakes.clock.advance(const Duration(seconds: 6));
      // The elapsed time is read on the recorder's next level.
      fakes.recorder.emit(0.3);
      await tester.pump();
      await openSheet(tester, 'Mic');
      expect(find.textContaining('will start over'), findsNothing);
      await toggle(tester, 'Record phone audio');
      expect(find.textContaining('will start over'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Apply'), findsOneWidget);
    });

    testWidgets('Mute mic shows only in Phone + mic', (tester) async {
      await pumpRecorder(tester);
      expect(find.text('Mute mic'), findsNothing);
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      await press(tester, 'Start');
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

    testWidgets("the notes don't suggest speakerphone", (tester) async {
      await pumpRecorder(tester);
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      expect(find.textContaining('on speaker'), findsNothing);
      expect(find.textContaining('share the file to Convora'), findsOneWidget);
    });

    testWidgets('closing the sheet leaves the recording alone', (tester) async {
      await pumpRecorder(tester);
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      await tester.tapAt(const Offset(20, 20));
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
      await openSheet(tester, 'Mic');
      await toggle(tester, 'Record phone audio');
      await toggle(tester, 'Record microphone');
      await tester.tap(find.widgetWithText(FilledButton, 'Start'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Recording your mic only'), findsOneWidget);
      expect(fakes.recorder.calls, ['start', 'cancel', 'start']);
      // Let the toast go away.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });

  group('Settings "Record from" row', () {
    Future<void> pumpSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
    }

    Finder row() => find.widgetWithText(ListTile, 'Record from');

    testWidgets('is hidden where phone audio is not supported', (tester) async {
      fakes.phoneAudio.supported = false;
      await pumpSettings(tester);
      expect(row(), findsNothing);
    });

    testWidgets('shows the current choice and saves a new one', (tester) async {
      await pumpSettings(tester);
      expect(row(), findsOneWidget);
      expect(
        find.descendant(of: row(), matching: find.text('Mic')),
        findsOneWidget,
      );

      await tester.tap(row());
      await tester.pumpAndSettle();
      // Settings saves for the next recording; it doesn't start one.
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      expect(find.text('Start'), findsNothing);

      await tester.tap(
        find.ancestor(
          of: find.text('Record phone audio'),
          matching: find.byWidgetPredicate((w) => w is GlassSwitchTile),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final saved = fakes.settings.saved;
      expect(saved.recordSource, RecordSource.phoneAndMic);
      expect(saved.reduceRoomNoise, isTrue);
      expect(saved.recordSourceChosen, isTrue);
      expect(
        find.descendant(
          of: row(),
          matching: find.text('Phone + mic · Reduce room noise'),
        ),
        findsOneWidget,
      );
      // Nothing was recorded.
      expect(fakes.phoneAudio.startedWithGate, isEmpty);
    });

    testWidgets('closing the sheet changes nothing', (tester) async {
      await pumpSettings(tester);
      await tester.tap(row());
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.recordSource, RecordSource.mic);
      expect(fakes.settings.saved.recordSourceChosen, isFalse);
    });
  });
}
