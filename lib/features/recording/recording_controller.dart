import 'dart:async';

import 'package:convora/features/recording/audio_level_source.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum RecordingStatus { idle, recording, paused, stopped }

@immutable
class RecordingState {
  const new({
    this.status = RecordingStatus.idle,
    this.elapsed = Duration.zero,
    this.levels = const [],
  });

  final RecordingStatus status;
  final Duration elapsed;

  /// Most recent input levels, oldest first, capped at [maxLevels].
  final List<double> levels;

  static const int maxLevels = 240;

  bool get isRecording => status == RecordingStatus.recording;

  RecordingState copyWith({
    RecordingStatus? status,
    Duration? elapsed,
    List<double>? levels,
  }) {
    return RecordingState(
      status: status ?? this.status,
      elapsed: elapsed ?? this.elapsed,
      levels: levels ?? this.levels,
    );
  }
}

/// Drives a single recording session: timer, levels and pause/resume/stop.
class RecordingController extends Notifier<RecordingState> {
  StreamSubscription<double>? _sub;
  Duration _accumulated = Duration.zero;
  DateTime? _resumedAt;

  AudioLevelSource get _source => ref.read(audioLevelSourceProvider);
  DateTime _now() => ref.read(clockProvider)();

  @override
  RecordingState build() {
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return const RecordingState();
  }

  void start() {
    _accumulated = Duration.zero;
    state = const RecordingState();
    _resume();
  }

  // State changes are applied synchronously so the UI never waits on audio
  // teardown; the source is stopped in the background by [_halt].

  void pause() {
    if (state.status != RecordingStatus.recording) return;
    _bank();
    _halt();
    state = state.copyWith(
      status: RecordingStatus.paused,
      elapsed: _accumulated,
    );
  }

  void resume() {
    if (state.status != RecordingStatus.paused) return;
    _resume();
  }

  void togglePause() => state.isRecording ? pause() : resume();

  /// Stops capturing and returns the final duration.
  Duration stop() {
    if (state.isRecording) _bank();
    _halt();
    state = state.copyWith(
      status: RecordingStatus.stopped,
      elapsed: _accumulated,
    );
    return _accumulated;
  }

  /// Back to paused after the save sheet was dismissed without a decision.
  void reopen() {
    if (state.status == RecordingStatus.stopped) {
      state = state.copyWith(status: RecordingStatus.paused);
    }
  }

  void discard() {
    _halt();
    _accumulated = Duration.zero;
    state = const RecordingState();
  }

  void _resume() {
    _resumedAt = _now();
    state = state.copyWith(status: RecordingStatus.recording);
    _sub = _source.start().listen(_onLevel);
  }

  void _onLevel(double level) {
    final since = _resumedAt == null
        ? Duration.zero
        : _now().difference(_resumedAt!);
    final levels = [...state.levels, level];
    final overflow = levels.length - RecordingState.maxLevels;
    state = state.copyWith(
      elapsed: _accumulated + since,
      levels: overflow > 0 ? levels.sublist(overflow) : levels,
    );
  }

  void _bank() {
    if (_resumedAt != null) {
      _accumulated += _now().difference(_resumedAt!);
      _resumedAt = null;
    }
  }

  /// Detaches from the source immediately and stops it in the background.
  void _halt() {
    final sub = _sub;
    final source = _source; // read now: ref may be disposed later
    _sub = null;
    unawaited(sub?.cancel());
    unawaited(source.stop());
  }
}

final NotifierProvider<RecordingController, RecordingState>
recordingControllerProvider =
    NotifierProvider.autoDispose<RecordingController, RecordingState>(
      RecordingController.new,
    );

/// `12:48` (mm:ss, minutes unbounded).
String formatClock(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// `00:12:48` (hh:mm:ss).
String formatLong(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}
