import 'dart:async';

import 'package:convora/features/ai/voice_message.dart';
import 'package:convora/features/background/background_work.dart';

import 'package:convora/features/recording/phone_audio.dart';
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
    this.source = RecordSource.mic,
    this.phoneAudioDeclined = false,
    this.micMuted = false,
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

  /// What this recording captures; [RecordSource.mic] after a fall back.
  final RecordSource source;

  /// Whether the user just turned down Android's screen for phone audio, so
  /// only the mic is being recorded.
  final bool phoneAudioDeclined;

  /// Whether the mic is left out of a Phone + mic recording for now.
  final bool micMuted;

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
    RecordSource? source,
    bool? phoneAudioDeclined,
    bool? micMuted,
  }) {
    return RecordingState(
      status: status ?? this.status,
      elapsed: elapsed ?? this.elapsed,
      levels: levels ?? this.levels,
      devices: devices ?? this.devices,
      device: device ?? this.device,
      errorMessage: errorMessage ?? this.errorMessage,
      marks: marks ?? this.marks,
      source: source ?? this.source,
      phoneAudioDeclined: phoneAudioDeclined ?? this.phoneAudioDeclined,
      micMuted: micMuted ?? this.micMuted,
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

  /// The recorder in use: [_service], or the phone-audio recorder.
  late RecorderService _active;

  /// Whether the recorder holds an open file (started and not yet finished).
  bool _recorderOpen = false;

  DateTime _now() => ref.read(clockProvider)();

  @override
  RecordingState build() {
    _service = ref.watch(recorderServiceProvider);
    _active = _service;
    // Keeps the app alive with the phone locked while a recording runs.
    final keeper = ref.read(backgroundKeeperProvider.notifier);
    listenSelf((_, next) => keeper.track(next));
    ref.onDispose(() {
      // Told after the dispose, as providers can't change others during it.
      scheduleMicrotask(() => keeper.track(null));
      unawaited(_sub?.cancel());
      // Leaving the screen without saving must not leave the mic running.
      if (_recorderOpen) unawaited(_active.cancel());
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
    if (ref.read(voiceMessageProvider).isActive) {
      // A recording takes the microphone from a voice message in the chat.
      await ref.read(voiceMessageProvider.notifier).leave();
      if (!ref.mounted) return;
    }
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

    final settings = ref.read(settingsProvider);
    var source = RecordSource.mic;
    var declined = false;
    try {
      if (settings.recordSource.isPhone) {
        final phone = ref.read(phoneAudioRecorderProvider);
        if (await phone.isSupported()) {
          try {
            phone
              ..withMic = settings.recordSource == RecordSource.phoneAndMic
              ..reduceNoise = settings.reduceRoomNoise;
            await phone.start(quality: settings.audioQuality);
            _active = phone;
            source = settings.recordSource;
          } on PhoneAudioDeclined {
            // Recording goes ahead with the mic; the switch turns off.
            declined = true;
            if (ref.mounted) {
              ref
                  .read(settingsProvider.notifier)
                  .setRecordSource(RecordSource.mic);
            }
          } on Object {
            // Capture couldn't start (another app holds it, say): the mic
            // alone is better than no recording.
            declined = true;
          }
        }
        if (!ref.mounted) {
          if (source.isPhone) unawaited(_active.cancel());
          return;
        }
      }
      if (!source.isPhone) {
        _active = _service;
        await _service.start(
          device: state.device,
          quality: settings.audioQuality,
        );
      }
    } on Object catch (e) {
      if (ref.mounted) _fail(ref.read(l10nProvider).recErrStart('$e'));
      return;
    }
    if (!ref.mounted) {
      // The screen closed while the recorder was starting.
      unawaited(_active.cancel());
      return;
    }
    _recorderOpen = true;
    _accumulated = Duration.zero;
    state = RecordingState(
      status: RecordingStatus.recording,
      devices: state.devices,
      device: state.device,
      source: source,
      phoneAudioDeclined: declined,
    );
    _listen();
  }

  /// Mutes or unmutes the mic in a Phone + mic recording; the phone's
  /// sound keeps recording.
  void toggleMicMuted() {
    if (!state.isActive || state.source != RecordSource.phoneAndMic) return;
    final muted = !state.micMuted;
    state = state.copyWith(micMuted: muted);
    final recorder = _active;
    if (recorder is PhoneAudioRecorder) {
      unawaited(_guard(() => recorder.setMicMuted(muted: muted)));
    }
  }

  /// Picks what to record. A recording under way starts over, as different
  /// sources can't be joined into one file mid-way.
  ///
  /// [force] starts over even when [source] is the same, for a change of
  /// "Reduce room noise" in Phone + mic.
  Future<void> setSource(RecordSource source, {bool force = false}) async {
    final same = ref.read(settingsProvider).recordSource == source;
    ref.read(settingsProvider.notifier).setRecordSource(source);
    if (same && !force) return;
    if (!state.isActive && state.status != RecordingStatus.error) return;
    discard();
    await start();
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
    unawaited(_guard(_active.pause));
  }

  void resume() {
    if (state.status != RecordingStatus.paused) return;
    _resumedAt = _now();
    state = state.copyWith(status: RecordingStatus.recording);
    _listen();
    unawaited(_guard(_active.resume));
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
    var duration = _accumulated;
    var marks = state.marks;
    try {
      _recorderOpen = false;
      final recorder = _active;
      path = await recorder.stop();
      // Phone only leaves long silences out of the file: the length and
      // the marks follow the file, so a mark still plays its moment.
      if (path != null && recorder is PhoneAudioRecorder && !recorder.withMic) {
        final gaps = await recorder.skippedGaps();
        if (gaps.isNotEmpty) {
          duration = fileTime(_accumulated, gaps);
          marks = [for (final m in marks) fileTime(m, gaps)];
        }
      }
    } on Object catch (e) {
      if (ref.mounted) _fail(ref.read(l10nProvider).recErrSave('$e'));
    }
    return (path: path, duration: duration, marks: marks);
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
    final recorder = _active;
    if (wasOpen) unawaited(_guard(recorder.cancel));
  }

  void _listen() {
    _resumedAt ??= _now();
    _sub = _active.levels.listen(_onLevel);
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
