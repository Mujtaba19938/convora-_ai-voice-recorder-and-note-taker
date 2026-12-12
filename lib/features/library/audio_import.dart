import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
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
  const new(this.id);

  final String id;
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

/// "Voice note · Dec 9" in the app's language.
String voiceNoteName(AppLocalizations l, DateTime now) {
  String date;
  try {
    date = DateFormat.MMMd(l.localeName).format(now);
  } on Object {
    // Date names for this language aren't loaded.
    date = '${now.day}/${now.month}';
  }
  return l.voiceNoteName(date);
}

/// Turns shared audio files into recordings.
class AudioImporter {
  new(this._ref);

  final Ref _ref;

  Future<ImportResult> import(SharedFile file) async {
    final ext = importExtension(file);
    if (ext == null) return const ImportUnsupported();
    final now = _ref.read(clockProvider)();
    final l = _ref.read(l10nProvider);
    // Date names are bundled; load them in case nothing has yet.
    await initializeDateFormatting(l.localeName);
    return await importAudio(
      source: file.path,
      ext: ext,
      name: voiceNoteName(l, now),
      at: now,
    );
  }

  /// Copies the audio at [source] into the library as a recording called
  /// [name], made at [at], and transcribes it when auto-process is on.
  Future<ImportResult> importAudio({
    required String source,
    required String ext,
    required String name,
    required DateTime at,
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
    if (_ref.read(settingsProvider).autoProcess) {
      unawaited(_ref.read(aiProcessorProvider.notifier).process(id));
    }
    return Imported(id);
  }
}

final audioImporterProvider = Provider<AudioImporter>(AudioImporter.new);
