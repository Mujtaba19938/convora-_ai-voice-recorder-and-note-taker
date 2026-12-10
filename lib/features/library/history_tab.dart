import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_status_chip.dart';
import 'package:convora/features/library/highlighted_text.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/search.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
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

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final items = ref.watch(recordingsProvider);
    final l = context.l10n;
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
            Semantics(
              header: true,
              child: Text(l.tabHistory, style: text.headlineMedium),
            ),
            const SizedBox(height: Space.lg),
            if (items.isNotEmpty) ...[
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
            Expanded(
              child: items.isEmpty
                  ? message(l.historyEmpty)
                  : searching
                  ? hits.isEmpty
                        ? message(l.searchNoResults(_query))
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 120),
                            itemCount: hits.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: Space.sm),
                            itemBuilder: (context, i) =>
                                _ResultTile(hit: hits[i], query: _query),
                          )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.sm),
                      itemBuilder: (context, i) {
                        final r = items[i];
                        return Dismissible(
                          key: ValueKey(r.id),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => ref
                              .read(recordingsProvider.notifier)
                              .remove(r.id),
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
    final title = r.summary?.title.isNotEmpty ?? false
        ? r.summary!.title
        : r.name;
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
      leading: CircleAvatar(
        backgroundColor: tokens.brand.withValues(alpha: 0.12),
        foregroundColor: tokens.brand,
        child: Icon(
          r.summary != null ? Icons.auto_awesome : Icons.mic_none_rounded,
        ),
      ),
      title: Text(
        r.summary?.title.isNotEmpty ?? false ? r.summary!.title : r.name,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            r.summary?.title.isNotEmpty ?? false
                ? '${r.name} · ${formatLong(r.duration)}'
                : formatLong(r.duration),
          ),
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
