import 'dart:async';
import 'dart:math' as math;

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/ai_report.dart';
import 'package:convora/features/ai/ai_tab.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/attachment_widgets.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/export_sheet.dart';
import 'package:convora/features/library/highlighted_text.dart';
import 'package:convora/features/library/organize.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/search.dart';
import 'package:convora/features/library/styled_notes.dart';
import 'package:convora/features/library/urdu_text.dart';
import 'package:convora/features/library/video_frames_strip.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

enum _View { summary, notes, transcript }

/// One recording: playback, its AI summary and its transcript.
class RecordingDetailScreen extends ConsumerStatefulWidget {
  const new({required this.id, super.key, this.query = '', this.openIn});

  final String id;

  /// A search to highlight, when opened from search results.
  final String query;

  /// Where the search found it, as a [SearchField] name; the transcript
  /// opens on the Transcript view.
  final String? openIn;

  @override
  ConsumerState<RecordingDetailScreen> createState() =>
      _RecordingDetailScreenState();
}

class _RecordingDetailScreenState extends ConsumerState<RecordingDetailScreen> {
  late _View _view = widget.openIn == SearchField.transcript.name
      ? _View.transcript
      : _View.summary;

  void _copy(String value, String what) {
    unawaited(Clipboard.setData(ClipboardData(text: value)));
    unawaited(Toaster.of(context).show(what));
  }

