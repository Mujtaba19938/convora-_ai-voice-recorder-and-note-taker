import 'dart:async';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the person pick voice notes or audio files from the phone's Files
/// (a WhatsApp voice note they saved, say) and adds each as a recording.
/// Each one is transcribed straight away, even with automatic transcription
/// off: that's what they picked it for.
///
/// Says how it went in a toast, and returns the ids of the recordings added.
Future<List<String>> importVoiceNotes(
  BuildContext context,
  WidgetRef ref,
) async {
  final l = context.l10n;
  final toast = Toaster.of(context);
  final files = await ref.read(audioFilePickerProvider).pick();
  if (files.isEmpty) return const [];
  final importer = ref.read(audioImporterProvider);
  final results = [
    for (final f in files) await importer.import(f, transcribe: true),
  ];
  final ids = [
    for (final r in results)
      if (r is Imported) r.id,
  ];
  final String message;
  if (ids.isNotEmpty) {
    message = results.any((r) => r is Imported && r.video)
        ? l.importedVideo
        : l.importedVoiceNote;
  } else if (results.any((r) => r is ImportFailed)) {
    message = l.importFailed;
  } else {
    message = l.pickedNotAudio;
  }
  unawaited(
    toast.show(
      message,
      kind: ids.isEmpty ? ToastKind.error : ToastKind.success,
    ),
  );
  return ids;
}
