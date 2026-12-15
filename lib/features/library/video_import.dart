import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a video file holds.
typedef VideoProbe = ({Duration length, bool hasVideo, bool hasAudio});

/// A still from a video: when it was taken, and the JPEG.
typedef VideoStill = ({Duration at, Uint8List jpeg});

/// Reads videos on the phone: their length, their sound and stills.
abstract interface class VideoReader {
  /// What [source] holds, or null when it can't be read.
  Future<VideoProbe?> probe(String source);

  /// Writes [source]'s sound to [out] as a small mono .m4a; false when it
  /// can't.
  Future<bool> audio(String source, String out);

  /// Stills from [source] at [times]; ones that can't be read are left out.
  Future<List<VideoStill>> stills(String source, List<Duration> times);
}

/// Android's own decoders, through `tool/android_video.py`'s channel.
class PlatformVideoReader implements VideoReader {
  const new();

  static const _channel = MethodChannel('com.convora.convora/video');

  @override
  Future<VideoProbe?> probe(String source) async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('probe', {
        'source': source,
      });
      final ms = r?['durationMs'];
      if (r == null || ms is! int) return null;
      return (
        length: Duration(milliseconds: ms),
        hasVideo: r['hasVideo'] == true,
        hasAudio: r['hasAudio'] == true,
      );
    } on PlatformException catch (e) {
      debugPrint('Reading video $source failed: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> audio(String source, String out) async {
    try {
      await _channel.invokeMethod<String>('audio', {
        'source': source,
        'out': out,
      });
      return true;
    } on PlatformException catch (e) {
      debugPrint('Taking the sound of $source failed: $e');
      return false;
    }
  }

  @override
  Future<List<VideoStill>> stills(String source, List<Duration> times) async {
    try {
      final r = await _channel.invokeListMethod<Object?>('frames', {
        'source': source,
        'timesMs': [for (final t in times) t.inMilliseconds],
        'maxSide': 768,
      });
      return [
        for (final f in r ?? const <Object?>[])
          if (f case {'atMs': final int ms, 'jpeg': final Uint8List jpeg})
            (at: Duration(milliseconds: ms), jpeg: jpeg),
      ];
    } on PlatformException catch (e) {
      debugPrint('Taking stills from $source failed: $e');
      return const [];
    }
  }
}

/// Test double: a video [length] long, with sound unless [hasAudio] is
/// false, that gives a tiny "JPEG" for each still asked for.
class FakeVideoReader implements VideoReader {
  Duration length = const Duration(minutes: 3);
  bool readable = true;
  bool hasVideo = true;
  bool hasAudio = true;
  bool audioFails = false;
  final audioOuts = <String>[];
  final stillTimes = <List<Duration>>[];

  @override
  Future<VideoProbe?> probe(String source) async => readable
      ? (length: length, hasVideo: hasVideo, hasAudio: hasAudio)
      : null;

  @override
  Future<bool> audio(String source, String out) async {
    audioOuts.add(out);
    return !audioFails;
  }

  @override
  Future<List<VideoStill>> stills(String source, List<Duration> times) async {
    stillTimes.add(times);
    return [
      for (final t in times)
        (at: t, jpeg: Uint8List.fromList([0xFF, 0xD8, t.inSeconds])),
    ];
  }
}

final videoReaderProvider = Provider<VideoReader>(
  (ref) => const PlatformVideoReader(),
);
