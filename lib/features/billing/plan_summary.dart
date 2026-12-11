import 'dart:async';

import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Settings' plan card body: the plan, this month's use, and the way to
/// the plans.
class PlanSummary extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final plan = ref.watch(planProvider);
    final info = plan.value;
    final number = NumberFormat.decimalPattern(l.localeName);

    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.workspace_premium_outlined, color: tokens.brand),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  (info?.plan ?? Plan.free).localized(l),
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => unawaited(context.push('/plans')),
                style: TextButton.styleFrom(foregroundColor: tokens.brand),
                child: Text(l.seePlans),
              ),
            ],
          ),
          if (info == null && !plan.isLoading)
            Text(
              l.planUnknown,
              style: text.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
          if (info != null) ...[
            if (info.expiresAt case final at?)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Text(
                  l.planRenews(DateFormat.yMMMd(l.localeName).format(at)),
                  style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                ),
              ),
            if (info.limits.transcriptions case final limit?)
              _UsageBar(
                label: l.usageTranscriptions(info.usage.transcriptions, limit),
                used: info.usage.transcriptions / limit,
              )
            else if (info.limits.minutes case final limit?)
              _UsageBar(
                label: l.usageMinutes(
                  info.usage.minutes.round(),
                  number.format(limit),
                ),
                used: info.usage.minutes / limit,
              ),
            _UsageBar(
              label: l.usageMessages(
                info.usage.messages,
                number.format(info.limits.messages),
              ),
              used: info.usage.messages / info.limits.messages,
            ),
          ],
        ],
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const new({required this.label, required this.used});

  final String label;

  /// How much of the allowance is used, 0 to 1.
  final double used;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final share = used.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              color: share >= 1 ? tokens.recordDot : tokens.brand,
              backgroundColor: tokens.ink.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }
}
