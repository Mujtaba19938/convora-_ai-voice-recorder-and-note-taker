import 'dart:async';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// What kind of AI-made content a report is about, as the server names it.
enum AiContentKind { chat, summary, notes }

/// "Made by AI. It can make mistakes." under AI-made content.
class AiLabel extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Row(
      children: [
        Icon(Icons.auto_awesome_outlined, size: 14, color: tokens.inkMuted),
        const SizedBox(width: Space.xs),
        Flexible(
          child: Text(
            context.l10n.aiLabel,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.inkMuted),
          ),
        ),
      ],
    );
  }
}

/// Asks to confirm, then sends [text] for review as harmful, offensive or
/// wrong AI content.
Future<void> reportAiContent(
  BuildContext context,
  WidgetRef ref, {
  required AiContentKind kind,
  required String text,
  String? recordingId,
}) async {
  final l = context.l10n;
  final toast = Toaster.of(context);
  final cloud = ref.read(cloudSyncProvider);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.reportAiTitle),
      content: Text(l.reportAiBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l.reportAi),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    if (cloud == null) throw const CloudSyncFailure('no backend');
    await cloud.report(kind: kind.name, text: text, recordingId: recordingId);
    unawaited(toast.show(l.reportSent));
  } on CloudSyncFailure catch (e) {
    debugPrint('Sending the report failed: ${e.reason}');
    unawaited(toast.show(l.reportFailed, kind: ToastKind.error));
  }
}

/// A small flag button that reports the AI content next to it.
class ReportAiButton extends ConsumerWidget {
  const new({
    required this.kind,
    required this.text,
    this.recordingId,
    super.key,
  });

  final AiContentKind kind;
  final String text;
  final String? recordingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: context.l10n.reportAi,
    icon: Icon(
      Icons.flag_outlined,
      size: 18,
      color: AppTokens.of(context).inkMuted,
    ),
    onPressed: () => unawaited(
      reportAiContent(
        context,
        ref,
        kind: kind,
        text: text,
        recordingId: recordingId,
      ),
    ),
  );
}
