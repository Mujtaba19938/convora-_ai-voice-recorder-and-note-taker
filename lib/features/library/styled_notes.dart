import 'dart:async';
import 'dart:convert';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_report.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/export.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// [style]'s name for the user, e.g. "Meeting minutes".
String noteStyleLabel(AppLocalizations l, NoteStyle style) => switch (style) {
  NoteStyle.minutes => l.noteStyleMinutes,
  NoteStyle.lecture => l.noteStyleLecture,
  NoteStyle.study => l.noteStyleStudy,
  NoteStyle.email => l.noteStyleEmail,
};

String _hint(AppLocalizations l, NoteStyle style) => switch (style) {
  NoteStyle.minutes => l.noteMinutesHint,
  NoteStyle.lecture => l.noteLectureHint,
  NoteStyle.study => l.noteStudyHint,
  NoteStyle.email => l.noteEmailHint,
};

IconData _icon(NoteStyle style) => switch (style) {
  NoteStyle.minutes => Icons.groups_outlined,
  NoteStyle.lecture => Icons.school_outlined,
  NoteStyle.study => Icons.style_outlined,
  NoteStyle.email => Icons.mail_outline_rounded,
};

/// Makes notes in a style from a recording's transcript and keeps them on
/// the recording. Its state is what's being written now, as
/// `recordingId|style`, so leaving the screen doesn't lose the work.
class NoteMaker extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  static String key(String id, NoteStyle style) => '$id|${style.name}';

  /// Writes [style] notes for recording [id]; throws [AiFailure] when the
  /// AI can't.
  Future<void> make(String id, NoteStyle style) async {
    final repo = ref.read(recordingsProvider.notifier);
    final recording = repo.byId(id);
    final transcript = recording?.transcript?.trim() ?? '';
    if (recording == null || (transcript.isEmpty && recording.frames.isEmpty)) {
      return;
    }
    final k = key(id, style);
    if (state.contains(k)) return;
    state = {...state, k};
    try {
      final note = await ref
          .read(aiServiceProvider)
          .makeNotes(
            transcript,
            style,
            name: recording.name,
            recordedAt: recording.createdAt,
            files: await aiFiles(
              recording.attachments,
              ref.read(attachmentFilesProvider),
              limit: ref.read(attachmentLimitProvider),
            ),
            frames: await aiFrames(
              recording.frames,
              ref.read(attachmentFilesProvider),
            ),
          );
      if (!ref.mounted) return;
      repo.update(id, (r) => r.copyWith(notes: {...r.notes, style: note}));
    } finally {
      if (ref.mounted) state = {...state}..remove(k);
    }
  }
}

final NotifierProvider<NoteMaker, Set<String>> noteMakerProvider =
    NotifierProvider<NoteMaker, Set<String>>(NoteMaker.new);

/// The Notes view of a recording: pick a style, make it, read, copy or
/// share it.
class StyledNotesBody extends ConsumerStatefulWidget {
  const new({required this.recording, super.key});

  final Recording recording;

  @override
  ConsumerState<StyledNotesBody> createState() => _StyledNotesBodyState();
}

class _StyledNotesBodyState extends ConsumerState<StyledNotesBody> {
  // Open on notes already made, else meeting minutes.
  late NoteStyle _style = NoteStyle.values.firstWhere(
    widget.recording.notes.containsKey,
    orElse: () => NoteStyle.minutes,
  );

  Future<void> _make() async {
    final l = context.l10n;
    final toast = Toaster.of(context);
    final router = GoRouter.of(context);
    try {
      await ref
          .read(noteMakerProvider.notifier)
          .make(widget.recording.id, _style);
    } on AiPlanLimit catch (e) {
      unawaited(ref.read(planProvider.notifier).refresh());
      unawaited(
        toast.show(
          e.localized(l),
          kind: ToastKind.info,
          actionLabel: l.seePlans,
          onAction: () => unawaited(router.push('/plans')),
        ),
      );
    } on AiFailure catch (e) {
      unawaited(toast.show(e.localized(l), kind: ToastKind.error));
    }
  }

  String _plain(AppLocalizations l, StyledNote note) => note.toPlainText(
    cardsHeading: l.flashcardsTitle,
    questionLabel: l.questionShort,
    answerLabel: l.answerShort,
  );

