import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/features/library/video_import.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// A file another app (e.g. WhatsApp) shared into Convora.
@immutable
class SharedFile {
  const new(this.path, {this.mimeType});

  final String path;
  final String? mimeType;
}

/// Files shared into the app: the one it was opened with, then any shared
/// while it runs.
abstract interface class ShareInbox {
  Future<List<SharedFile>> initial();
  Stream<List<SharedFile>> get incoming;

  /// Marks the shared files as handled, so they aren't offered again.
  Future<void> done();
}

/// The Android share sheet, through `receive_sharing_intent`.
class PluginShareInbox implements ShareInbox {
  ReceiveSharingIntent get _plugin => ReceiveSharingIntent.instance;

  static List<SharedFile> _files(List<SharedMediaFile> media) => [
    for (final m in media)
      if (m.type != SharedMediaType.text && m.type != SharedMediaType.url)
        SharedFile(m.path, mimeType: m.mimeType),
  ];

  @override
  Future<List<SharedFile>> initial() async =>
      _files(await _plugin.getInitialMedia());

  @override
  Stream<List<SharedFile>> get incoming => _plugin.getMediaStream().map(_files);

  @override
  Future<void> done() async {
    await _plugin.reset();
  }
}

/// Never receives anything: web and platforms without sharing.
class NoShareInbox implements ShareInbox {
  const new();

  @override
  Future<List<SharedFile>> initial() async => const [];

  @override
  Stream<List<SharedFile>> get incoming => const Stream.empty();

  @override
  Future<void> done() async {}
}

/// Scripted inbox for tests.
class FakeShareInbox implements ShareInbox {
  List<SharedFile> initialFiles = const [];
  final _incoming = StreamController<List<SharedFile>>.broadcast();
  int doneCalls = 0;

  /// Shares [files] while the app runs.
  void share(List<SharedFile> files) => _incoming.add(files);

  @override
  Future<List<SharedFile>> initial() async => initialFiles;

  @override
  Stream<List<SharedFile>> get incoming => _incoming.stream;

  @override
  Future<void> done() async {
    doneCalls++;
    initialFiles = const [];
  }
}

final shareInboxProvider = Provider<ShareInbox>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? PluginShareInbox()
      : const NoShareInbox(),
);

/// Reads how long an audio file is.
abstract interface class AudioProbe {
  /// The length of the audio at [path], or null when it can't be read.
  Future<Duration?> duration(String path);
}

class AudioPlayersProbe implements AudioProbe {
  const new();

  @override
  Future<Duration?> duration(String path) async {
    final player = AudioPlayer();
    try {
      await player
          .setSource(DeviceFileSource(path))
          .timeout(const Duration(seconds: 5));
      return await player.getDuration();
    } on Object catch (e) {
      // An unknown length is fine: the recording is still usable.
      debugPrint('Reading the length of $path failed: $e');
      return null;
    } finally {
      unawaited(player.dispose());
    }
  }
}

class FakeAudioProbe implements AudioProbe {
  Duration? length = const Duration(seconds: 42);

  @override
  Future<Duration?> duration(String path) async => length;
}

final audioProbeProvider = Provider<AudioProbe>(
  (ref) => const AudioPlayersProbe(),
);

/// What became of one shared file.
sealed class ImportResult {
  const new();
}

final class Imported extends ImportResult {
  const new(this.id, {this.video = false});

  final String id;

  /// Whether it came from a video.
  final bool video;
}

/// Not an audio format the transcriber reads.
final class ImportUnsupported extends ImportResult {
  const new();
}

final class ImportFailed extends ImportResult {
  const new();
}

/// The extension to keep a shared file under, or null when it isn't audio
/// the transcriber reads. WhatsApp voice notes are Ogg Opus files named
/// `.opus`, which the transcriber only takes as `.ogg`.
String? importExtension(SharedFile file) {
  final name = file.path.split('/').last.toLowerCase();
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1);
  const byExtension = {
    'opus': 'ogg',
    'ogg': 'ogg',
    'oga': 'ogg',
    'm4a': 'm4a',
    'mp3': 'mp3',
    'mp4': 'mp4',
    'mpeg': 'mpeg',
    'mpga': 'mpga',
    'wav': 'wav',
    'webm': 'webm',
    'flac': 'flac',
  };
  if (byExtension[ext] case final String known) return known;
  return switch (file.mimeType?.toLowerCase().split(';').first) {
    'audio/ogg' || 'audio/opus' || 'application/ogg' => 'ogg',
    'audio/mpeg' || 'audio/mp3' => 'mp3',
    'audio/mp4' || 'audio/x-m4a' || 'audio/m4a' => 'm4a',
    'audio/wav' || 'audio/x-wav' || 'audio/wave' => 'wav',
    'audio/webm' => 'webm',
    'audio/flac' || 'audio/x-flac' => 'flac',
    _ => null,
  };
}

/// Whether [file] may be a video, by its name or type. MP4 and WebM files
/// can hold sound alone; the importer looks inside before treating one as
/// a video.
bool maybeVideo(SharedFile file) {
  final mime = file.mimeType?.toLowerCase() ?? '';
  if (mime.startsWith('video/')) return true;
  final name = file.path.split('/').last.toLowerCase();
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1);
  return const {
    'mp4',
    'm4v',
    'mov',
    '3gp',
    '3gpp',
    'mkv',
    'webm',
  }.contains(ext);
}

/// "Video · Dec 9" in the app's language.
String videoName(AppLocalizations l, DateTime now) =>
    l.videoName(_shortDate(l, now));

