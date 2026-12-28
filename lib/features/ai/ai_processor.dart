import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/connection.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/phone_speech.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs transcription then summarizing for a recording, saving each step.
///
/// Progress lives on the [Recording] itself, so every screen sees it. State
/// here is just the set of ids being worked on.
class AiProcessor extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// How often each recording's request was lost although the service could
  /// be reached. Past [maxDrops] it stops trying by itself, so a recording
  /// that always times out doesn't go round forever.
  final _drops = <String, int>{};
  static const maxDrops = 3;

  /// The language picked for a recording that is waiting for the internet.
  final _languages = <String, SpokenLanguage>{};

  /// Recordings this phone couldn't transcribe by itself: they wait for the
  /// internet instead of being tried here over and over.
  final _notHere = <String>{};

  /// Whether `CatchUp` can transcribe [recording] on the phone meanwhile.
  bool canTranscribeHere(Recording recording) =>
      ref.read(offlineModeProvider).isReady &&
      recording.transcript == null &&
      recording.filePath != null &&
      _offlineHears(_languageOf(recording.id)) &&
      !_notHere.contains(recording.id);

  SpokenLanguage _languageOf(String id) =>
      _languages[id] ?? ref.read(settingsProvider).spokenLanguage;

  /// Whether the phone's model knows [language]. It would write Arabic as
  /// Urdu without noticing, so someone using the app in Arabic has to say
  /// that it's Urdu or English.
  bool _offlineHears(SpokenLanguage language) => switch (language) {
    SpokenLanguage.urdu || SpokenLanguage.english => true,
    SpokenLanguage.auto =>
      ref.read(l10nProvider).localeName.split('_').first != 'ar',
    _ => false,
  };

  RecordingsRepository get _repo => ref.read(recordingsProvider.notifier);

  /// Transcribes and summarizes [id], skipping a transcript it already has.
  /// Never throws: failures end up on the recording.
  ///
  /// [language] is what was spoken, when it's not the one in Settings.
  Future<void> process(String id, {SpokenLanguage? language}) async {
    if (state.contains(id)) return;
    final recording = _repo.byId(id);
    final path = recording?.filePath;
    // A video without sound has stills but no audio: they're enough.
    if (recording == null || (path == null && recording.frames.isEmpty)) {
      return;
    }

    if (language != null) _languages[id] = language;
    state = {...state, id};
    final ai = ref.read(aiServiceProvider);
    try {
      var transcript = recording.transcript ?? (path == null ? '' : null);
      if (transcript == null && path != null) {
        _set(id, AiStatus.transcribing);
        final language = _languageOf(id);
        final spoken = language.code;
        final here = _offlineHears(language) && await _offline();
        if (!ref.mounted) return;
        final heard = here
            ? await _transcribeHere(id, path, spoken, recording.duration)
            : await ai.transcribe(
                path,
                language: spoken,
                duration: recording.duration,
              );
        if (!ref.mounted || heard == null) return;
        transcript = heard.text;
        ref
            .read(usageDataProvider)
            .count(UsageEvent.transcriptDone(onPhone: here));
        _repo.update(
          id,
          (r) => r.copyWith(transcript: heard.text, segments: heard.segments),
        );
        // The rest needs the internet.
        if (here && heard.text.isNotEmpty && await _offline()) {
          if (ref.mounted) _set(id, AiStatus.waiting);
          return;
        }
        if (!ref.mounted) return;
      }
      transcript ??= '';
      if (transcript.trim().isEmpty && recording.frames.isEmpty) {
        _fail(id, ref.read(l10nProvider).errNoSpeech, UsageFailure.noSpeech);
        return;
      }
      var text = transcript;
      final target = ref.read(settingsProvider).transcriptScript.target;
      final current = _repo.byId(id);
      if (target != null &&
          current?.originalTranscript == null &&
          text.trim().isNotEmpty) {
        _set(id, AiStatus.rewriting);
        try {
          final rewritten = await ai.rewrite(text, target);
          if (!ref.mounted) return;
          final original = text;
          text = rewritten;
          _repo.update(
            id,
            (r) =>
                r.copyWith(transcript: rewritten, originalTranscript: original),
          );
        } on AiFailure catch (e) {
          // The transcriber's text still makes a good summary.
          debugPrint('Rewriting $id failed, keeping the original: $e');
        }
      }
      _set(id, AiStatus.summarizing);
      final summary = await ai.summarize(
        text,
        name: recording.name,
        recordedAt: recording.createdAt,
        frames: await aiFrames(
          recording.frames,
          ref.read(attachmentFilesProvider),
        ),
      );
      if (!ref.mounted) return;
      _repo.update(
        id,
        (r) => r.copyWith(
          summary: summary,
          aiStatus: AiStatus.done,
          clearError: true,
        ),
      );
      _drops.remove(id);
      _languages.remove(id);
    } on AiNetworkFailure catch (e) {
      if (ref.mounted) await _waitOrFail(id, e);
    } on AiFailure catch (e) {
      if (ref.mounted) {
        _fail(id, e.localized(ref.read(l10nProvider)), UsageFailure.service);
      }
    } on Object catch (e, st) {
      debugPrint('AI processing failed for $id: $e\n$st');
      if (ref.mounted) {
        _fail(
          id,
          ref.read(l10nProvider).errSomethingTryAgain,
          UsageFailure.other,
        );
      }
    } finally {
      if (ref.mounted) state = {...state}..remove(id);
    }
  }

  /// Whether there's no internet and this phone can transcribe without it.
  Future<bool> _offline() async =>
      ref.read(offlineModeProvider).isReady &&
      !await ref.read(connectionProvider).online();

  /// Transcribes [id] on the phone. When that can't be done it waits for the
  /// internet, and this returns null.
  Future<Transcription?> _transcribeHere(
    String id,
    String path,
    String? language,
    Duration duration,
  ) async {
    final offline = ref.read(offlineModeProvider.notifier);
    // Deleted meanwhile: no point in going on.
    final gone = ref.listen(recordingsProvider, (_, all) {
      if (!all.any((r) => r.id == id)) offline.cancel(id);
    });
    try {
      return await offline.transcribe(
        id,
        path,
        duration: duration,
        language: language,
      );
    } on SpeechException catch (e) {
      debugPrint('Transcribing $id on the phone failed: $e');
      if (!ref.mounted) return null;
      if (e.error != SpeechError.cancelled) _notHere.add(id);
      _set(id, AiStatus.waiting);
      return null;
    } finally {
      gone.close();
    }
  }

  /// Drops the transcript and summary of [id] and makes them again, e.g.
  /// after changing the spoken language or how transcripts are written.
  /// [language] is what was spoken in this one, instead of the setting.
  ///
  /// Throws [CloudSyncFailure] when the audio has to come back from the
  /// backup and can't, and [AiNetworkFailure] when there's no internet: what
  /// is there already is kept then.
  Future<void> redo(String id, {SpokenLanguage? language}) async {
    if (state.contains(id)) return;
    await _repo.ensureAudio(id);
    if (!ref.mounted) return;
    // Without internet, only a transcript this phone can make again goes,
    // never a summary.
    final here =
        ref.read(offlineModeProvider).isReady &&
        _offlineHears(language ?? _languageOf(id)) &&
        _repo.byId(id)?.summary == null;
    if (!await ref.read(connectionProvider).online() && !here) {
      throw const AiNetworkFailure();
    }
    if (!ref.mounted || state.contains(id)) return;
    _repo.update(id, (r) => r.copyWith(clearAi: true, aiStatus: AiStatus.none));
    await process(id, language: language);
  }

  /// Translates the transcript of [id] into English and keeps it with
  /// the recording. Returns why it failed, or null once it's saved.
  Future<String?> translate(String id) async {
    final text = _repo.byId(id)?.transcript?.trim();
    if (text == null || text.isEmpty) return null;
    final l = ref.read(l10nProvider);
    try {
      final english = await ref
          .read(aiServiceProvider)
          .rewrite(text, 'english');
      if (!ref.mounted) return null;
      // Unless it was transcribed again meanwhile.
      if (_repo.byId(id)?.transcript?.trim() != text) return null;
      _repo.update(id, (r) => r.copyWith(translation: english.trim()));
      return null;
    } on AiFailure catch (e) {
      return e.localized(l);
    } on Object catch (e, st) {
      debugPrint('Translating $id failed: $e\n$st');
      return l.translateFailed;
    }
  }

  void _set(String id, AiStatus status) =>
      _repo.update(id, (r) => r.copyWith(aiStatus: status, clearError: true));

  /// The connection went: the recording waits for it, and `CatchUp` goes on
  /// from there. When the service can be reached after all, it's only given
  /// [maxDrops] tries.
  Future<void> _waitOrFail(String id, AiNetworkFailure e) async {
    final online = await ref.read(connectionProvider).online();
    if (!ref.mounted) return;
    if (online) {
      final drops = (_drops[id] ?? 0) + 1;
      if (drops >= maxDrops) {
        _drops.remove(id);
        _fail(id, e.localized(ref.read(l10nProvider)), UsageFailure.connection);
        return;
      }
      _drops[id] = drops;
    }
    _set(id, AiStatus.waiting);
  }

  void _fail(String id, String message, UsageFailure reason) {
    ref.read(usageDataProvider).count(UsageEvent.transcriptFailed(reason));
    _repo.update(
      id,
      (r) => r.copyWith(aiStatus: AiStatus.failed, aiError: message),
    );
  }
}

final aiProcessorProvider = NotifierProvider<AiProcessor, Set<String>>(
  AiProcessor.new,
);

/// Starts AI processing for a freshly saved recording without waiting,
/// unless the user turned automatic processing off in Settings.
void startAiProcessing(ProviderContainer container, String id) {
  if (!container.read(settingsProvider).autoProcess) return;
  unawaited(container.read(aiProcessorProvider.notifier).process(id));
}
