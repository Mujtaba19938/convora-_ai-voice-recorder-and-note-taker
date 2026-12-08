import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

export 'package:convora/core/audio/playback_service.dart'
    show FakePlaybackService;
export 'package:convora/features/library/recordings_repository.dart'
    show InMemoryRecordingsStore;
export 'package:convora/features/recording/recorder_service.dart'
    show FakeRecorderService, MicDevice, MicPermission;

/// Settable clock.
class FakeClock {
  new(this.now);

  DateTime now;

  void advance(Duration d) => now = now.add(d);

  DateTime call() => now;
}

/// Test doubles for every plugin-backed provider.
class Fakes {
  new({MicPermission permission = MicPermission.granted})
    : recorder = FakeRecorderService(permission: permission);

  final FakeRecorderService recorder;
  final clock = FakeClock(DateTime(2026, 12, 8, 21, 40));
  final store = InMemoryRecordingsStore();
  final playback = FakePlaybackService();

  List<Override> get overrides => [
    recorderServiceProvider.overrideWithValue(recorder),
    clockProvider.overrideWithValue(clock.call),
    recordingsStoreProvider.overrideWithValue(store),
    playbackServiceProvider.overrideWithValue(playback),
  ];
}