/// "Voice note · Dec 9" in the app's language.
String voiceNoteName(AppLocalizations l, DateTime now) =>
    l.voiceNoteName(_shortDate(l, now));

String _shortDate(AppLocalizations l, DateTime now) {
  String date;
  try {
    date = DateFormat.MMMd(l.localeName).format(now);
  } on Object {
    // Date names for this language aren't loaded.
    date = '${now.day}/${now.month}';
  }
  return date;
}

/// Turns shared audio files into recordings.
class AudioImporter {
  new(this._ref);

  final Ref _ref;

  /// Imports [file]; with [transcribe], starts the AI even when automatic
  /// processing is off (the person picked it to have it transcribed).
  Future<ImportResult> import(
    SharedFile file, {
    bool transcribe = false,
  }) async {
    final ext = importExtension(file);
    final now = _ref.read(clockProvider)();
    final l = _ref.read(l10nProvider);
    // Date names are bundled; load them in case nothing has yet.
    await initializeDateFormatting(l.localeName);
    if (maybeVideo(file)) {
      final probe = await _ref.read(videoReaderProvider).probe(file.path);
      if (probe != null && probe.hasVideo) {
        return await importVideo(
          file.path,
          probe,
          name: videoName(l, now),
          at: now,
          transcribe: transcribe,
        );
      }
      if (probe == null && !kIsWeb && ext == null) {
        return const ImportUnsupported();
      }
    }
    if (ext == null) return const ImportUnsupported();
    return await importAudio(
      source: file.path,
      ext: ext,
      name: voiceNoteName(l, now),
      at: now,
      transcribe: transcribe,
    );
  }

  /// Copies the audio at [source] into the library as a recording called
  /// [name], made at [at], and transcribes it when auto-process is on.
  Future<ImportResult> importAudio({
    required String source,
    required String ext,
    required String name,
    required DateTime at,
    bool transcribe = false,
  }) async {
    final store = _ref.read(recordingsStoreProvider);
    final String path;
    try {
      path = await store.importedAudioPath(ext);
      await store.copyAudio(source, path);
    } on Object catch (e, st) {
      debugPrint('Importing $source failed: $e\n$st');
      return const ImportFailed();
    }
    final length = await _ref.read(audioProbeProvider).duration(path);
    final id = _ref
        .read(recordingsProvider.notifier)
        .add(
          name: name,
          duration: length ?? Duration.zero,
          filePath: path,
          at: at,
        );
    if (transcribe || _ref.read(settingsProvider).autoProcess) {
      unawaited(_ref.read(aiProcessorProvider.notifier).process(id));
    }
    return Imported(id);
  }

  /// Adds the video at [source] as a recording: its sound, made small for
  /// the transcriber, and stills for the AI to see. The video itself isn't
  /// kept, which saves the phone's space.
  Future<ImportResult> importVideo(
    String source,
    VideoProbe probe, {
    required String name,
    required DateTime at,
    bool transcribe = false,
  }) async {
    final reader = _ref.read(videoReaderProvider);
    final store = _ref.read(recordingsStoreProvider);
    String? audio;
    if (probe.hasAudio) {
      try {
        audio = await store.importedAudioPath('m4a');
      } on Object catch (e) {
        debugPrint('No place for the sound of $source: $e');
        return const ImportFailed();
      }
      if (!await reader.audio(source, audio)) {
        unawaited(store.deleteAudio(audio));
        return const ImportFailed();
      }
    }
    final files = _ref.read(attachmentFilesProvider);
    final frames = <VideoFrame>[];
    for (final still in await reader.stills(
      source,
      videoFrameTimes(probe.length),
    )) {
      try {
        frames.add(
          VideoFrame(at: still.at, file: await files.save(still.jpeg, 'jpg')),
        );
      } on Object catch (e) {
        debugPrint('Saving a still of $source failed: $e');
      }
    }
    if (audio == null && frames.isEmpty) return const ImportFailed();
    final id = _ref
        .read(recordingsProvider.notifier)
        .add(
          name: name,
          duration: probe.length,
          filePath: audio,
          at: at,
          video: true,
          frames: frames,
          // Without sound there's nothing to transcribe: the stills are
          // what the AI reads.
          transcript: audio == null ? '' : null,
        );
    if (transcribe || _ref.read(settingsProvider).autoProcess) {
      unawaited(_ref.read(aiProcessorProvider.notifier).process(id));
    }
    return Imported(id, video: true);
  }
}

final audioImporterProvider = Provider<AudioImporter>(AudioImporter.new);

/// The most audio files picked at once.
const int maxPickedAudio = 5;

/// Audio files the person picks from the phone's Files: saved WhatsApp
/// voice notes, downloads, other apps' recordings.
abstract interface class AudioFilePicker {
  /// The files picked, empty when they backed out.
  Future<List<SharedFile>> pick();
}

/// The system file browser. It shows every file: filtering by type hides
/// WhatsApp's `.opus` voice notes on some phones, so [importExtension]
/// checks each one afterwards.
class PhoneAudioFilePicker implements AudioFilePicker {
  const new();

  @override
  Future<List<SharedFile>> pick() async {
    final picked = await FilePicker.pickFiles();
    return [
      for (final f in picked.take(maxPickedAudio))
        if (f.path case final String path) SharedFile(path),
    ];
  }
}

/// Test double that hands back [next] and counts the asks.
class FakeAudioFilePicker implements AudioFilePicker {
  List<SharedFile> next = const [];
  int asks = 0;

  @override
  Future<List<SharedFile>> pick() async {
    asks++;
    return next;
  }
}

final audioFilePickerProvider = Provider<AudioFilePicker>(
  (ref) => const PhoneAudioFilePicker(),
);
