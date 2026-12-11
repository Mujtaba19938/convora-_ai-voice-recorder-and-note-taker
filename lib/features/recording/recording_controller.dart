import 'dart:async';

import 'package:convora/features/background/background_work.dart';

import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum RecordingStatus {
  idle,
  requestingPermission,
  permissionDenied,
  permissionBlocked,
  recording,
  paused,
  stopped,
  error,
}

@immutable
class RecordingState {
  const new({
    this.status = RecordingStatus.idle,
    this.elapsed = Duration.zero,
    this.levels = const [],
    this.devices = const [],
    this.device,
    this.errorMessage,
    this.marks = const [],
  });

  final RecordingStatus status;
  final Duration elapsed;

  /// Most recent input levels, oldest first, capped at [maxLevels].
  final List<double> levels;

  /// Microphones available to pick from; empty when unknown.
  final List<MicDevice> devices;

  /// The microphone in use; null means the system default.
  final MicDevice? device;
  final String? errorMessage;

  /// Moments marked so far, as times into the recording.
  final List<Duration> marks;

  static const int maxLevels = 240;

  bool get isRecording => status == RecordingStatus.recording;
  bool get isActive =>
      status == RecordingStatus.recording || status == RecordingStatus.paused;

  RecordingState copyWith({
    RecordingStatus? status,
    Duration? elapsed,
    List<double>? levels,
    List<MicDevice>? devices,
    MicDevice? device,
    String? errorMessage,
    List<Duration>? marks,
  }) {
    return RecordingState(
      status: status ?? this.status,
      elapsed: elapsed ?? this.elapsed,
      levels: levels ?? this.levels,
      devices: devices ?? this.devices,
      device: device ?? this.device,
      errorMessage: errorMessage ?? this.errorMessage,
      marks: marks ?? this.marks,
    );
  }
}

/// Result of finishing a recording.
typedef FinishedRecording = ({
  String? path,
  Duration duration,
  List<Duration> marks,
});

/// Drives one recording session: permission, timer, levels and the recorder.
class RecordingController extends Notifier<RecordingState> {
  StreamSubscription<double>? _sub;
  Duration _accumulated = Duration.zero;
  DateTime? _resumedAt;
  late RecorderService _service;

  /// Whether the recorder holds an open file (started and not yet finished).
  bool _recorderOpen = false;

  DateTime _now() => ref.read(clockProvider)();

  @override
  RecordingState build() {
    _service = ref.watch(recorderServiceProvider);
    // Keeps the app alive with the phone locked while a recording runs.
    final keeper = ref.read(backgroundKeeperProvider.notifier);
    listenSelf((_, next) => keeper.track(next));
    ref.onDispose(() {
      // Told after the dispose, as providers can't change others during it.
      scheduleMicrotask(() => keeper.track(null));
      unawaited(_sub?.cancel());
      // Leaving the screen without saving must not leave the mic running.
      if (_recorderOpen) unawaited(_service.cancel());
    });
    return const RecordingState();
  }

  /// Asks for microphone access if needed, then starts recording.
  Future<void> start() async {
    if (state.isActive ||
        state.status == RecordingStatus.requestingPermission) {
      return;
    }
    state = state.copyWith(status: RecordingStatus.requestingPermission);
    final MicPermission permission;
    try {
      permission = await _service.ensurePermission();
    } on Object catch (e) {
      _fail(ref.read(l10nProvider).recErrCheck('$e'));
      return;
    }
    if (!ref.mounted) return;
    switch (permission) {
      case MicPermission.denied:
        state = state.copyWith(status: RecordingStatus.permissionDenied);
        return;
      case MicPermission.permanentlyDenied:
        state = state.copyWith(status: RecordingStatus.permissionBlocked);
        return;
      case MicPermission.granted:
        break;
    }

    try {
      final devices = await _service.inputDevices();
      if (!ref.mounted) return;
      state = state.copyWith(devices: devices);
    } on Object {
      // Device listing is optional; the default mic still works.
    }

    try {
      await _service.start(
        device: state.device,
        quality: ref.read(settingsProvider).audioQuality,
      );
    } on Object catch (e) {
      if (ref.mounted) _fail(ref.read(l10nProvider).recErrStart('$e'));
      return;
    }
    if (!ref.mounted) {
      // The screen closed while the recorder was starting.
      unawaited(_service.cancel());
      return;
    }
    _recorderOpen = true;
    _accumulated = Duration.zero;
    state = RecordingState(
      status: RecordingStatus.recording,
      devices: state.devices,
      device: state.device,
    );
    _listen();
  }

