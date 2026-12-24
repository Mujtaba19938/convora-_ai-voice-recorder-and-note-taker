import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_status_chip.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/chat_history_sheet.dart';
import 'package:convora/features/ai/chat_view.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// What the AI tab shows.
enum AiTabMode { chat, summaries }

class AiTabModeController extends Notifier<AiTabMode> {
  @override
  AiTabMode build() => AiTabMode.chat;

  // A method reads better as a tear-off for the segmented button.
  // ignore: use_setters_to_change_properties
  void select(AiTabMode mode) => state = mode;
}

final aiTabModeProvider = NotifierProvider<AiTabModeController, AiTabMode>(
  AiTabModeController.new,
);

/// Chat about your recordings, and the summaries of each one.
class AiTab extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final mode = ref.watch(aiTabModeProvider);
    final l = context.l10n;
    final hasChat = ref.watch(
      chatProvider.select((c) => c.messages.isNotEmpty || c.streaming),
    );
    final hasHistory = ref.watch(
      chatHistoryProvider.select((h) => h.threads.isNotEmpty),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l.tabAi, style: text.headlineMedium),
                  ),
                ),
                if (mode == AiTabMode.chat && hasHistory)
                  CircleIconButton(
                    icon: Icons.forum_outlined,
                    tooltip: l.chatHistoryButton,
                    onPressed: () => unawaited(showChatHistory(context)),
                  ),
                if (mode == AiTabMode.chat && hasChat) ...[
                  const SizedBox(width: Space.sm),
                  CircleIconButton(
                    icon: Icons.add_comment_outlined,
                    tooltip: l.newChat,
                    onPressed: ref.read(chatProvider.notifier).newChat,
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.sm,
            ),
            child: SegmentedButton<AiTabMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: AiTabMode.chat,
                  label: Text(l.chat),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                ButtonSegment(
                  value: AiTabMode.summaries,
                  label: Text(l.summaries),
                  icon: const Icon(Icons.auto_awesome),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (s) =>
                  ref.read(aiTabModeProvider.notifier).select(s.first),
            ),
          ),
          Expanded(
            child: switch (mode) {
              AiTabMode.chat => const ChatView(),
              AiTabMode.summaries => const _SummariesView(),
            },
          ),
        ],
      ),
    );
  }
}

/// Every recording's summary, with work in progress on top.
class _SummariesView extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final all = ref.watch(recordingsProvider);
    final items = [
      ...all.where(
        (r) => r.isProcessing || r.isWaiting || r.aiStatus == AiStatus.failed,
      ),
      ...all.where((r) => r.summary != null && !r.isProcessing && !r.isWaiting),
    ];
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome, size: 40, color: tokens.brand),
              const SizedBox(height: Space.md),
              Text(
                context.l10n.summariesEmpty,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        Space.sm,
        Space.lg,
        MediaQuery.paddingOf(context).bottom + navPillClearance,
      ),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
      itemBuilder: (context, i) => _SummaryCard(items[i]),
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
