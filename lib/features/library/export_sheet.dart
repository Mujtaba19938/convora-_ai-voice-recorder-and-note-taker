import 'dart:async';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/export.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Whether [r] has anything to export or share.
bool canExport(Recording r) =>
    r.summary != null ||
    (r.transcript?.trim().isNotEmpty ?? false) ||
    r.hasAudio;

/// The audio type of the file at [path], from its extension.
String audioMimeType(String path) =>
    switch (path.split('.').last.toLowerCase()) {
      'm4a' || 'mp4' || 'aac' => 'audio/mp4',
      'ogg' || 'opus' => 'audio/ogg',
      'mp3' => 'audio/mpeg',
      'wav' => 'audio/wav',
      'webm' => 'audio/webm',
      _ => 'audio/*',
    };

/// Lets the user pick what to export and how, then opens the share sheet.
Future<void> showExportSheet(BuildContext context, Recording recording) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _ExportSheet(recording: recording),
    );

class _ExportSheet extends ConsumerStatefulWidget {
  const new({required this.recording});

  final Recording recording;

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  late final bool _hasSummary = widget.recording.summary != null;
  late final bool _hasTranscript =
      widget.recording.transcript?.trim().isNotEmpty ?? false;
  late ExportContent _content = _hasSummary && _hasTranscript
      ? ExportContent.both
      : _hasSummary
      ? ExportContent.summary
      : ExportContent.transcript;
  ExportFormat _format = ExportFormat.pdf;
  bool _busy = false;

  /// Runs [work] and closes the sheet, unless it answers false: then the
  /// person backed out and may want another choice. [failed] is what to say
  /// when it goes wrong.
  Future<void> _run(
    UsageExport what,
    Future<bool> Function() work, {
    String? failed,
  }) async {
    final toast = Toaster.of(context);
    final l = context.l10n;
    final usage = ref.read(usageDataProvider);
    setState(() => _busy = true);
    try {
      final done = await work();
      if (done) usage.count(UsageEvent.exported(what));
      if (done && mounted) Navigator.pop(context);
    } on CloudSyncFailure {
      unawaited(toast.show(l.audioDownloadFailed, kind: ToastKind.error));
    } on Exception catch (e) {
      debugPrint('Export failed: $e');
      unawaited(toast.show(failed ?? l.exportFailed, kind: ToastKind.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final r = widget.recording;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(r.createdAt);
    final doc = buildExportDocument(
      r,
      _content,
      context.l10n,
      subtitle: '$date · ${formatLong(r.duration)}',
    );
    final share = ref.read(shareServiceProvider);
    final format = _format;
    await _run(UsageExport.document, () async {
      final bytes = await exportBytes(doc, format);
      await share.shareBytes(
        bytes,
        exportFileName(doc.title, format),
        format.mimeType,
      );
      return true;
    });
  }

  Future<void> _shareAudio() async {
    final repo = ref.read(recordingsProvider.notifier);
    final share = ref.read(shareServiceProvider);
    final id = widget.recording.id;
    await _run(UsageExport.sharedAudio, () async {
      final path = await repo.ensureAudio(id);
      if (path != null) {
        await share.shareFile(path, mimeType: audioMimeType(path));
      }
      return true;
    });
  }

  /// Saves a copy of the audio where the person picks, named after the
  /// recording.
  Future<void> _saveAudio() async {
    final repo = ref.read(recordingsProvider.notifier);
    final share = ref.read(shareServiceProvider);
    final toast = Toaster.of(context);
    final l = context.l10n;
    final r = widget.recording;
    await _run(UsageExport.savedAudio, () async {
      final path = await repo.ensureAudio(r.id);
      if (path == null) {
        unawaited(toast.show(l.audioSaveFailed, kind: ToastKind.error));
        return false;
      }
      final saved = await share.saveFile(
        path,
        '${safeFileName(r.summary?.title ?? r.name)}.${path.split('.').last}',
        audioMimeType(path),
      );
      if (saved) unawaited(toast.show(l.audioSaved));
      return saved;
    }, failed: l.audioSaveFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final canDoc = _hasSummary || _hasTranscript;

    Widget label(String value) => Padding(
      padding: const EdgeInsets.only(bottom: Space.sm, top: Space.md),
      child: Text(
        value,
        style: text.labelLarge?.copyWith(color: tokens.inkMuted),
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l.exportShare, style: text.titleLarge),
            ),
            if (canDoc) ...[
              if (_hasSummary && _hasTranscript) ...[
                label(l.exportInclude),
                SegmentedButton<ExportContent>(
                  segments: [
                    ButtonSegment(
                      value: ExportContent.summary,
                      label: Text(l.summary),
                    ),
                    ButtonSegment(
                      value: ExportContent.transcript,
                      label: Text(l.transcript),
                    ),
                    ButtonSegment(
                      value: ExportContent.both,
                      label: Text(l.exportBoth),
                    ),
                  ],
                  selected: {_content},
                  showSelectedIcon: false,
                  onSelectionChanged: _busy
                      ? null
                      : (s) => setState(() => _content = s.first),
                ),
              ],
              label(l.exportFormat),
              SegmentedButton<ExportFormat>(
                segments: [
                  ButtonSegment(
                    value: ExportFormat.pdf,
                    label: Text(l.formatPdf),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                  ),
                  ButtonSegment(
                    value: ExportFormat.word,
                    label: Text(l.formatWord),
                    icon: const Icon(Icons.description_outlined),
                  ),
                  ButtonSegment(
                    value: ExportFormat.text,
                    label: Text(l.formatText),
                    icon: const Icon(Icons.notes_rounded),
                  ),
                ],
                selected: {_format},
                showSelectedIcon: false,
                onSelectionChanged: _busy
                    ? null
                    : (s) => setState(() => _format = s.first),
              ),
              const SizedBox(height: Space.lg),
              FilledButton.icon(
                onPressed: _busy ? null : () => unawaited(_export()),
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator.adaptive(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.ios_share_rounded),
                label: Text(l.share),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(kMinTap + 8),
                  shape: const StadiumBorder(),
                ),
              ),
            ],
            if (widget.recording.hasAudio) ...[
              const SizedBox(height: Space.sm),
              TextButton.icon(
                onPressed: _busy ? null : () => unawaited(_saveAudio()),
                icon: const Icon(Icons.download_rounded),
                label: Text(l.saveAudio),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(kMinTap),
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => unawaited(_shareAudio()),
                icon: const Icon(Icons.audio_file_outlined),
                label: Text(l.shareAudio),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(kMinTap),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