  /// Opens the AI chat pointed at this recording.
  void _askAbout(String id) {
    ref.read(chatProvider.notifier).focusOn(id);
    ref.read(aiTabModeProvider.notifier).select(AiTabMode.chat);
    ref.read(selectedTabProvider.notifier).select(AppTab.ai);
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  void initState() {
    super.initState();
    final summary = ref
        .read(recordingsProvider)
        .where((r) => r.id == widget.id)
        .firstOrNull
        ?.summary;
    if (_view == _View.summary && summary != null) {
      ref.read(usageDataProvider).count(UsageEvent.summaryOpened);
    }
  }

  /// The transcript's search matches, for the bar at the bottom.
  final _nav = ValueNotifier<_MatchNav?>(null);

  @override
  void dispose() {
    _nav.dispose();
    super.dispose();
  }

  /// Plays this recording from [at], fetching its audio first if only
  /// the backup has it.
  Future<void> _playFrom(Duration at) async {
    final toast = Toaster.of(context);
    final failed = context.l10n.audioDownloadFailed;
    try {
      final path = await ref
          .read(recordingsProvider.notifier)
          .ensureAudio(widget.id);
      if (path != null) {
        await ref.read(playbackServiceProvider).play(path, from: at);
      }
    } on CloudSyncFailure {
      unawaited(toast.show(failed, kind: ToastKind.error));
    }
  }

  void _retry() =>
      unawaited(ref.read(aiProcessorProvider.notifier).process(widget.id));

  /// Transcribes again in the language picked for this recording: a wrong
  /// guess is the usual reason to do it.
  Future<void> _redo() async {
    final toast = Toaster.of(context);
    final l = context.l10n;
    final failed = l.audioDownloadFailed;
    final current = ref.read(settingsProvider).spokenLanguage;
    final language = await showChoiceSheet<SpokenLanguage>(
      context,
      title: l.whichLanguageSpoken,
      choices: [
        for (final s in SpokenLanguage.values)
          SheetChoice(s.label(l), s, selected: s == current),
      ],
    );
    if (language == null || !mounted) return;
    try {
      await ref
          .read(aiProcessorProvider.notifier)
          .redo(widget.id, language: language);
    } on CloudSyncFailure {
      unawaited(toast.show(failed, kind: ToastKind.error));
    } on AiNetworkFailure {
      unawaited(toast.show(l.redoOffline, kind: ToastKind.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final recording = ref.watch(
      recordingsProvider.select((all) {
        for (final r in all) {
          if (r.id == widget.id) return r;
        }
        return null;
      }),
    );

    return Scaffold(
      extendBody: true,
      bottomNavigationBar: ValueListenableBuilder(
        valueListenable: _nav,
        builder: (context, nav, _) => nav == null || _view != _View.transcript
            ? const SizedBox.shrink()
            : _MatchBar(nav: nav),
      ),
      body: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: recording == null
              ? _Missing(onBack: () => context.pop())
              : ListView(
                  // Room for the search bar pinned at the bottom.
                  padding: EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.lg,
                    Space.xxl + (widget.query.isEmpty ? 0 : 72),
                  ),
                  children: [
                    Row(
                      children: [
                        CircleIconButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: context.l10n.back,
                          onPressed: () => context.pop(),
                        ),
                        const Spacer(),
                        if (canExport(recording)) ...[
                          CircleIconButton(
                            icon: Icons.ios_share_rounded,
                            tooltip: context.l10n.exportShare,
                            onPressed: () =>
                                unawaited(showExportSheet(context, recording)),
                          ),
                          const SizedBox(width: Space.sm),
                        ],
                        CircleIconButton(
                          icon: recording.starred
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          tooltip: recording.starred
                              ? context.l10n.unstar
                              : context.l10n.star,
                          foreground: recording.starred ? tokens.brand : null,
                          onPressed: () => ref
                              .read(recordingsProvider.notifier)
                              .setStarred(
                                recording.id,
                                starred: !recording.starred,
                              ),
                        ),
                        const SizedBox(width: Space.sm),
                        CircleIconButton(
                          icon: Icons.drive_file_move_outlined,
                          tooltip: recording.folder == null
                              ? context.l10n.moveToFolder
                              : '${context.l10n.moveToFolder} '
                                    '(${recording.folder})',
                          onPressed: () =>
                              pickFolderLater(context, ref, recording),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.lg),
                    _Header(recording: recording),
                    _PlayerBar(recording: recording),
                    if (recording.marks.isNotEmpty && recording.hasAudio) ...[
                      const SizedBox(height: Space.md),
                      _MarksRow(
                        marks: recording.marks,
                        onPlay: (at) => unawaited(_playFrom(at)),
                      ),
                    ],
                    const SizedBox(height: Space.lg),
                    SegmentedButton<_View>(
                      segments: [
                        ButtonSegment(
                          value: _View.summary,
                          label: Text(context.l10n.summary),
                        ),
                        ButtonSegment(
                          value: _View.notes,
                          label: Text(context.l10n.notesTab),
                        ),
                        ButtonSegment(
                          value: _View.transcript,
                          label: Text(context.l10n.transcript),
                        ),
                      ],
                      selected: {_view},
                      // Three labels need the room icons and the tick take.
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _view = s.first),
                    ),
                    const SizedBox(height: Space.lg),
                    GlassSurface(
                      tint: AppTokens.of(context).surfaceCard
                          .withValues(alpha: 0.85),
                      padding: const EdgeInsets.all(Space.lg),
                      child: switch (_view) {
                        _View.summary => _SummaryBody(
                          recording: recording,
                          query: widget.query,
                          onRetry: _retry,
                          onCopy: (s) => _copy(s, context.l10n.summaryCopied),
                        ),
                        _View.notes => StyledNotesBody(recording: recording),
                        _View.transcript => _TranscriptBody(
                          recording: recording,
                          nav: _nav,
                          query: widget.query,
                          playback: ref.watch(playbackServiceProvider),
                          onPlayFrom: (at) => unawaited(_playFrom(at)),
                          onRetry: _retry,
                          onRedo: () => unawaited(_redo()),
                          onTranslate: () => ref
                              .read(aiProcessorProvider.notifier)
                              .translate(widget.id),
                          onCopy: (s) =>
                              _copy(s, context.l10n.transcriptCopied),
                        ),
                      },
                    ),
                    if (recording.frames.isNotEmpty) ...[
                      const SizedBox(height: Space.md),
                      GlassSurface(
                        tint: AppTokens.of(context).surfaceCard
                            .withValues(alpha: 0.85),
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          Space.lg,
                          Space.md,
                          Space.sm,
                          Space.md,
                        ),
                        child: VideoFramesStrip(
                          frames: recording.frames,
                          onPlayFrom: (at) => unawaited(_playFrom(at)),
                        ),
                      ),
                    ],
                    const SizedBox(height: Space.md),
                    GlassSurface(
                      tint: AppTokens.of(context).surfaceCard
                          .withValues(alpha: 0.85),
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.lg,
                        Space.sm,
                        Space.sm,
                        Space.md,
                      ),
                      child: AttachmentsSection(recording: recording),
                    ),
                    if (chatReadyRecordings([recording]).isNotEmpty) ...[
                      const SizedBox(height: Space.md),
                      FilledButton.tonalIcon(
                        onPressed: () => _askAbout(recording.id),
                        icon: const Icon(Icons.forum_outlined),
                        label: Text(context.l10n.askAboutRecording),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(kMinTap + 8),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ],
                    if (recording.summary == null &&
                        recording.aiStatus == AiStatus.none)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.md),
                        child: Text(
                          context.l10n.notProcessed,
                          style: text.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  const new({required this.recording});

  final Recording recording;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  bool _downloading = false;

  Future<void> _play() async {
    final playback = ref.read(playbackServiceProvider);
    final toast = Toaster.of(context);
    final failed = context.l10n.audioDownloadFailed;
    setState(() => _downloading = true);
    try {
      final path = await ref
          .read(recordingsProvider.notifier)
          .ensureAudio(widget.recording.id);
      if (path != null) await playback.play(path);
    } on CloudSyncFailure {
      unawaited(toast.show(failed, kind: ToastKind.error));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recording = widget.recording;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final playback = ref.watch(playbackServiceProvider);
    final path = recording.filePath;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(recording.createdAt);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tap the name to rename the recording.
              Semantics(
                header: true,
                button: true,
                hint: context.l10n.renameRecording,
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.sm),
                  onTap: () =>
                      unawaited(renameRecording(context, ref, recording)),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(recording.name, style: text.headlineSmall),
                      ),
                      const SizedBox(width: Space.xs),
                      ExcludeSemantics(
                        child: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.xs),
              Text(
                '$date · ${formatLong(recording.duration)}',
                style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
              ),
            ],
          ),
        ),
        if (_downloading)
          Semantics(
            label: context.l10n.downloadingAudio,
            child: SizedBox.square(
              dimension: 48,
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation(tokens.brand),
                ),
              ),
            ),
          )
        else if (recording.hasAudio)
          ValueListenableBuilder<String?>(
            valueListenable: playback.current,
            builder: (context, current, _) {
              final playing = path != null && current == path;
              return CircleIconButton(
                icon: playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                tooltip: playing ? context.l10n.stop : context.l10n.play,
                background: tokens.brand,
                foreground: Colors.white,
                onPressed: () => unawaited(playing ? playback.stop() : _play()),
              );
            },
          ),
      ],
    );
  }
}

