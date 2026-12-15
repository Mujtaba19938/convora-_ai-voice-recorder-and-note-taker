import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_status_chip.dart';
import 'package:convora/features/library/highlighted_text.dart';
import 'package:convora/features/library/organize.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/search.dart';
import 'package:convora/features/library/voice_note_import.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class HistoryTab extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<HistoryTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  /// What the list shows: everything, starred ones, or one folder.
  _Filter _filter = _Filter.all;
  String? _folder;

  /// Swiped away, waiting for the Undo snackbar to close before deleting.
  final _pendingDelete = <String>{};

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _query = value.trim());
    });
    // The clear button follows the text straight away.
    setState(() {});
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  void _select(_Filter filter, [String? folder]) => setState(() {
    _filter = filter;
    _folder = folder;
  });

  /// Hides [r] at once and deletes it unless Undo is pressed in time.
  void _delete(Recording r) {
    final repo = ref.read(recordingsProvider.notifier);
    final toast = Toaster.of(context);
    final l = context.l10n;
    setState(() => _pendingDelete.add(r.id));
    // Showing this replaces any earlier pop-up, so a delete still waiting
    // goes through now.
    final closed = toast.show(
      l.recordingRemoved,
      actionLabel: l.undo,
      duration: const Duration(seconds: 5),
    );
    unawaited(
      closed.then((reason) {
        if (reason != ToastClosedReason.action) repo.remove(r.id);
        if (mounted) setState(() => _pendingDelete.remove(r.id));
      }),
    );
  }

  Future<void> _foldersMenu() async {
    final made = await showFoldersMenu(
      context,
      ref,
      addVoiceNote: _addVoiceNotes,
    );
    if (made != null && mounted) _select(_Filter.folder, made);
  }

  /// Voice notes or audio files from Files; opens the recording when it's
  /// just one.
  Future<void> _addVoiceNotes() async {
    final ids = await importVoiceNotes(context, ref);
    if (ids.length == 1 && mounted) {
      unawaited(context.push('/recording/${ids.single}'));
    }
  }

  Future<void> _folderActions(String folder) async {
    final renamed = await showFolderActions(context, ref, folder);
    if (!mounted || _folder != folder) return;
    if (renamed == null) {
      _select(_Filter.all);
    } else {
      _select(_Filter.folder, renamed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final all = [
      for (final r in ref.watch(recordingsProvider))
        if (!_pendingDelete.contains(r.id)) r,
    ];
    final folders = ref.watch(foldersProvider);
    final l = context.l10n;
    // A folder that no longer exists shows everything again.
    final filter = _filter == _Filter.folder && !folders.contains(_folder)
        ? _Filter.all
        : _filter;
    final items = switch (filter) {
      _Filter.all => all,
      _Filter.starred => [
        for (final r in all)
          if (r.starred) r,
      ],
      _Filter.folder => [
        for (final r in all)
          if (r.folder == _folder) r,
      ],
    };
    final showChips =
        folders.isNotEmpty ||
        filter != _Filter.all ||
        all.any((r) => r.starred);
    final searching = queryWords(_query).isNotEmpty;
    final hits = searching
        ? searchRecordings(items, _query)
        : const <SearchHit>[];

    Widget message(String value) => Center(
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
      ),
    );

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: Space.xl),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l.tabHistory, style: text.headlineMedium),
                  ),
                ),
                CircleIconButton(
                  icon: Icons.add_rounded,
                  tooltip: l.foldersMenu,
                  onPressed: () => unawaited(_foldersMenu()),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            if (all.isNotEmpty) ...[
              TextField(
                controller: _search,
                onChanged: _onChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.searchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l.clearSearch,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: _clear,
                        ),
                  filled: true,
                  fillColor: tokens.surfaceCard.withValues(alpha: 0.8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.pill),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
            ],
            if (showChips) ...[
              _FilterChips(
                filter: filter,
                folder: _folder,
                folders: folders,
                onSelect: _select,
                onFolderActions: (f) => unawaited(_folderActions(f)),
              ),
              const SizedBox(height: Space.md),
            ],
            Expanded(
              child: all.isEmpty
                  ? message(l.historyEmpty)
                  : items.isEmpty
                  ? message(
                      filter == _Filter.starred
                          ? l.starredEmpty
                          : l.folderEmpty,
                    )
                  : searching
                  ? hits.isEmpty
                        ? message(l.searchNoResults(_query))
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 120),
                            itemCount: hits.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: Space.sm),
                            itemBuilder: (context, i) => _SwipeToDelete(
                              key: ValueKey('hit-${hits[i].recording.id}'),
                              onDelete: () => _delete(hits[i].recording),
                              child: _ResultTile(hit: hits[i], query: _query),
                            ),
                          )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.sm),
                      itemBuilder: (context, i) {
                        final r = items[i];
                        return _SwipeToDelete(
                          key: ValueKey(r.id),
                          onDelete: () => _delete(r),
                          child: _HistoryTile(recording: r),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Filter { all, starred, folder }

/// Swipe toward the start (left, in English) to delete, with a red "Delete"
/// behind the tile; screen readers get a Delete action instead.
class _SwipeToDelete extends StatelessWidget {
  const new({required this.onDelete, required this.child, super.key});

  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l.deleteAction): onDelete,
      },
      child: Dismissible(
        key: ValueKey(key),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onDelete(),
        background: const SizedBox.shrink(),
        secondaryBackground: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.error,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ExcludeSemantics(
                  child: Text(
                    l.deleteAction,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: scheme.onError),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Icon(Icons.delete_outline_rounded, color: scheme.onError),
              ],
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// All · Starred · one chip per folder; long-press a folder to rename it.
class _FilterChips extends StatelessWidget {
  const new({
    required this.filter,
    required this.folder,
    required this.folders,
    required this.onSelect,
    required this.onFolderActions,
  });

  final _Filter filter;
  final String? folder;
  final List<String> folders;
  final void Function(_Filter filter, [String? folder]) onSelect;
  final ValueChanged<String> onFolderActions;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
    }) => ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 18),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );

    return SizedBox(
      height: kMinTap + 4,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip(
              label: l.filterAll,
              selected: filter == _Filter.all,
              onTap: () => onSelect(_Filter.all),
            ),
            const SizedBox(width: Space.sm),
            chip(
              label: l.starred,
              icon: Icons.star_rounded,
              selected: filter == _Filter.starred,
              onTap: () => onSelect(_Filter.starred),
            ),
            for (final f in folders) ...[
              const SizedBox(width: Space.sm),
              Semantics(
                onLongPressHint: l.renameFolder,
                onLongPress: () => onFolderActions(f),
                child: GestureDetector(
                  onLongPress: () => onFolderActions(f),
                  child: chip(
                    label: f,
                    icon: Icons.folder_outlined,
                    selected: filter == _Filter.folder && folder == f,
                    onTap: () => onSelect(_Filter.folder, f),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A recording that matches the search: where, and the words around it.
class _ResultTile extends StatelessWidget {
  const new({required this.hit, required this.query});

  final SearchHit hit;
  final String query;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final r = hit.recording;
    final where = switch (hit.field) {
      SearchField.name => l.foundInName,
      SearchField.summary => l.foundInSummary,
      SearchField.todos => l.foundInTodos,
      SearchField.transcript => l.foundInTranscript,
    };
    final title = r.displayTitle;
    return ListTile(
      tileColor: tokens.surfaceCard.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      onTap: () => unawaited(
        context.push(
          Uri(
            path: '/recording/${r.id}',
            queryParameters: {'q': query, 'in': hit.field.name},
          ).toString(),
        ),
      ),
      leading: CircleAvatar(
        backgroundColor: tokens.brand.withValues(alpha: 0.12),
        foregroundColor: tokens.brand,
        child: const Icon(Icons.search_rounded),
      ),
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(where, style: text.labelSmall?.copyWith(color: tokens.brand)),
          const SizedBox(height: 2),
          HighlightedText(hit.snippet, ranges: hit.ranges),
        ],
      ),
    );
  }
}

class _HistoryTile extends ConsumerWidget {
  const new({required this.recording});

  final Recording recording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final playback = ref.watch(playbackServiceProvider);
    final r = recording;
    final path = r.filePath;
    return ListTile(
      tileColor: AppTokens.of(context).surfaceCard.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      onTap: () => unawaited(context.push('/recording/${r.id}')),
      onLongPress: () => unawaited(showRecordingActions(context, ref, r)),
      leading: CircleAvatar(
        backgroundColor: tokens.brand.withValues(alpha: 0.12),
        foregroundColor: tokens.brand,
        child: Icon(
          r.video
              ? Icons.movie_outlined
              : r.summary != null
              ? Icons.auto_awesome
              : Icons.mic_none_rounded,
        ),
      ),
      title: Row(
        children: [
          Flexible(child: Text(r.displayTitle)),
          if (r.starred) ...[
            const SizedBox(width: Space.xs),
            Icon(
              Icons.star_rounded,
              size: 18,
              color: tokens.brand,
              semanticLabel: context.l10n.starred,
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(switch (r.secondaryTitle) {
            final other? => '$other · ${formatLong(r.duration)}',
            null => formatLong(r.duration),
          }),
          if (r.aiStatus != AiStatus.none) AiStatusChip(recording: r),
        ],
      ),
      trailing: path == null
          ? null
          : ValueListenableBuilder<String?>(
              valueListenable: playback.current,
              builder: (context, current, _) {
                final playing = current == path;
                return IconButton(
                  tooltip: playing ? context.l10n.stop : context.l10n.play,
                  color: tokens.brand,
                  icon: Icon(
                    playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  ),
                  onPressed: () => unawaited(
                    playing ? playback.stop() : playback.play(path),
                  ),
                );
              },
            ),
    );
  }
}