  Future<void> openSettings() => _service.openSettings();

  /// Re-checks access after returning from system settings.
  Future<void> retryIfBlocked() async {
    if (state.status == RecordingStatus.permissionBlocked ||
        state.status == RecordingStatus.permissionDenied) {
      state = state.copyWith(status: RecordingStatus.idle);
      await start();
    }
  }

  /// Picks the microphone used by the next [start].
  /// Starts over after an error.
  Future<void> retryAfterError() async {
    if (state.status != RecordingStatus.error) return;
    discard();
    await start();
  }

  void selectDevice(MicDevice device) {
    state = state.copyWith(device: device);
  }

  // Pause/resume update the UI synchronously; the recorder call follows in the
  // background so the screen never waits on the audio stack.

  void pause() {
    if (!state.isRecording) return;
    _bank();
    unawaited(_sub?.cancel());
    _sub = null;
    state = state.copyWith(
      status: RecordingStatus.paused,
      elapsed: _accumulated,
    );
    unawaited(_guard(_service.pause));
  }

  void resume() {
    if (state.status != RecordingStatus.paused) return;
    _resumedAt = _now();
    state = state.copyWith(status: RecordingStatus.recording);
    _listen();
    unawaited(_guard(_service.resume));
  }

  void togglePause() => state.isRecording ? pause() : resume();

  /// Marks this moment. Returns whether a mark was added: one within a
  /// second of the last counts as the same mark.
  bool mark() {
    if (!state.isActive) return false;
    final at =
        _accumulated +
        (_resumedAt == null ? Duration.zero : _now().difference(_resumedAt!));
    final last = state.marks.lastOrNull;
    if (last != null && at - last < const Duration(seconds: 1)) return false;
    state = state.copyWith(marks: [...state.marks, at]);
    return true;
  }

  /// Finishes the file. Returns its path and the recorded duration.
  Future<FinishedRecording> stop() async {
    if (state.isRecording) _bank();
    unawaited(_sub?.cancel());
    _sub = null;
    state = state.copyWith(
      status: RecordingStatus.stopped,
      elapsed: _accumulated,
    );
    String? path;
    try {
      _recorderOpen = false;
      path = await _service.stop();
    } on Object catch (e) {
      if (ref.mounted) _fail(ref.read(l10nProvider).recErrSave('$e'));
    }
    return (path: path, duration: _accumulated, marks: state.marks);
  }

  /// Abandons the current recording and deletes its file.
  void discard() {
    final wasOpen = _recorderOpen;
    _recorderOpen = false;
    unawaited(_sub?.cancel());
    _sub = null;
    _resumedAt = null;
    _accumulated = Duration.zero;
    state = RecordingState(devices: state.devices, device: state.device);
    if (wasOpen) unawaited(_guard(_service.cancel));
  }

  void _listen() {
    _resumedAt ??= _now();
    _sub = _service.levels.listen(_onLevel);
  }

  void _onLevel(double level) {
    if (!state.isRecording) return;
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

  void _fail(String message) {
    state = state.copyWith(
      status: RecordingStatus.error,
      errorMessage: message,
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      if (ref.mounted) _fail(ref.read(l10nProvider).recErrRecorder('$e'));
    }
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
