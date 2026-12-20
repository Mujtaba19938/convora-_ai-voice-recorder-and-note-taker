import 'dart:async';
import 'dart:math' as math;

import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Thrown by [PhoneAudioRecorder.start] when the user turns down Android's
/// "Start now" screen.
class PhoneAudioDeclined implements Exception {
  const new();

  @override
  String toString() => 'PhoneAudioDeclined';
}

/// Records what the phone plays (videos, music, most apps), mixed with the
/// microphone or alone like a screen recording, into one file.
///
/// Android never lets apps capture calls or meeting apps (WhatsApp, Zoom,
/// Meet); those come through the microphone only. Permission, devices and
/// settings come from the microphone recorder, which this needs too.
abstract interface class PhoneAudioRecorder implements RecorderService {
  /// Whether this phone can record its own audio (Android 10+).
  Future<bool> isSupported();

  /// Whether the next [start] mixes in the microphone; false records only
  /// what the phone plays.
  abstract bool withMic;

  /// Whether the next Phone + mic [start] keeps the mic silent between
  /// words (a noise gate), so steady room noise stays out.
  abstract bool reduceNoise;

  /// Leaves the mic out of a Phone + mic recording, or back in.
  Future<void> setMicMuted({required bool muted});

  /// The silences the last Phone only recording left out of its file, in
  /// recording time (pauses excluded), oldest first. Empty for Phone + mic.
  Future<List<SkippedGap>> skippedGaps();
}

/// A stretch of silence a Phone only recording left out of its file: it
/// began `at` into the recording and lasted `length`.
typedef SkippedGap = ({Duration at, Duration length});

/// Where [t], a time in the recording as it happened, falls in the file
/// once [gaps] are left out. A time inside a gap lands where the gap was.
Duration fileTime(Duration t, List<SkippedGap> gaps) {
  var cut = Duration.zero;
  for (final g in gaps) {
    if (g.at >= t) break;
    final end = g.at + g.length;
    cut += (end < t ? end : t) - g.at;
  }
  return t - cut;
}

/// The Android implementation, over the channel that
/// tool/android_phone_audio.py adds to the app.
class ChannelPhoneAudioRecorder implements PhoneAudioRecorder {
  new(this._mic, {MethodChannel? channel})
    : _channel =
          channel ?? const MethodChannel('com.convora.convora/phone_audio');

  final RecorderService _mic;
  final MethodChannel _channel;
  final _levels = StreamController<double>.broadcast();
  Timer? _poll;
  bool? _supported;

  @override
  bool withMic = true;

  @override
  bool reduceNoise = true;

  @override
  Future<bool> isSupported() async {
    if (_supported case final known?) return known;
    try {
      return _supported =
          await _channel.invokeMethod<bool>('supported') ?? false;
    } on MissingPluginException {
      return _supported = false;
    } on PlatformException {
      return _supported = false;
    }
  }

  @override
  Future<MicPermission> ensurePermission() => _mic.ensurePermission();

  @override
  Future<MicPermission?> checkPermission() => _mic.checkPermission();

  @override
  Future<void> openSettings() => _mic.openSettings();

  /// The phone's default microphone is used alongside its audio.
  @override
  Future<List<MicDevice>> inputDevices() async => const [];

  @override
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  }) async {
    final path = await newRecordingPath();
    try {
      await _channel.invokeMethod<void>('start', {
        'path': path,
        'bitRate': quality.bitRate,
        'sampleRate': quality.sampleRate,
        'mic': withMic,
        'gate': withMic && reduceNoise,
      });
    } on PlatformException catch (e) {
      if (e.code == 'declined') throw const PhoneAudioDeclined();
      rethrow;
    }
    _startPolling();
  }

  @override
  Future<void> pause() async {
    _poll?.cancel();
    await _channel.invokeMethod<void>('pause');
  }

  @override
  Future<void> resume() async {
    await _channel.invokeMethod<void>('resume');
    _startPolling();
  }

  @override
  Future<String?> stop() async {
    _poll?.cancel();
    return await _channel.invokeMethod<String>('stop');
  }

  @override
  Future<List<SkippedGap>> skippedGaps() async {
    final ms = await _channel.invokeListMethod<int>('gaps') ?? const [];
    return [
      for (var i = 0; i + 1 < ms.length; i += 2)
        (
          at: Duration(milliseconds: ms[i]),
          length: Duration(milliseconds: ms[i + 1]),
        ),
    ];
  }

  @override
  Future<void> cancel() async {
    _poll?.cancel();
    await _channel.invokeMethod<void>('cancel');
  }

  @override
  Future<void> setMicMuted({required bool muted}) =>
      _channel.invokeMethod<void>('setMicMuted', muted);

  @override
  Stream<double> get levels => _levels.stream;

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 50), (_) async {
      try {
        final peak = await _channel.invokeMethod<double>('level') ?? 0;
        if (!_levels.isClosed) _levels.add(levelFromPeak(peak));
      } on PlatformException {
        // A missed reading only leaves a gap in the waveform.
      }
    });
  }

  void dispose() {
    _poll?.cancel();
    unawaited(_levels.close());
  }
}