class _SummaryBody extends StatelessWidget {
  const new({
    required this.recording,
    required this.onRetry,
    required this.onCopy,
    this.query = '',
  });

  final Recording recording;
  final String query;
  final VoidCallback onRetry;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final summary = recording.summary;
    if (summary == null) {
      return _Progress(recording: recording, onRetry: onRetry);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Builder(
                builder: (context) {
                  final title = summary.title.isEmpty
                      ? recording.name
                      : summary.title;
                  return HighlightedText(
                    title,
                    ranges: findMatches(title, query),
                    style: text.titleMedium,
                  );
                },
              ),
            ),
            IconButton(
              tooltip: context.l10n.copySummary,
              icon: const Icon(Icons.copy_rounded),
              onPressed: () => onCopy(
                summary.toPlainText(
                  keyPointsHeading: context.l10n.keyPoints,
                  actionItemsHeading: context.l10n.actionItems,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        HighlightedText(
          summary.overview,
          ranges: findMatches(summary.overview, query),
          style: text.bodyMedium,
        ),
        _Bullets(
          title: context.l10n.keyPoints,
          items: summary.keyPoints,
          query: query,
        ),
        if (summary.actionItems.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          Semantics(
            header: true,
            child: Text(context.l10n.actionItems, style: text.titleSmall),
          ),
          for (final (i, item) in summary.actionItems.indexed)
            TodoTile(
              key: ValueKey('${recording.id}#$i'),
              todo: RecordingTodo(recording.id, i),
              item: item,
            ),
        ],
        const SizedBox(height: Space.md),
        Row(
          children: [
            const Expanded(child: AiLabel()),
            ReportAiButton(
              kind: AiContentKind.summary,
              text: summary.toPlainText(
                keyPointsHeading: context.l10n.keyPoints,
                actionItemsHeading: context.l10n.actionItems,
              ),
              recordingId: recording.id,
            ),
          ],
        ),
      ],
    );
  }
}

