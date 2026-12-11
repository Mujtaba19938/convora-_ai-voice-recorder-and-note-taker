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

  /// How long [current] is, once known; zero before that.
  ValueListenable<Duration> get duration;

  /// Whether [current] is playing rather than paused.
  ValueListenable<bool> get playing;

  /// The speed everything plays at; 1 is normal.
  double get speed;

  /// Plays [path], starting [from] into it.
  Future<void> play(String path, {Duration from = Duration.zero});
  Future<void> pause();
  Future<void> resume();

  /// Moves within [current], kept between its start and end.
  Future<void> seek(Duration to);

  /// Changes the speed now and for what plays next.
  Future<void> setSpeed(double speed);
  Future<void> stop();
  Future<void> dispose();
}

class AudioPlayersPlaybackService implements PlaybackService {
  new() {
    _done = _player.onPlayerComplete.listen((_) {
      _current.value = null;
      _playing.value = false;
      _position.value = Duration.zero;
    });
    _moved = _player.onPositionChanged.listen((at) => _position.value = at);
    _length = _player.onDurationChanged.listen((d) => _duration.value = d);
  }

  final _player = AudioPlayer();
  final _current = ValueNotifier<String?>(null);
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  late final StreamSubscription<void> _done;
  late final StreamSubscription<Duration> _moved;
  late final StreamSubscription<Duration> _length;
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  double _speed = 1;

  @override
  ValueListenable<String?> get current => _current;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  ValueListenable<Duration> get duration => _duration;

  @override
  ValueListenable<bool> get playing => _playing;

  @override
  double get speed => _speed;

  @override
  Future<void> play(String path, {Duration from = Duration.zero}) async {
    await _player.stop();
    final isUrl = path.startsWith('blob:') || path.startsWith('http');
    _position.value = from;
    _duration.value = Duration.zero;
    await _player.play(
      isUrl ? UrlSource(path) : DeviceFileSource(path),
      position: from > Duration.zero ? from : null,
    );
    if (_speed != 1) await _player.setPlaybackRate(_speed);
    _current.value = path;
    _playing.value = true;
  }

  @override
  Future<void> pause() async {
    if (_current.value == null) return;
    await _player.pause();
    _playing.value = false;
  }

  @override
  Future<void> resume() async {
    if (_current.value == null) return;
    await _player.resume();
    _playing.value = true;
  }

  @override
  Future<void> seek(Duration to) async {
    if (_current.value == null) return;
    final end = _duration.value;
    final at = to < Duration.zero
        ? Duration.zero
        : (end > Duration.zero && to > end ? end : to);
    _position.value = at;
    await _player.seek(at);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    if (_current.value != null) await _player.setPlaybackRate(speed);
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _current.value = null;
    _playing.value = false;
    _position.value = Duration.zero;
  }

  @override
  Future<void> dispose() async {
    await _done.cancel();
    await _moved.cancel();
    await _length.cancel();
    _position.dispose();
    _duration.dispose();
    _playing.dispose();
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

  /// Set by tests: how long what's playing is.
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(
    const Duration(minutes: 1),
  );

  final ValueNotifier<bool> _playing = ValueNotifier(false);

  /// Every speed set, in order.
  final speeds = <double>[];

  /// Every seek, in order, as clamped.
  final seeks = <Duration>[];

  double _speed = 1;

  @override
  ValueListenable<String?> get current => _current;

  @override
  ValueListenable<Duration> get position => positionNotifier;

  @override
  ValueListenable<Duration> get duration => durationNotifier;

  @override
  ValueListenable<bool> get playing => _playing;

  @override
  double get speed => _speed;

  @override
  Future<void> play(String path, {Duration from = Duration.zero}) async {
    played.add(path);
    startedAt.add(from);
    positionNotifier.value = from;
    _current.value = path;
    _playing.value = true;
  }

  @override
  Future<void> pause() async => _playing.value = false;

  @override
  Future<void> resume() async => _playing.value = true;

  @override
  Future<void> seek(Duration to) async {
    final end = durationNotifier.value;
    final at = to < Duration.zero ? Duration.zero : (to > end ? end : to);
    seeks.add(at);
    positionNotifier.value = at;
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    speeds.add(speed);
  }

  @override
  Future<void> stop() async {
    _current.value = null;
    _playing.value = false;
  }

  @override
  Future<void> dispose() async {}
}

final playbackServiceProvider = Provider<PlaybackService>((ref) {
  final service = AudioPlayersPlaybackService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