/// Converts a linear peak (0..1) to the waveform's 0..1 level.
double levelFromPeak(double peak) =>
    peak <= 0 ? 0 : levelFromDbfs(20 * math.log(peak) / math.ln10);

/// Where phone audio can't be recorded (iOS, web, desktop).
class UnsupportedPhoneAudioRecorder implements PhoneAudioRecorder {
  new(this._mic);

  final RecorderService _mic;

  @override
  bool withMic = true;

  @override
  bool reduceNoise = true;

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<MicPermission> ensurePermission() => _mic.ensurePermission();

  @override
  Future<MicPermission?> checkPermission() => _mic.checkPermission();

  @override
  Future<void> openSettings() => _mic.openSettings();

  @override
  Future<List<MicDevice>> inputDevices() async => const [];

  @override
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  }) => throw UnsupportedError('Phone audio needs Android 10 or newer');

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> setMicMuted({required bool muted}) async {}

  @override
  Future<List<SkippedGap>> skippedGaps() async => const [];

  @override
  Stream<double> get levels => const Stream.empty();
}

/// A fake for tests: [supported] and [decline] set how it behaves.
class FakePhoneAudioRecorder extends FakeRecorderService
    implements PhoneAudioRecorder {
  new({this.supported = true, this.decline = false});

  bool supported;

  @override
  bool withMic = true;

  @override
  bool reduceNoise = true;

  /// [withMic] at each [start], oldest first.
  final startedWithMic = <bool>[];

  /// [reduceNoise] at each [start], oldest first.
  final startedWithGate = <bool>[];

  /// Whether [start] acts as if the user turned down Android's screen.
  bool decline;

  /// What [skippedGaps] answers.
  List<SkippedGap> gaps = const [];

  @override
  Future<List<SkippedGap>> skippedGaps() async => gaps;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  }) async {
    if (decline) {
      calls.add('declined');
      throw const PhoneAudioDeclined();
    }
    startedWithMic.add(withMic);
    startedWithGate.add(reduceNoise);
    await super.start(device: device, quality: quality);
  }

  @override
  Future<void> setMicMuted({required bool muted}) async =>
      calls.add(muted ? 'mute' : 'unmute');

  @override
  Future<String?> stop() async {
    await super.stop();
    return '/fake/phone_audio.m4a';
  }
}

final phoneAudioRecorderProvider = Provider<PhoneAudioRecorder>((ref) {
  final mic = ref.watch(recorderServiceProvider);
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return UnsupportedPhoneAudioRecorder(mic);
  }
  final recorder = ChannelPhoneAudioRecorder(mic);
  ref.onDispose(recorder.dispose);
  return recorder;
});

/// Whether the recorder offers "Phone audio".
final phoneAudioSupportedProvider = FutureProvider<bool>(
  (ref) => ref.watch(phoneAudioRecorderProvider).isSupported(),
);

/// Tells whether a call or meeting holds the phone's audio. During one,
/// Android gives other apps silence, so the recorder says so.
abstract interface class CallDetector {
  Future<bool> callActive();
}

class ChannelCallDetector implements CallDetector {
  static const _channel = MethodChannel('com.convora.convora/phone_audio');

  @override
  Future<bool> callActive() async {
    try {
      return await _channel.invokeMethod<bool>('callActive') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

class FakeCallDetector implements CallDetector {
  bool active = false;

  @override
  Future<bool> callActive() async => active;
}

final callDetectorProvider = Provider<CallDetector>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return FakeCallDetector();
  }
  return ChannelCallDetector();
});