class _Bullets extends StatelessWidget {
  const new({required this.title, required this.items, this.query = ''});

  final String title;
  final List<String> items;
  final String query;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: text.titleSmall)),
          const SizedBox(height: Space.sm),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: 7,
                      end: Space.sm,
                    ),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(
                    child: HighlightedText(
                      item,
                      ranges: findMatches(item, query),
                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TranscriptBody extends StatefulWidget {
  const new({
    required this.recording,
    required this.onRetry,
    required this.onRedo,
    required this.onTranslate,
    required this.onCopy,
    required this.nav,
    required this.playback,
    required this.onPlayFrom,
    this.query = '',
  });

  final Recording recording;
  final String query;

  /// What's playing, to mark the line being heard.
  final PlaybackService playback;

  /// Plays the recording from a line's start.
  final ValueChanged<Duration> onPlayFrom;

  /// Where this view tells the screen about its search matches.
  final ValueNotifier<_MatchNav?> nav;
  final VoidCallback onRetry;
  final VoidCallback onRedo;

  /// Translates the transcript into English; why it failed, or null.
  final Future<String?> Function() onTranslate;
  final ValueChanged<String> onCopy;

  @override
  State<_TranscriptBody> createState() => _TranscriptBodyState();
}

/// Which text the transcript card shows.
enum _Shown { converted, original, english }

class _TranscriptBodyState extends State<_TranscriptBody> {
  _Shown _view = _Shown.converted;
  bool _translating = false;

  bool get _showOriginal => _view == _Shown.original;

  bool _hasMark(List<TranscriptSegment> timed, int i) =>
      _hasMarkIn(widget.recording.marks, timed, i);

  /// Which search match is picked out, and the paragraph keys used to
  /// scroll to it.
  int _current = 0;
  final _keys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Tells the screen about [total] matches with [current] picked.
  void _publish(int current, int total) {
    final next = total == 0
        ? null
        : _MatchNav(
            current: current,
            total: total,
            previous: () => _step(-1, total),
            next: () => _step(1, total),
          );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.nav.value != next) widget.nav.value = next;
    });
  }

  /// Scrolls the current match into view.
  void _reveal() {
    if (!mounted) return;
    final transcript = _shown;
    if (transcript == null) return;
    final matches = findMatches(transcript, widget.query);
    if (matches.isEmpty) return;
    final match = matches[_current.clamp(0, matches.length - 1)];
    var start = 0;
    for (final (i, line) in transcript.split('\n').indexed) {
      final end = start + line.length;
      if (match.start >= start && match.start <= end) {
        final render = _paragraphIn(
          _keys[i]?.currentContext?.findRenderObject(),
        );
        if (render != null) {
          final boxes = render.getBoxesForSelection(
            TextSelection(
              baseOffset: match.start - start,
              extentOffset: match.end - start,
            ),
          );
          render.showOnScreen(
            rect: boxes.isEmpty ? null : boxes.first.toRect().inflate(48),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
          );
        }
        return;
      }
      start = end + 1;
    }
  }

  /// The text's paragraph: [object] itself, or under the wrappers a
  /// [SelectionArea] adds.
  static RenderParagraph? _paragraphIn(RenderObject? object) {
    if (object == null || object is RenderParagraph) {
      return object as RenderParagraph?;
    }
    RenderParagraph? found;
    object.visitChildren((child) => found ??= _paragraphIn(child));
    return found;
  }

  void _step(int delta, int total) {
    if (!mounted) return;
    setState(() => _current = (_current + delta) % total);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// The timed lines, when the shown text is the transcriber's own: a
  /// rewritten transcript doesn't line up with the audio.
  List<TranscriptSegment>? get _timed {
    final r = widget.recording;
    if (r.segments.isEmpty || !r.hasAudio) return null;
    if (_view == _Shown.english && r.translation != null) return null;
    return r.originalTranscript == null || _showOriginal ? r.segments : null;
  }

  /// The text for the chosen view.
  String _textFor(Recording r) {
    final converted = r.transcript ?? '';
    return switch (_view) {
      _Shown.english => r.translation ?? converted,
      _Shown.original => r.originalTranscript ?? converted,
      _Shown.converted => converted,
    };
  }

  /// Whether to offer an English translation: an Urdu transcript, in any
  /// script, that hasn't been translated yet.
  bool _canTranslate(Recording r) {
    if (r.translation != null || r.isProcessing) return false;
    final t = r.transcript ?? '';
    if (t.trim().isEmpty) return false;
    return looksUrdu(t) || looksUrdu(r.originalTranscript ?? '');
  }

  Future<void> _translate() async {
    final toast = Toaster.of(context);
    setState(() => _translating = true);
    final problem = await widget.onTranslate();
    if (!mounted) return;
    setState(() {
      _translating = false;
      // The saved translation reaches this card on its next build.
      if (problem == null) {
        _view = _Shown.english;
        _current = 0;
      }
    });
    if (problem != null) {
      unawaited(toast.show(problem, kind: ToastKind.error));
    }
  }

  void _pick(_Shown view) {
    setState(() {
      _view = view;
      _current = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// The text on screen: the timed lines one per line, or the transcript.
  String? get _shown {
    if (_timed case final timed?) {
      return [for (final s in timed) s.text].join('\n');
    }
    if (widget.recording.transcript == null) return null;
    return _textFor(widget.recording);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final recording = widget.recording;
    final converted = recording.transcript;
    if (converted == null) {
      return _Progress(recording: recording, onRetry: widget.onRetry);
    }
    final original = recording.originalTranscript;
    final translation = recording.translation;
    final transcript = _textFor(recording);
    final timed = _timed;
    final views = [
      _Shown.converted,
      if (original != null) _Shown.original,
      if (translation != null) _Shown.english,
    ];
    final shown = _shown ?? transcript;
    final matches = findMatches(shown, widget.query);
    if (matches.isEmpty) _publish(0, 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(l.transcript, style: text.titleMedium)),
            IconButton(
              tooltip: l.copyTranscript,
              icon: const Icon(Icons.copy_rounded),
              onPressed: () => widget.onCopy(transcript),
            ),
          ],
        ),
        if (views.length > 1) ...[
          const SizedBox(height: Space.sm),
          SegmentedButton<_Shown>(
            segments: [
              for (final v in views)
                ButtonSegment(
                  value: v,
                  label: Text(switch (v) {
                    // Without a rewrite, the transcript is the original.
                    _Shown.converted =>
                      original == null ? l.showOriginal : l.showConverted,
                    _Shown.original => l.showOriginal,
                    _Shown.english => l.showEnglish,
                  }),
                ),
            ],
            selected: {if (views.contains(_view)) _view else _Shown.converted},
            showSelectedIcon: false,
            onSelectionChanged: (s) => _pick(s.first),
          ),
        ],
        if (_canTranslate(recording)) ...[
          const SizedBox(height: Space.sm),
          if (_translating)
            Row(
              children: [
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: Space.sm),
                Text(l.translating, style: text.bodyMedium),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: () => unawaited(_translate()),
              icon: const Icon(Icons.translate_rounded),
              label: Text(l.translateToEnglish),
            ),
        ],
        const SizedBox(height: Space.sm),
        if (timed != null) ...[
          Text(
            l.tapLineToPlay,
            style: text.bodySmall?.copyWith(
              color: AppTokens.of(context).inkMuted,
            ),
          ),
          const SizedBox(height: Space.sm),
        ],
        if (matches.isNotEmpty || timed != null)
          _withMatches(context, shown, matches, timed)
        else
          SelectableText(
            transcript.isEmpty ? l.noSpeechFound : transcript,
            style: text.bodyMedium?.copyWith(height: 1.5),
          ),
        if (recording.hasAudio && !recording.isProcessing) ...[
          const SizedBox(height: Space.md),
          TextButton.icon(
            onPressed: widget.onRedo,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l.transcribeAgain),
          ),
        ],
      ],
    );
  }
}

