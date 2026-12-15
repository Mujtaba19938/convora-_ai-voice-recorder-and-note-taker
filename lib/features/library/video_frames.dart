import 'dart:convert';

import 'package:convora/features/library/attachments.dart';
import 'package:flutter/foundation.dart';

/// A still taken from an imported video, kept so the AI can see what was
/// on screen: slides, code, a whiteboard.
@immutable
class VideoFrame {
  const new({required this.at, required this.file});

  /// Null when [json] isn't a usable frame.
  static VideoFrame? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final at = json['atMs'];
    final file = json['file'];
    if (at is! int || at < 0 || file is! String || file.isEmpty) return null;
    return VideoFrame(
      at: Duration(milliseconds: at),
      file: file,
    );
  }

  /// When in the video it was taken.
  final Duration at;

  /// The JPEG's name in the attachments folder.
  final String file;

  Map<String, Object?> toJson() => {'atMs': at.inMilliseconds, 'file': file};

  @override
  bool operator ==(Object other) =>
      other is VideoFrame && other.at == at && other.file == file;

  @override
  int get hashCode => Object.hash(at, file);
}

/// Reads saved frames, skipping bad entries, in time order.
List<VideoFrame> parseVideoFrames(Object? json) {
  if (json is! List) return const [];
  return [for (final f in json) ?VideoFrame.fromJson(f)]
    ..sort((a, b) => a.at.compareTo(b.at));
}

/// The most stills taken from one video; the server takes up to 12.
const int maxVideoFrames = 12;

/// When to take stills from a video [length] long: about one a minute,
/// at least 4 and at most [maxVideoFrames], each in the middle of its
/// stretch so none lands on a black first or last frame.
List<Duration> videoFrameTimes(Duration length) {
  final ms = length.inMilliseconds;
  if (ms <= 0) return const [];
  final count = (ms / 60000).ceil().clamp(4, maxVideoFrames);
  return [
    for (var i = 0; i < count; i++)
      Duration(milliseconds: ((i + 0.5) * ms / count).round()),
  ];
}

/// A still sent to the AI: when it was taken, and the JPEG.
typedef AiFrame = ({Duration at, Uint8List jpeg});

/// [frames]' JPEGs for the AI; ones whose file is gone are left out.
Future<List<AiFrame>> aiFrames(
  List<VideoFrame> frames,
  AttachmentFiles files,
) async => [
  for (final f in frames.take(maxVideoFrames))
    if (await files.read(f.file) case final Uint8List jpeg)
      (at: f.at, jpeg: jpeg),
];

/// [frames] as the AI routes expect them.
List<Map<String, Object?>> aiFramesJson(List<AiFrame> frames) => [
  for (final f in frames)
    {'atSec': f.at.inMilliseconds / 1000, 'data': base64Encode(f.jpeg)},
];
