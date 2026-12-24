import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

enum MicPermission { granted, denied, permanentlyDenied }

/// A microphone the user can pick on the recording screen.
@immutable
class MicDevice {
  const new({required this.id, required this.label});

  final String id;
  final String label;

  @override
  bool operator ==(Object other) => other is MicDevice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Captures audio from the microphone into a file.
///
/// The UI talks only to this interface: [RecordPluginRecorderService] does the
/// real work on devices and [FakeRecorderService] stands in for tests.
abstract interface class RecorderService {
  /// Checks microphone access, asking the user if it hasn't been decided yet.
  Future<MicPermission> ensurePermission();

  /// Current microphone access, without asking; null if it can't be known
  /// without asking (web).
  Future<MicPermission?> checkPermission();

  /// Opens the system settings page for this app.
  Future<void> openSettings();

  Future<List<MicDevice>> inputDevices();

  /// Starts recording into a new file.
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  });

  Future<void> pause();

  Future<void> resume();

  /// Finishes the file and returns its path (a blob URL on web).
  Future<String?> stop();

  /// Stops and deletes the file being recorded.
  Future<void> cancel();

  /// Input level, normalised to 0..1, while recording.
  Stream<double> get levels;
}

/// Converts a dBFS reading (-160..0) to a 0..1 level for the waveform.
double levelFromDbfs(double db) {
  if (db.isNaN || db.isInfinite) return 0;
  return ((db + 50) / 50).clamp(0.0, 1.0);
}

/// How strongly the glow on the recording screen shows a waveform [level].
///
/// The level is the loudest sample on a scale made for bars, where even a
/// quiet room stands well above zero. The glow expects the average loudness,
/// about 12 dB lower in speech, times the gain it was tuned with.
double glowFromLevel(double level) {
  if (level <= 0) return 0;
  final db = level * 50 - 50 - 12;
  return math.min(1, math.pow(10, db / 20) * 15.5).toDouble();
}

class RecordPluginRecorderService implements RecorderService {
  new({AudioRecorder? recorder}) : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<MicPermission> ensurePermission() async {
    if (kIsWeb) {
      // Browsers show their own prompt; permission_handler can't query it.
      return await _recorder.hasPermission()
          ? MicPermission.granted
          : MicPermission.denied;
    }
    var status = await Permission.microphone.status;
    if (status.isGranted || status.isLimited) return MicPermission.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return MicPermission.permanentlyDenied;
    }
    status = await Permission.microphone.request();
    if (status.isGranted || status.isLimited) return MicPermission.granted;
    return status.isPermanentlyDenied
        ? MicPermission.permanentlyDenied
        : MicPermission.denied;
  }

  @override
  Future<MicPermission?> checkPermission() async {
    if (kIsWeb) return null;
    final status = await Permission.microphone.status;
    if (status.isGranted || status.isLimited) return MicPermission.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return MicPermission.permanentlyDenied;
    }
    return MicPermission.denied;
  }

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }

  @override
  Future<List<MicDevice>> inputDevices() async {
    final devices = await _recorder.listInputDevices();
    return [for (final d in devices) MicDevice(id: d.id, label: d.label)];
  }

  @override
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  }) async {
    final path = await newRecordingPath();
    final config = RecordConfig(
      encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
      numChannels: 1,
      // Standard keeps long recordings under the 25 MB AI upload cap.
      bitRate: quality.bitRate,
      sampleRate: quality.sampleRate,
      // Keep going through brief audio-focus losses (a notification sound,
      // the lock screen): the plugin would otherwise pause behind our back.
      audioInterruption: AudioInterruptionMode.none,
      device: device == null
          ? null
          : InputDevice(id: device.id, label: device.label),
    );
    await _recorder.start(config, path: path);
  }

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Stream<double> get levels => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 50))
      .map((a) => levelFromDbfs(a.current));

  Future<void> dispose() => _recorder.dispose();
}

/// A new file path in the recordings folder, named after this moment.
Future<String> newRecordingPath() async {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  if (kIsWeb) return 'recording_$stamp.webm'; // ignored by the web recorder
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/recordings');
  await dir.create(recursive: true);
  return '${dir.path}/recording_$stamp.m4a';
}

/// Fake recorder for tests: levels are emitted by the test via [emit], or
/// synthesised on a timer when [autoLevels] is true.
class FakeRecorderService implements RecorderService {
  new({
    this.permission = MicPermission.granted,
    this.devices = const [],
    this.autoLevels = false,
  });

  MicPermission permission;
  List<MicDevice> devices;
  final bool autoLevels;

  final calls = <String>[];
  int permissionRequests = 0;
  MicDevice? startedWith;
  AudioQuality? startedQuality;
  final _levels = StreamController<double>.broadcast(sync: true);
  Timer? _timer;
  int _count = 0;
  final _random = math.Random(1);

  void emit(double level) => _levels.add(level);

  @override
  Future<MicPermission> ensurePermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<MicPermission?> checkPermission() async => permission;

  @override
  Future<void> openSettings() async => calls.add('openSettings');

  @override
  Future<List<MicDevice>> inputDevices() async => devices;

  @override
  Future<void> start({
    MicDevice? device,
    AudioQuality quality = AudioQuality.standard,
  }) async {
    calls.add('start');
    startedWith = device;
    startedQuality = quality;
    _count++;
    if (autoLevels) {
      _timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        emit(0.2 + _random.nextDouble() * 0.8);
      });
    }
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _timer?.cancel();
  }

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<String?> stop() async {
    calls.add('stop');
    _timer?.cancel();
    return '/fake/recording_$_count.m4a';
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    _timer?.cancel();
  }

  @override
  Stream<double> get levels => _levels.stream;
}

final recorderServiceProvider = Provider<RecorderService>((ref) {
  final service = RecordPluginRecorderService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Wall clock, injectable for tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
