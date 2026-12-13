import 'dart:async';

import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the reminder check: what could stop a reminder.
Future<void> showReminderCheck(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const ReminderCheckSheet(),
    );

/// Notifications, alarms & reminders, what's waiting, the last problem
/// and the time zone.
class ReminderCheckSheet extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ReminderCheckSheet> createState() => _ReminderCheckState();
}

typedef _Status = ({bool notifications, bool exact, Set<int> pending});

class _ReminderCheckState extends ConsumerState<ReminderCheckSheet> {
  _Status? _status;
  late final AppLifecycleListener _lifecycle;

  ReminderScheduler get _scheduler => ref.read(reminderSchedulerProvider);

  @override
  void initState() {
    super.initState();
    // Coming back from Android's settings shows the new state.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = (
        notifications: await _scheduler.notificationsAllowed(),
        exact: await _scheduler.canBeExact(),
        pending: await _scheduler.pending(),
      );
      if (mounted) setState(() => _status = status);
    } on Object catch (e) {
      ref.read(reminderProblemProvider.notifier).report(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final status = _status;
    final problem =
        ref.watch(reminderProblemProvider) ?? _scheduler.setupProblem;
    final now = ref.watch(clockProvider)();

    // The soonest reminder the phone still has waiting.
    final waiting =
        ref
            .read(reminderKeeperProvider.notifier)
            .scheduled
            .values
            .where((r) => status?.pending.contains(r.id) ?? false)
            .toList()
          ..sort((a, b) => a.at.compareTo(b.at));
    final waitingCount = status?.pending.where((id) => id >= 1000).length ?? 0;

    Widget row({
      required IconData icon,
      required String title,
      required String value,
      bool ok = true,
      Widget? action,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: ok ? null : tokens.recordDot),
      title: Text(title),
      subtitle: Text(value),
      trailing: action,
    );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(
          start: Space.lg,
          end: Space.lg,
          bottom: Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l.checkReminders, style: text.titleMedium),
            ),
            const SizedBox(height: Space.sm),
            if (status == null)
              const Padding(
                padding: EdgeInsets.all(Space.lg),
                child: Center(child: CircularProgressIndicator.adaptive()),
              )
            else ...[
              row(
                icon: Icons.notifications_rounded,
                title: l.notificationsStatus,
                value: status.notifications
                    ? l.notificationsOn
                    : l.notificationsOff,
                ok: status.notifications,
                action: status.notifications
                    ? null
                    : TextButton(
                        onPressed: () => unawaited(
                          ref
                              .read(backgroundPermissionsProvider)
                              .openAppSettings(),
                        ),
                        child: Text(l.openSettings),
                      ),
              ),
              row(
                icon: Icons.alarm_rounded,
                title: l.exactStatus,
                value: status.exact ? l.exactOn : l.exactOff,
                ok: status.exact,
                action: status.exact
                    ? null
                    : TextButton(
                        onPressed: () => unawaited(_scheduler.askForExact()),
                        child: Text(l.allowAction),
                      ),
              ),
              row(
                icon: Icons.schedule_rounded,
                title: l.waitingReminders(waitingCount),
                value: switch (waiting.firstOrNull) {
                  final next? => l.nextReminder(
                    next.title,
                    whenLabel(l, next.at, withTime: true, now: now),
                  ),
                  null => '${l.timeZoneLabel}: ${_scheduler.timeZone}',
                },
              ),
              if (waiting.isNotEmpty)
                row(
                  icon: Icons.public_rounded,
                  title: l.timeZoneLabel,
                  value: _scheduler.timeZone,
                ),
              if (problem != null)
                row(
                  icon: Icons.error_outline_rounded,
                  title: l.lastReminderError,
                  value: problem,
                  ok: false,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