  void _copy(StyledNote note) {
    final l = context.l10n;
    unawaited(Clipboard.setData(ClipboardData(text: _plain(l, note))));
    unawaited(Toaster.of(context).show(l.notesCopied));
  }

  Future<void> _share(StyledNote note) async {
    final l = context.l10n;
    final name = '${noteStyleLabel(l, _style)} - ${widget.recording.name}'
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .trim();
    await ref
        .read(shareServiceProvider)
        .shareBytes(
          Uint8List.fromList(utf8.encode(_plain(l, note))),
          '$name.txt',
          'text/plain',
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final recording = widget.recording;
    final note = recording.notes[_style];
    final busy = ref
        .watch(noteMakerProvider)
        .contains(NoteMaker.key(recording.id, _style));
    final canMake = (recording.transcript?.trim() ?? '').isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final s in NoteStyle.values)
              ChoiceChip(
                avatar: Icon(_icon(s), size: 18),
                label: Text(noteStyleLabel(l, s)),
                selected: s == _style,
                showCheckmark: false,
                onSelected: (_) => setState(() => _style = s),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator.adaptive(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation(tokens.brand),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(child: Text(l.makingNotes)),
              ],
            ),
          )
        else if (note == null) ...[
          Text(
            _hint(l, _style),
            style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: Space.md),
          if (canMake)
            FilledButton.icon(
              onPressed: () => unawaited(_make()),
              icon: Icon(_icon(_style)),
              label: Text(l.makeNotes),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.brand,
                minimumSize: const Size.fromHeight(kMinTap),
              ),
            )
          else
            Text(l.notesNeedTranscript, style: text.bodySmall),
        ] else ...[
          _NoteView(
            note: note,
            recordingId: widget.recording.id,
            plainText: _plain(context.l10n, note),
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () => _copy(note),
                icon: const Icon(Icons.copy_rounded),
                label: Text(l.copyNotes),
              ),
              OutlinedButton.icon(
                onPressed: () => unawaited(_share(note)),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(l.share),
              ),
              if (canMake)
                TextButton.icon(
                  onPressed: () => unawaited(_make()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(l.remakeNotes),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _NoteView extends StatelessWidget {
  const new({
    required this.note,
    required this.recordingId,
    required this.plainText,
  });

  final StyledNote note;
  final String recordingId;

  /// The note as plain text, for a report.
  final String plainText;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note.title.isNotEmpty)
            Semantics(
              header: true,
              child: Text(note.title, style: text.titleMedium),
            ),
          for (final s in note.sections) ...[
            const SizedBox(height: Space.md),
            if (s.heading.isNotEmpty)
              Semantics(
                header: true,
                child: Text(s.heading, style: text.titleSmall),
              ),
            if (s.text.isNotEmpty) ...[
              const SizedBox(height: Space.xs),
              Text(s.text, style: text.bodyMedium),
            ],
            for (final b in s.bullets)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: Space.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('•  ', style: text.bodyMedium),
                    Expanded(child: Text(b, style: text.bodyMedium)),
                  ],
                ),
              ),
          ],
          if (note.flashcards.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            Semantics(
              header: true,
              child: Text(l.flashcardsTitle, style: text.titleSmall),
            ),
            const SizedBox(height: Space.sm),
            for (final c in note.flashcards)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: _Flashcard(card: c),
              ),
          ],
          const SizedBox(height: Space.sm),
          Row(
            children: [
              const Expanded(child: AiLabel()),
              ReportAiButton(
                kind: AiContentKind.notes,
                text: plainText,
                recordingId: recordingId,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A question; tap it to show the answer.
class _Flashcard extends StatefulWidget {
  const new({required this.card});

  final Flashcard card;

  @override
  State<_Flashcard> createState() => _FlashcardState();
}

class _FlashcardState extends State<_Flashcard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    return Material(
      color: tokens.brand.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.card.question, style: text.titleSmall),
              const SizedBox(height: Space.xs),
              AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                alignment: AlignmentDirectional.topStart,
                child: _open
                    ? Text(widget.card.answer, style: text.bodyMedium)
                    : Text(
                        l.tapToReveal,
                        style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
