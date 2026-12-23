import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Short label for where a recording is in AI processing; empty for none.
String aiStatusLabel(AppLocalizations l, Recording r) => switch (r.aiStatus) {
  AiStatus.none => '',
  AiStatus.transcribing => l.statusTranscribing,
  AiStatus.rewriting => l.statusRewriting,
  AiStatus.summarizing => l.statusSummarizing,
  AiStatus.waiting => l.statusWaiting,
  AiStatus.done => l.statusDone,
  AiStatus.failed => l.statusFailed,
};

/// Icon + text chip, so status never relies on color alone.
class AiStatusChip extends StatelessWidget {
  const new({required this.recording, super.key});

  final Recording recording;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme.labelSmall;
    final status = recording.aiStatus;
    if (status == AiStatus.none) return const SizedBox.shrink();
    final color = switch (status) {
      AiStatus.failed => tokens.recordDot,
      AiStatus.waiting => tokens.inkMuted,
      _ => tokens.brand,
    };
    final icon = switch (status) {
      AiStatus.transcribing ||
      AiStatus.rewriting ||
      AiStatus.summarizing => SizedBox.square(
        dimension: 10,
        child: CircularProgressIndicator.adaptive(
          strokeWidth: 1.6,
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
      AiStatus.waiting =>
        Icon(Icons.cloud_off_rounded, size: 12, color: color) as Widget,
      AiStatus.done => Icon(Icons.auto_awesome, size: 12, color: color),
      _ => Icon(Icons.error_outline_rounded, size: 12, color: color),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: Space.xs),
        Text(
          aiStatusLabel(context.l10n, recording),
          style: text?.copyWith(color: color),
        ),
      ],
    );
  }
}