extension on _TranscriptBodyState {
  /// The transcript a paragraph at a time with the matches picked out;
  /// still selectable as one text.
  Widget _withMatches(
    BuildContext context,
    String transcript,
    List<TextRange> matches,
    List<TranscriptSegment>? timed,
  ) {
    final text = Theme.of(context).textTheme;
    final current = matches.isEmpty
        ? -1
        : _current.clamp(0, matches.length - 1);
    if (matches.isNotEmpty) _publish(current, matches.length);
    final paragraphs = <Widget>[];
    var start = 0;
    for (final (i, line) in transcript.split('\n').indexed) {
      final end = start + line.length;
      final here = <TextRange>[];
      int? picked;
      for (final (m, r) in matches.indexed) {
        if (r.start >= start && r.end <= end) {
          if (m == current) picked = here.length;
          here.add(TextRange(start: r.start - start, end: r.end - start));
        }
      }
      final key = _keys.putIfAbsent(i, GlobalKey.new);
      final rich = Text.rich(
        key: key,
        TextSpan(
          children: highlightSpans(context, line, here, current: picked),
        ),
        style: text.bodyMedium?.copyWith(height: 1.5),
      );
      paragraphs.add(
        timed == null
            ? rich
            : _TimedLine(
                segment: timed[i],
                playing: false,
                flagged: _hasMark(timed, i),
                onPlay: widget.onPlayFrom,
                child: rich,
              ),
      );
      start = end + 1;
    }
    if (timed == null) {
      return SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: paragraphs,
        ),
      );
    }
    final path = widget.recording.filePath;
    // Only the playing mark follows playback; the lines stay as built.
    return SelectionArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.playback.current,
          widget.playback.position,
        ]),
        builder: (context, _) {
          final playing = path != null && widget.playback.current.value == path;
          final at = widget.playback.position.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, line) in paragraphs.indexed)
                if (line is _TimedLine)
                  line.marked(
                    playing &&
                        at >= timed[i].start &&
                        (at < timed[i].end ||
                            (i + 1 < timed.length && at < timed[i + 1].start)),
                  )
                else
                  line,
            ],
          );
        },
      ),
    );
  }
}

