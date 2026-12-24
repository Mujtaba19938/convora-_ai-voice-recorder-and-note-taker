import 'dart:async';

import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/speech_model.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// "474 MB", as download sizes are written everywhere else.
String megabytes(int bytes) => '${(bytes / 1000000).round()} MB';

/// Offline mode's rows in Settings: the switch, the download under it, and
/// deleting it.
class OfflineModeRows extends ConsumerWidget {
  const new({required this.divider, super.key});

  final Widget divider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final state = ref.watch(offlineModeProvider);
    final total = ref.watch(speechModelStoreProvider).size;
    final size = megabytes(total);
    final done = megabytes(state.bytes);
    final plan = ref.watch(knownPlanProvider)?.plan;
    final locked = plan != null && !plan.isAtLeast(OfflineMode.minPlan);
    final stopped = state.on && !state.downloading && state.model == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (locked)
          ListTile(
            leading: const Icon(Icons.airplanemode_active_rounded),
            title: Text(l.offlineTitle),
            subtitle: Text(l.offlinePlan),
            trailing: Text(
              l.seePlans,
              style: text.labelLarge?.copyWith(color: tokens.brand),
            ),
            onTap: () => unawaited(context.push('/plans')),
          )
        else
          SwitchListTile.adaptive(
            activeThumbColor: tokens.brand,
            secondary: const Icon(Icons.airplanemode_active_rounded),
            title: Text(l.offlineTitle),
            subtitle: Text(switch (state.problem) {
              OfflineProblem.phoneTooSmall => l.offlineTooSmall,
              OfflineProblem.noSpace => l.offlineNoSpace(
                megabytes(total - state.bytes + OfflineMode.spareSpace),
              ),
              OfflineProblem.planUnknown => l.offlinePlanUnknown,
              _ => state.isReady ? l.offlineReady : l.offlineBody(size),
            }),
            value: state.on,
            onChanged: (on) => on
                ? unawaited(_turnOn(context, ref))
                : ref.read(offlineModeProvider.notifier).turnOff(),
          ),
        if (state.downloading || stopped)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.md,
              0,
              Space.md,
              Space.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: state.bytes / total,
                    minHeight: 6,
                    color: tokens.brand,
                    backgroundColor: tokens.inkMuted.withValues(alpha: 0.2),
                    semanticsLabel: l.sectionOffline,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  stopped
                      ? l.offlinePaused(done, size)
                      : state.bytes >= total
                      ? l.offlineChecking
                      : l.offlineDownloading(done, size),
                  style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                ),
                if (stopped)
                  TextButton.icon(
                    onPressed: () => unawaited(_turnOn(context, ref)),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(l.offlineContinue),
                  ),
              ],
            ),
          ),
        if (state.lastRun case final run? when state.isReady) ...[
          divider,
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: Text(
              l.offlineLastRun(formatClock(run.sound), formatClock(run.took)),
              style: text.bodyMedium,
            ),
          ),
        ],
        if (!state.downloading && state.bytes > 0) ...[
          divider,
          ListTile(
            leading: Icon(
              Icons.delete_outline_rounded,
              color: tokens.recordDot,
            ),
            title: Text(
              l.offlineDelete,
              style: TextStyle(color: tokens.recordDot),
            ),
            subtitle: Text(l.offlineDeleteBody(done)),
            onTap: () =>
                unawaited(ref.read(offlineModeProvider.notifier).delete()),
          ),
        ],
      ],
    );
  }

  /// Turns it on, asking first when the download would use mobile data.
  Future<void> _turnOn(BuildContext context, WidgetRef ref) async {
    final offline = ref.read(offlineModeProvider.notifier);
    if (await offline.turnOn() || !context.mounted) return;
    final l = context.l10n;
    final left =
        ref.read(speechModelStoreProvider).size -
        ref.read(offlineModeProvider).bytes;
    final yes = await showAppDialog<bool>(
      context,
      title: l.offlineMobileTitle,
      message: l.offlineMobileBody(megabytes(left)),
      choices: [
        DialogChoice(l.cancel, false),
        DialogChoice(l.offlineDownload, true, primary: true),
      ],
    );
    if (yes ?? false) await offline.turnOn(allowMetered: true);
  }
}
