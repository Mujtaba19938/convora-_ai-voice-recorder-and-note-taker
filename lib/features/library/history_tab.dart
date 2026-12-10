import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_status_chip.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class HistoryTab extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final items = ref.watch(recordingsProvider);
    final l = context.l10n;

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
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        l.historyEmpty,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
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
