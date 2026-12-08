import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plays one saved recording at a time.
abstract interface class PlaybackService {
  /// Path (or URL) of what is playing now, or null when idle.
  ValueListenable<String?> get current;

  Future<void> play(String path);
  Future<void> stop();
  Future<void> dispose();
}

class AudioPlayersPlaybackService implements PlaybackService {
  new() {
    _done = _player.onPlayerComplete.listen((_) => _current.value = null);
  }

  final _player = AudioPlayer();
  final _current = ValueNotifier<String?>(null);
  late final StreamSubscription<void> _done;

  @override
  ValueListenable<String?> get current => _current;

  @override
  Future<void> play(String path) async {
    await _player.stop();
    final isUrl = path.startsWith('blob:') || path.startsWith('http');
    await _player.play(isUrl ? UrlSource(path) : DeviceFileSource(path));
    _current.value = path;
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _current.value = null;
  }

  @override
  Future<void> dispose() async {
    await _done.cancel();
    await _player.dispose();
    _current.dispose();
  }
}

/// Test double that records what was played.
class FakePlaybackService implements PlaybackService {
  final _current = ValueNotifier<String?>(null);
  final played = <String>[];

  @override
  ValueListenable<String?> get current => _current;

  @override
  Future<void> play(String path) async {
    played.add(path);
    _current.value = path;
  }

  @override
  Future<void> stop() async => _current.value = null;

  @override
  Future<void> dispose() async {}
}

final playbackServiceProvider = Provider<PlaybackService>((ref) {
  final service = AudioPlayersPlaybackService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
