import 'package:convora/features/recording/recording_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  ProviderContainer makeContainer() {
    final c = ProviderContainer(overrides: fakes.overrides)
      // Keep the autoDispose provider alive for the test.
      ..listen(recordingControllerProvider, (_, _) {});
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    fakes = Fakes();
    container = makeContainer();
  });

  RecordingController ctrl() =>
      container.read(recordingControllerProvider.notifier);
  RecordingState state() => container.read(recordingControllerProvider);

  test('starts idle', () {
    expect(state().status, RecordingStatus.idle);
    expect(state().elapsed, Duration.zero);
  });

  group('permission', () {
    test('granted starts the recorder', () async {
      await ctrl().start();
      expect(state().status, RecordingStatus.recording);
      expect(fakes.recorder.calls, ['start']);
    });

    test('denied shows the denied state and never starts', () async {
      fakes.recorder.permission = MicPermission.denied;
      await ctrl().start();
      expect(state().status, RecordingStatus.permissionDenied);
      expect(fakes.recorder.calls, isEmpty);
    });

    test('permanently denied shows the blocked state', () async {
      fakes.recorder.permission = MicPermission.permanentlyDenied;
      await ctrl().start();
      expect(state().status, RecordingStatus.permissionBlocked);
      expect(fakes.recorder.calls, isEmpty);
    });

    test('retry after granting in settings starts recording', () async {
      fakes.recorder.permission = MicPermission.permanentlyDenied;
      await ctrl().start();
      fakes.recorder.permission = MicPermission.granted;
      await ctrl().retryIfBlocked();
      expect(state().status, RecordingStatus.recording);
      expect(fakes.recorder.permissionRequests, 2);
    });

    test('retryIfBlocked does nothing while recording', () async {
      await ctrl().start();
      await ctrl().retryIfBlocked();
      expect(fakes.recorder.calls, ['start']);
    });
  });

  test('levels and elapsed time come from the recorder and clock', () async {
    await ctrl().start();
    fakes.clock.advance(const Duration(seconds: 3));
    fakes.recorder.emit(0.5);

    expect(state().levels, [0.5]);
    expect(state().elapsed, const Duration(seconds: 3));
  });

  test('pause freezes elapsed time and resume continues it', () async {
    await ctrl().start();
    fakes.clock.advance(const Duration(seconds: 10));
    ctrl().pause();

    expect(state().status, RecordingStatus.paused);
    expect(state().elapsed, const Duration(seconds: 10));

    fakes.clock.advance(const Duration(minutes: 5)); // ignored while paused
    fakes.recorder.emit(0.9); // late level after pause is dropped
    expect(state().levels, isEmpty);

    ctrl().resume();
    fakes.clock.advance(const Duration(seconds: 2));
    fakes.recorder.emit(0.2);

    expect(state().status, RecordingStatus.recording);
    expect(state().elapsed, const Duration(seconds: 12));
    await pumpEventQueue();
    expect(fakes.recorder.calls, ['start', 'pause', 'resume']);
  });

  test('stop returns the file path and total duration', () async {
    await ctrl().start();
    fakes.clock.advance(const Duration(minutes: 12, seconds: 48));

    final finished = await ctrl().stop();

    expect(finished.duration, const Duration(minutes: 12, seconds: 48));
    expect(finished.path, '/fake/recording_1.m4a');
    expect(state().status, RecordingStatus.stopped);
    expect(fakes.recorder.calls.last, 'stop');
  });

  test('levels are capped', () async {
    await ctrl().start();
    for (var i = 0; i < RecordingState.maxLevels + 10; i++) {
      fakes.recorder.emit(0.1);
    }
    expect(state().levels.length, RecordingState.maxLevels);
  });

  test('discard cancels the recorder and resets', () async {
    await ctrl().start();
    fakes.clock.advance(const Duration(seconds: 4));
    fakes.recorder.emit(0.4);
    ctrl().discard();
    await pumpEventQueue();

    expect(state().status, RecordingStatus.idle);
    expect(state().levels, isEmpty);
    expect(fakes.recorder.calls.last, 'cancel');
  });

  test('disposing mid-recording cancels the recorder', () async {
    await ctrl().start();
    container.dispose();
    await pumpEventQueue();
    expect(fakes.recorder.calls.last, 'cancel');
  });

  test('selected device is passed to the recorder', () async {
    const mic = MicDevice(id: 'usb', label: 'USB mic');
    ctrl().selectDevice(mic);
    await ctrl().start();
    expect(fakes.recorder.startedWith, mic);
  });

  group('formatting', () {
    test('formatClock', () {
      expect(formatClock(const Duration(minutes: 12, seconds: 48)), '12:48');
      expect(formatClock(const Duration(seconds: 5)), '00:05');
    });

    test('formatLong', () {
      expect(formatLong(const Duration(minutes: 12, seconds: 48)), '00:12:48');
      expect(formatLong(const Duration(hours: 1, seconds: 1)), '01:00:01');
    });
  });
}
