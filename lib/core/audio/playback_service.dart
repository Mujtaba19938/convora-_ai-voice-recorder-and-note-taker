import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plays one saved recording at a time.
abstract interface class PlaybackService {
  /// Path (or URL) of what is playing now, or null when idle.
  ValueListenable<String?> get current;

  /// How far into [current] playback is.
  ValueListenable<Duration> get position;

  /// Plays [path], starting [from] into it.
  Future<void> play(String path, {Duration from = Duration.zero});
  Future<void> stop();
  Future<void> dispose();
}

class AudioPlayersPlaybackService implements PlaybackService {
  new() {
    _done = _player.onPlayerComplete.listen((_) {
      _current.value = null;
      _position.value = Duration.zero;
    });
    _moved = _player.onPositionChanged.listen((at) => _position.value = at);
  }

  final _player = AudioPlayer();
  final _current = ValueNotifier<String?>(null);
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  late final StreamSubscription<void> _done;
  late final StreamSubscription<Duration> _moved;

  @override
  ValueListenable<String?> get current => _current;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  Future<void> play(String path, {Duration from = Duration.zero}) async {
    await _player.stop();
    final isUrl = path.startsWith('blob:') || path.startsWith('http');
    _position.value = from;
    await _player.play(
      isUrl ? UrlSource(path) : DeviceFileSource(path),
      position: from > Duration.zero ? from : null,
    );
    _current.value = path;
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _current.value = null;
    _position.value = Duration.zero;
  }

  @override
  Future<void> dispose() async {
    await _done.cancel();
    await _moved.cancel();
    _position.dispose();
    await _player.dispose();
    _current.dispose();
  }
}

/// Test double that records what was played.
class FakePlaybackService implements PlaybackService {
  final _current = ValueNotifier<String?>(null);
  final played = <String>[];

  /// Where each play call started.
  final startedAt = <Duration>[];

  /// Set by tests to move playback along.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);

  @override
  ValueListenable<String?> get current => _current;

  @override
  ValueListenable<Duration> get position => positionNotifier;

  @override
  Future<void> play(String path, {Duration from = Duration.zero}) async {
    played.add(path);
    startedAt.add(from);
    positionNotifier.value = from;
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
