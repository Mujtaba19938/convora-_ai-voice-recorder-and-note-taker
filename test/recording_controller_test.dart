import 'package:convora/features/recording/audio_level_source.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late ManualAudioLevelSource source;
  late FakeClock clock;
  late ProviderContainer container;

  setUp(() {
    source = ManualAudioLevelSource();
    clock = FakeClock(DateTime(2026, 12, 8, 20));
    container =
        ProviderContainer(
            overrides: [
              audioLevelSourceProvider.overrideWithValue(source),
              clockProvider.overrideWithValue(clock.call),
            ],
          )
          // Keep the autoDispose provider alive for the test.
          ..listen(recordingControllerProvider, (_, _) {});
  });

  tearDown(() => container.dispose());

  RecordingController ctrl() =>
      container.read(recordingControllerProvider.notifier);
  RecordingState state() => container.read(recordingControllerProvider);

  test('starts idle', () {
    expect(state().status, RecordingStatus.idle);
    expect(state().elapsed, Duration.zero);
  });

  test('start records levels and elapsed time from the clock', () {
    ctrl().start();
    expect(state().status, RecordingStatus.recording);

    clock.advance(const Duration(seconds: 3));
    source.emit(0.5);

    expect(state().levels, [0.5]);
    expect(state().elapsed, const Duration(seconds: 3));
  });

  test('pause freezes elapsed time and resume continues it', () async {
    ctrl().start();
    clock.advance(const Duration(seconds: 10));
    ctrl().pause();

    expect(state().status, RecordingStatus.paused);
    expect(state().elapsed, const Duration(seconds: 10));
    expect(source.isActive, isFalse);

    clock.advance(const Duration(minutes: 5)); // time while paused is ignored
    ctrl().resume();
    clock.advance(const Duration(seconds: 2));
    source.emit(0.2);

    expect(state().status, RecordingStatus.recording);
    expect(state().elapsed, const Duration(seconds: 12));
  });

  test('stop returns the total duration; reopen goes back to paused', () async {
    ctrl().start();
    clock.advance(const Duration(minutes: 12, seconds: 48));

    final total = ctrl().stop();

    expect(total, const Duration(minutes: 12, seconds: 48));
    expect(state().status, RecordingStatus.stopped);

    ctrl().reopen();
    expect(state().status, RecordingStatus.paused);
  });

  test('levels are capped', () {
    ctrl().start();
    for (var i = 0; i < RecordingState.maxLevels + 10; i++) {
      source.emit(0.1);
    }
    expect(state().levels.length, RecordingState.maxLevels);
  });

  test('discard resets the session', () async {
    ctrl().start();
    clock.advance(const Duration(seconds: 4));
    source.emit(0.4);
    ctrl().discard();

    expect(state().status, RecordingStatus.idle);
    expect(state().levels, isEmpty);
    expect(state().elapsed, Duration.zero);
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