/// Whether a mark falls in line [i] of [timed]: from its start (or the
/// recording's start, for the first) up to the next line's start.
bool _hasMarkIn(List<Duration> marks, List<TranscriptSegment> timed, int i) {
  final from = i == 0 ? Duration.zero : timed[i].start;
  final to = i + 1 < timed.length ? timed[i + 1].start : null;
  return marks.any((m) => m >= from && (to == null || m < to));
}

/// One timed line of the transcript: its start time, and a tap plays
/// from there.
class _TimedLine extends StatelessWidget {
  const new({
    required this.segment,
    required this.playing,
    required this.onPlay,
    required this.child,
    this.flagged = false,
  });

  final TranscriptSegment segment;
  final bool playing;

  /// Whether a moment marked while recording falls in this line.
  final bool flagged;
  final ValueChanged<Duration> onPlay;
  final Widget child;

  /// This line, marked as the one being heard or not.
  _TimedLine marked(bool playing) => playing == this.playing
      ? this
      : _TimedLine(
          segment: segment,
          playing: playing,
          flagged: flagged,
          onPlay: onPlay,
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final time = clockTime(segment.start);
    return Semantics(
      button: true,
      selected: playing,
      label: flagged
          ? '${context.l10n.playFrom(time)}, ${context.l10n.markMoment}'
          : context.l10n.playFrom(time),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: () => onPlay(segment.start),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: kMinTap),
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: Space.xs,
            ),
            decoration: BoxDecoration(
              color: playing ? tokens.brand.withValues(alpha: 0.14) : null,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            time,
                            style: text.labelMedium?.copyWith(
                              color: tokens.brand,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (flagged)
                            Icon(
                              Icons.flag_rounded,
                              size: 16,
                              color: tokens.recordDot,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown under the header while this recording plays: where it is, skip
/// back and forward, pause, and the speed.
class _PlayerBar extends ConsumerStatefulWidget {
  const new({required this.recording});

  final Recording recording;

  @override
  ConsumerState<_PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends ConsumerState<_PlayerBar> {
  /// Where the slider is while being dragged; null otherwise.
  double? _dragMs;

  static const _skip = Duration(seconds: 10);

  void _nextSpeed(double current) {
    final i = playbackSpeeds.indexOf(current);
    ref
        .read(settingsProvider.notifier)
        .setPlaybackSpeed(playbackSpeeds[(i + 1) % playbackSpeeds.length]);
  }

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(playbackServiceProvider);
    final speed = ref.watch(settingsProvider.select((s) => s.playbackSpeed));
    final path = widget.recording.filePath;
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([
        playback.current,
        playback.position,
        playback.duration,
        playback.playing,
      ]),
      builder: (context, _) {
        if (path == null || playback.current.value != path) {
          return const SizedBox.shrink();
        }
        // Until the player reports the length, the saved one stands in.
        final reported = playback.duration.value;
        final total = reported > Duration.zero
            ? reported
            : widget.recording.duration;
        final totalMs = math.max(1, total.inMilliseconds).toDouble();
        final at = playback.position.value;
        final value = (_dragMs ?? at.inMilliseconds.toDouble()).clamp(
          0.0,
          totalMs,
        );
        final shown = Duration(milliseconds: value.round());
        final playing = playback.playing.value;
        final tabular = text.labelMedium?.copyWith(
          color: tokens.inkMuted,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
        return Padding(
          padding: const EdgeInsets.only(top: Space.md),
          child: GlassSurface(
            tint: tokens.surfaceCard.withValues(alpha: 0.85),
            padding: const EdgeInsets.fromLTRB(
              Space.sm,
              Space.xs,
              Space.sm,
              Space.sm,
            ),
            child: Column(
              children: [
                Slider(
                  value: value,
                  max: totalMs,
                  label: clockTime(shown),
                  semanticFormatterCallback: (v) =>
                      clockTime(Duration(milliseconds: v.round())),
                  onChanged: (v) => setState(() => _dragMs = v),
                  onChangeEnd: (v) {
                    setState(() => _dragMs = null);
                    unawaited(playback.seek(Duration(milliseconds: v.round())));
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  child: Row(
                    children: [
                      Text(clockTime(shown), style: tabular),
                      const Spacer(),
                      Text(clockTime(total), style: tabular),
                    ],
                  ),
                ),
                const SizedBox(height: Space.xs),
                Row(
                  children: [
                    Tooltip(
                      message: l.playbackSpeedLabel(speedLabel(speed)),
                      child: TextButton(
                        onPressed: () => _nextSpeed(speed),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(kMinTap + 16, kMinTap),
                          shape: const StadiumBorder(),
                          backgroundColor: tokens.brand.withValues(alpha: 0.12),
                        ),
                        child: Text(
                          speedLabel(speed),
                          // "1.5×" reads left to right in every language.
                          textDirection: TextDirection.ltr,
                          semanticsLabel: l.playbackSpeedLabel(
                            speedLabel(speed),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: l.skipBack10,
                      icon: const Icon(Icons.replay_10_rounded),
                      onPressed: () => unawaited(playback.seek(at - _skip)),
                    ),
                    const SizedBox(width: Space.xs),
                    IconButton.filled(
                      tooltip: playing ? l.pause : l.resume,
                      style: IconButton.styleFrom(
                        backgroundColor: tokens.brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.square(52),
                      ),
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      onPressed: () => unawaited(
                        playing ? playback.pause() : playback.resume(),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    IconButton(
                      tooltip: l.skipForward10,
                      icon: const Icon(Icons.forward_10_rounded),
                      onPressed: () => unawaited(playback.seek(at + _skip)),
                    ),
                    const Spacer(),
                    // Balances the speed button, keeping the controls
                    // centred.
                    const SizedBox(width: kMinTap + 16),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// "1×", "1.25×", "0.75×".
String speedLabel(double speed) =>
    '${speed == speed.roundToDouble() ? speed.toInt() : speed}×';

/// The moments marked while recording; a tap plays from just before one.
class _MarksRow extends StatelessWidget {
  const new({required this.marks, required this.onPlay});

  final List<Duration> marks;
  final ValueChanged<Duration> onPlay;

  /// How much before a mark playback starts, to catch the lead-in.
  static const lead = Duration(seconds: 2);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            l.marksTitle,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: tokens.inkMuted),
          ),
        ),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final m in marks)
              ActionChip(
                avatar: Icon(
                  Icons.flag_rounded,
                  size: 18,
                  color: tokens.recordDot,
                ),
                label: Text(clockTime(m)),
                tooltip: l.playFromMark(clockTime(m)),
                onPressed: () => onPlay(m > lead ? m - lead : Duration.zero),
              ),
          ],
        ),
      ],
    );
  }
}

/// "1:05", or "1:02:05" past an hour.
String clockTime(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final m = d.inMinutes % 60;
  final s = two(d.inSeconds % 60);
  return d.inHours > 0 ? '${d.inHours}:${two(m)}:$s' : '$m:$s';
}

/// The transcript's search matches and how to step between them.
@immutable
class _MatchNav {
  const new({
    required this.current,
    required this.total,
    required this.previous,
    required this.next,
  });

  final int current;
  final int total;
  final VoidCallback previous;
  final VoidCallback next;

  @override
  bool operator ==(Object other) =>
      other is _MatchNav && other.current == current && other.total == total;

  @override
  int get hashCode => Object.hash(current, total);
}

/// "2 of 5" with up and down, pinned to the bottom while the transcript
/// scrolls.
class _MatchBar extends StatelessWidget {
  const new({required this.nav});

  final _MatchNav nav;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
        child: GlassSurface(
          radius: Radii.pill,
          tint: tokens.surfaceCard.withValues(alpha: 0.95),
          padding: const EdgeInsetsDirectional.only(start: Space.lg),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, size: 18),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l.matchOf(nav.current + 1, nav.total),
                    style: text.titleSmall,
                  ),
                ),
              ),
              IconButton(
                tooltip: l.previousMatch,
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
                onPressed: nav.previous,
              ),
              IconButton(
                tooltip: l.nextMatch,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                onPressed: nav.next,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// In-progress, failed or not-started state for a missing result.
class _Progress extends ConsumerWidget {
  const new({required this.recording, required this.onRetry});

  final Recording recording;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final here = ref.watch(
      offlineModeProvider.select((o) => o.working[recording.id]),
    );
    final (String label, bool busy) = switch (recording.aiStatus) {
      AiStatus.transcribing when here != null => (
        l.transcribingOnPhone(here),
        true,
      ),
      AiStatus.transcribing => (l.transcribingRecording, true),
      AiStatus.rewriting => (l.rewritingTranscript, true),
      AiStatus.summarizing => (l.writingSummary, true),
      AiStatus.waiting when recording.transcript != null => (
        l.summaryWaiting,
        false,
      ),
      AiStatus.waiting => (l.waitingForInternet, false),
      AiStatus.failed => (aiErrorText(l, recording.aiError), false),
      AiStatus.none || AiStatus.done => (l.noAiResults, false),
    };
    return Column(
      children: [
        const SizedBox(height: Space.md),
        if (busy)
          CircularProgressIndicator.adaptive(
            valueColor: AlwaysStoppedAnimation(tokens.brand),
          )
        else
          Icon(
            switch (recording.aiStatus) {
              AiStatus.failed => Icons.error_outline_rounded,
              AiStatus.waiting => Icons.cloud_off_rounded,
              _ => Icons.auto_awesome,
            },
            color: switch (recording.aiStatus) {
              AiStatus.failed => tokens.recordDot,
              AiStatus.waiting => tokens.inkMuted,
              _ => tokens.brand,
            },
            size: 32,
          ),
        const SizedBox(height: Space.md),
        Text(label, textAlign: TextAlign.center, style: text.bodyMedium),
        if (!busy && recording.filePath != null) ...[
          const SizedBox(height: Space.md),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(switch (recording.aiStatus) {
              AiStatus.failed => l.tryAgain,
              AiStatus.waiting => l.tryNow,
              _ => l.transcribeAndSummarize,
            }),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.inkButton,
              foregroundColor: tokens.onInkButton,
              minimumSize: const Size(0, kMinTap),
              shape: const StadiumBorder(),
            ),
          ),
        ],
        const SizedBox(height: Space.md),
      ],
    );
  }
}

class _Missing extends StatelessWidget {
  const new({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l10n.recordingDeleted),
          const SizedBox(height: Space.md),
          TextButton(onPressed: onBack, child: Text(context.l10n.goBack)),
        ],
      ),
    );
  }
}
