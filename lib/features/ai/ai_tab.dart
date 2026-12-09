import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_status_chip.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Summaries of every recording, with work in progress on top.
class AiTab extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final all = ref.watch(recordingsProvider);
    final items = [
      ...all.where((r) => r.isProcessing || r.aiStatus == AiStatus.failed),
      ...all.where((r) => r.summary != null && !r.isProcessing),
    ];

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
              child: Text('AI Summaries', style: text.headlineMedium),
            ),
            const SizedBox(height: Space.lg),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Space.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 40,
                              color: tokens.brand,
                            ),
                            const SizedBox(height: Space.md),
                            Text(
                              'Record something and Convora will '
                              'transcribe and summarize it.',
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(
                                color: tokens.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.sm),
                      itemBuilder: (context, i) => _SummaryCard(items[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const new(this.recording);

  final Recording recording;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final summary = recording.summary;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(recording.createdAt);
    final title = summary == null || summary.title.isEmpty
        ? recording.name
        : summary.title;

    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: () => unawaited(context.push('/recording/${recording.id}')),
        child: GlassSurface(
          tint: AppTokens.of(context).surfaceCard.withValues(alpha: 0.8),
          radius: Radii.md,
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleMedium),
              const SizedBox(height: Space.xs),
              Text(
                date,
                style: text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
              if (summary != null && !recording.isProcessing) ...[
                const SizedBox(height: Space.sm),
                Text(
                  summary.overview,
                  maxLines: 3,
                  overflow: TextOverflow.fade,
                  style: text.bodyMedium,
                ),
              ] else ...[
                const SizedBox(height: Space.sm),
                AiStatusChip(recording: recording),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
