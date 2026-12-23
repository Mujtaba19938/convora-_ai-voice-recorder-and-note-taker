import 'dart:async';
import 'dart:io';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/offline/clean_transcript.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_speech/offline_speech.dart';
import 'package:path_provider/path_provider.dart';

export 'package:offline_speech/offline_speech.dart'
    show PhoneFacts, SpeechError, SpeechException;

/// Transcribes on the phone itself, with a downloaded model.
abstract interface class PhoneSpeech {
  /// Whether this kind of device has it at all.
  bool get isSupported;

  /// What the phone has; [dir] is where the model is kept.
  Future<PhoneFacts> facts(String dir);

  /// Transcribes the audio at [path] with the model file [model].
  /// [onProgress] gets 0 to 100. Completing [cancel] stops it.
  ///
  /// Throws [SpeechException].
  Future<Transcription> transcribe(
    String path, {
    required String model,
    required void Function(int percent) onProgress,
    required Future<void> cancel,
    String? language,
  });
}

class WhisperPhoneSpeech implements PhoneSpeech {
  const new();

  @override
  bool get isSupported => OfflineSpeech.isSupported;

  @override
  Future<PhoneFacts> facts(String dir) => OfflineSpeech.phone(dir);

  @override
  Future<Transcription> transcribe(
    String path, {
    required String model,
    required void Function(int percent) onProgress,
    required Future<void> cancel,
    String? language,
  }) async {
    final pcm = File('${(await getTemporaryDirectory()).path}/speech.pcm');
    var cancelled = false;
    SpeechRun? run;
    unawaited(
      cancel.then((_) {
        cancelled = true;
        run?.cancel();
      }),
    );
    Timer? timer;
    try {
      await OfflineSpeech.decode(path, pcm.path);
      if (cancelled) throw const SpeechException(SpeechError.cancelled);
      final now = run = OfflineSpeech.start(
        model: model,
        pcm: pcm.path,
        language: language,
      );
      timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => onProgress(now.progress),
      );
      final pieces = await now.result;
      return cleanTranscript([
        for (final p in pieces)
          if (p.text.isNotEmpty)
            TranscriptSegment(
              start: Duration(milliseconds: p.start),
              end: Duration(milliseconds: p.end),
              text: p.text,
            ),
      ]);
    } finally {
      timer?.cancel();
      // About 2 MB a minute: not to be left behind.
      try {
        if (pcm.existsSync()) await pcm.delete();
      } on FileSystemException catch (e) {
        debugPrint("Couldn't remove the sound file: $e");
      }
    }
  }
}

class FakePhoneSpeech implements PhoneSpeech {
  @override
  bool isSupported = true;

  bool arm64 = true;
  int totalMemory = 8 * 1024 * 1024 * 1024;
  int freeMemory = 3 * 1024 * 1024 * 1024;
  int freeSpace = 20 * 1024 * 1024 * 1024;
  bool metered = false;

  String transcript = 'Heard on the phone.';

  /// Thrown by the next call, then cleared.
  SpeechException? error;

  /// When set, a call waits for it (or for its cancel) to finish.
  Completer<void>? gate;
  void Function(int percent)? report;

  final heard = <String>[];
  final languages = <String?>[];

  @override
  Future<PhoneFacts> facts(String dir) async => PhoneFacts(
    arm64: arm64,
    totalMemory: totalMemory,
    freeMemory: freeMemory,
    freeSpace: freeSpace,
    metered: metered,
  );

  @override
  Future<Transcription> transcribe(
    String path, {
    required String model,
    required void Function(int percent) onProgress,
    required Future<void> cancel,
    String? language,
  }) async {
    heard.add(path);
    languages.add(language);
    report = onProgress;
    var cancelled = false;
    if (gate case final gate?) {
      await Future.any([gate.future, cancel.then((_) => cancelled = true)]);
    }
    if (cancelled) throw const SpeechException(SpeechError.cancelled);
    if (error case final e?) {
      error = null;
      throw e;
    }
    return (text: transcript, segments: const <TranscriptSegment>[]);
  }
}

final phoneSpeechProvider = Provider<PhoneSpeech>(
  (ref) => const WhisperPhoneSpeech(),
);
