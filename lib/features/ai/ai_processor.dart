import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/settings/settings_repository.dart';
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

  RecordingsRepository get _repo => ref.read(recordingsProvider.notifier);

  /// Transcribes and summarizes [id], skipping a transcript it already has.
  /// Never throws: failures end up on the recording.
  Future<void> process(String id) async {
    if (state.contains(id)) return;
    final recording = _repo.byId(id);
    final path = recording?.filePath;
    if (recording == null || path == null) return;

    state = {...state, id};
    final ai = ref.read(aiServiceProvider);
    try {
      var transcript = recording.transcript;
      if (transcript == null) {
        _set(id, AiStatus.transcribing);
        transcript = await ai.transcribe(
          path,
          language: ref.read(settingsProvider).spokenLanguage.code,
        );
        if (!ref.mounted) return;
        _repo.update(id, (r) => r.copyWith(transcript: transcript));
      }
      if (transcript.trim().isEmpty) {
        _fail(id, ref.read(l10nProvider).errNoSpeech);
        return;
      }
      _set(id, AiStatus.summarizing);
      final summary = await ai.summarize(transcript, name: recording.name);
      if (!ref.mounted) return;
      _repo.update(
        id,
        (r) => r.copyWith(
          summary: summary,
          aiStatus: AiStatus.done,
          clearError: true,
        ),
      );
    } on AiFailure catch (e) {
      if (ref.mounted) _fail(id, e.localized(ref.read(l10nProvider)));
    } on Object catch (e, st) {
      debugPrint('AI processing failed for $id: $e\n$st');
      if (ref.mounted) {
        _fail(id, ref.read(l10nProvider).errSomethingTryAgain);
      }
    } finally {
      if (ref.mounted) state = {...state}..remove(id);
    }
  }

  void _set(String id, AiStatus status) =>
      _repo.update(id, (r) => r.copyWith(aiStatus: status, clearError: true));

  void _fail(String id, String message) => _repo.update(
    id,
    (r) => r.copyWith(aiStatus: AiStatus.failed, aiError: message),
  );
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
