import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/library/organize.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

enum SaveSheetResult { saved, cancelled, dismissed }

/// Asks for a name for the finished recording at [path].
///
/// Save keeps it under the typed name and Cancel deletes the audio. Closing
/// the sheet any other way keeps it under the default name, so a stray swipe
/// never loses a recording.
Future<SaveSheetResult> showSaveRecordingSheet(
  BuildContext context, {
  required String path,
  required Duration duration,
  List<Duration> marks = const [],
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final result =
      await showModalBottomSheet<(SaveSheetResult, String?)>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.05),
        builder: (_) =>
            SaveRecordingSheet(path: path, duration: duration, marks: marks),
      ) ??
      (SaveSheetResult.dismissed, null);
  final repo = container.read(recordingsProvider.notifier);
  switch (result) {
    case (SaveSheetResult.saved, final id):
      // Added by the sheet.
      if (id != null) startAiProcessing(container, id);
    case (SaveSheetResult.cancelled, _):
      await repo.deleteOrphanAudio(path);
    case (SaveSheetResult.dismissed, _):
      saveUnderDefaultName(
        container,
        path: path,
        duration: duration,
        marks: marks,
      );
  }
  return result.$1;
}

/// Keeps the recording at [path] under the default name and starts its
/// transcript. Returns its id.
String saveUnderDefaultName(
  ProviderContainer container, {
  required String path,
  required Duration duration,
  List<Duration> marks = const [],
}) {
  final id = container
      .read(recordingsProvider.notifier)
      .add(
        name: defaultRecordingName(
          container.read(l10nProvider),
          container.read(clockProvider)(),
        ),
        duration: duration,
        filePath: path,
        marks: marks,
      );
  startAiProcessing(container, id);
  return id;
}

/// "Recording Dec 9" in the app's language.
String defaultRecordingName(AppLocalizations l, DateTime now) {
  String date;
  try {
    date = DateFormat.MMMd(l.localeName).format(now);
  } on Object {
    // Date names for this language aren't loaded.
    date = '${now.day}/${now.month}';
  }
  return l.defaultRecordingName(date);
}

class SaveRecordingSheet extends ConsumerStatefulWidget {
  const new({
    required this.path,
    required this.duration,
    this.marks = const [],
    super.key,
  });

  final String path;
  final Duration duration;

  /// Moments marked while recording, saved with it.
  final List<Duration> marks;

  @override
  ConsumerState<SaveRecordingSheet> createState() => _SaveRecordingSheetState();
}

class _SaveRecordingSheetState extends ConsumerState<SaveRecordingSheet> {
  late final TextEditingController _name;
  late final String _defaultName;
  late final PlaybackService _playback;

  /// Where the recording goes; starts at the folder used last time.
  String? _folder;

  @override
  void initState() {
    super.initState();
    _playback = ref.read(playbackServiceProvider);
    _defaultName = defaultRecordingName(
      ref.read(l10nProvider),
      ref.read(clockProvider)(),
    );
    _name = TextEditingController(text: _defaultName);
    final last = ref.read(settingsProvider).lastSaveFolder;
    _folder = ref.read(foldersProvider).contains(last) ? last : null;
  }

  Future<void> _chooseFolder() async {
    final pick = await chooseFolder(
      context,
      ref,
      current: _folder,
      title: context.l10n.folderLabel,
    );
    if (pick != null && mounted) setState(() => _folder = pick.folder);
  }

  @override
  void dispose() {
    // Deferred: stopping notifies listeners, which isn't allowed while the
    // widget tree is being torn down.
    if (_playback.current.value == widget.path) {
      final playback = _playback;
      unawaited(Future.microtask(playback.stop));
    }
    _name.dispose();
    super.dispose();
  }

  void _togglePlay() {
    unawaited(
      _playback.current.value == widget.path
          ? _playback.stop()
          : _playback.play(widget.path),
    );
  }

  void _save() {
    final name = _name.text.trim();
    final id = ref
        .read(recordingsProvider.notifier)
        .add(
          name: name.isEmpty ? context.l10n.untitledRecording : name,
          duration: widget.duration,
          filePath: widget.path,
          folder: _folder,
          named: name.isNotEmpty && name != _defaultName,
          marks: widget.marks,
        );
    ref.read(settingsProvider.notifier).setLastSaveFolder(_folder);
    Navigator.of(context).pop((SaveSheetResult.saved, id));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.lg,
            Space.lg,
            Space.lg,
          ),
          decoration: BoxDecoration(
            color: tokens.surfaceCard,
            borderRadius: BorderRadius.circular(Radii.xl),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 30,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        context.l10n.nameThisRecording,
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                  CircleIconButton(
                    icon: Icons.close_rounded,
                    tooltip: context.l10n.close,
                    size: 36,
                    onPressed: () =>
                        Navigator.of(context)
                            .pop((SaveSheetResult.dismissed, null)),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Container(
                padding: const EdgeInsets.all(Space.xs + 2),
                decoration: BoxDecoration(
                  color: tokens.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.sm + 2),
                ),
                child: Row(
                  children: [
                    ValueListenableBuilder<String?>(
                      valueListenable: _playback.current,
                      builder: (context, current, _) {
                        final playing = current == widget.path;
                        return Semantics(
                          button: true,
                          label: playing
                              ? context.l10n.stopPreview
                              : context.l10n.playPreview,
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(Radii.sm),
                            onTap: _togglePlay,
                            child: Container(
                              width: kMinTap - 4,
                              height: kMinTap - 4,
                              decoration: BoxDecoration(
                                color: tokens.surfaceCard,
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                              child: Icon(
                                playing
                                    ? Icons.stop_rounded
                                    : Icons.play_arrow_rounded,
                                color: tokens.ink,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: StaticWaveform(
                        color: tokens.inkMuted,
                        bars: 34,
                        seed: 3,
                        barWidth: 1.4,
                        height: 30,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: tokens.recordDot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      formatLong(widget.duration),
                      style: text.bodySmall?.copyWith(
                        color: tokens.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: context.l10n.recordingName,
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                ),
              ),
              const SizedBox(height: Space.sm),
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _folder == null
                        ? Icons.folder_off_outlined
                        : Icons.folder_outlined,
                    color: tokens.ink,
                  ),
                  title: Text(context.l10n.folderLabel),
                  subtitle: Text(_folder ?? context.l10n.noFolder),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => unawaited(_chooseFolder()),
                ),
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: _SheetButton(
                      label: context.l10n.cancel,
                      background: tokens.surfaceMuted,
                      foreground: tokens.ink,
                      onPressed: () =>
                          Navigator.of(context)
                              .pop((SaveSheetResult.cancelled, null)),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: _SheetButton(
                      label: context.l10n.save,
                      background: tokens.inkButton,
                      foreground: tokens.onInkButton,
                      onPressed: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const new({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(50),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      child: Text(label),
    );
  }
}
