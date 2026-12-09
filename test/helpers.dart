import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

export 'package:convora/core/audio/playback_service.dart'
    show FakePlaybackService;
export 'package:convora/features/ai/ai_service.dart' show FakeAiService;
export 'package:convora/features/library/recordings_repository.dart'
    show InMemoryRecordingsStore;
export 'package:convora/features/recording/recorder_service.dart'
    show FakeRecorderService, MicDevice, MicPermission;
export 'package:convora/features/settings/settings_repository.dart'
    show InMemorySettingsStore;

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
  final ai = FakeAiService();
  final settings = InMemorySettingsStore();

  List<Override> get overrides => [
    recorderServiceProvider.overrideWithValue(recorder),
    clockProvider.overrideWithValue(clock.call),
    recordingsStoreProvider.overrideWithValue(store),
    playbackServiceProvider.overrideWithValue(playback),
    aiServiceProvider.overrideWithValue(ai),
    settingsStoreProvider.overrideWithValue(settings),
  ];
}
