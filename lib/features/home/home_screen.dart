import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/settings/settings_tab.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The "Record" tab: greeting, the big mic CTA and weekly activity.
class HomeTab extends ConsumerWidget {
  const new({super.key});

  static String greetingFor(AppLocalizations l, DateTime now) {
    final h = now.hour;
    if (h < 5 || h >= 18) return l.goodEvening;
    if (h < 12) return l.goodMorning;
    return l.goodAfternoon;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final now = ref.watch(clockProvider)();
    final userName = ref.watch(settingsProvider.select((s) => s.userName));
    final l = context.l10n;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: Space.sm),
            Row(
              children: [
                const ConvoraLogo(),
                const Spacer(),
                const _TodosButton(),
                const SizedBox(width: Space.sm),
                _Avatar(name: userName),
              ],
            ),
            const SizedBox(height: Space.xl),
            Text(greetingFor(l, now), style: text.bodyMedium),
            const SizedBox(height: Space.xs),
            Text(
              userName.isEmpty ? l.welcomeToConvora : userName,
              style: text.headlineMedium,
            ),
            const Spacer(),
            const _RecordCta(),
            const Spacer(),
            const _WeeklyActivityCard(),
            // Room for the floating nav pill.
            SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }
}

/// Opens the to-dos, with a badge counting the open ones.
class _TodosButton extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openTodoCountProvider);
    final l = context.l10n;
    return Semantics(
      label: open > 0 ? l.todosOpenCount(open) : null,
      child: Badge(
        isLabelVisible: open > 0,
        label: Text('$open'),
        offset: const Offset(-2, 2),
        child: CircleIconButton(
          icon: Icons.checklist_rounded,
          tooltip: l.todosTitle,
          onPressed: () => context.push('/todos'),
        ),
      ),
    );
  }
}

/// The signed-in person's initials; opens their plan and profile in
/// Settings.
class _Avatar extends ConsumerWidget {
  const new({required this.name});

  final String name;

  void _open(BuildContext context, WidgetRef ref) {
    ref.read(selectedTabProvider.notifier).select(AppTab.settings);
    final still = MediaQuery.disableAnimationsOf(context);
    final scroll = ref.read(settingsScrollProvider);
    // Settings may have been left scrolled down: bring the plan and
    // profile at its top back into view once the tab is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scroll.hasClients) return;
      if (still) {
        scroll.jumpTo(0);
      } else {
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final initials = name
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final label = name.isEmpty
        ? context.l10n.profile
        : context.l10n.profileNamed(name);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        button: true,
        excludeSemantics: true,
        onTap: () => _open(context, ref),
        child: Material(
          color: tokens.brandDeep,
          shape: CircleBorder(
            side: BorderSide(color: tokens.surfaceCard, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(context, ref),
            child: SizedBox(
              width: kMinTap,
              height: kMinTap,
              child: Center(
                child: initials.isEmpty
                    ? const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 22,
                      )
                    : Text(
                        initials,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordCta extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final wave = tokens.ink.withValues(alpha: 0.55);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: StaticWaveform(
                color: wave,
                fadeTowards: AxisDirection.left,
                seed: 11,
              ),
            ),
            const SizedBox(width: Space.sm),
            Semantics(
              button: true,
              label: context.l10n.startRecording,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => context.push('/record'),
                child: Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.surfaceCard.withValues(alpha: 0.6),
                    border: Border.all(color: tokens.surfaceCard),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.brand.withValues(alpha: 0.12),
                        blurRadius: 30,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.brand,
                    ),
                    child: const Icon(
                      Icons.mic_none_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: StaticWaveform(
                color: wave,
                fadeTowards: AxisDirection.right,
                seed: 5,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        ExcludeSemantics(
          child: Text(
            context.l10n.tapToStart,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.ink),
          ),
        ),
      ],
    );
  }
}

class _WeeklyActivityCard extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final activity = ref.watch(weeklyActivityProvider);
    final l = context.l10n;
    return GlassSurface(
      padding: const EdgeInsets.all(Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.sm,
              Space.xs,
              0,
              Space.sm,
            ),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_outlined, size: 16, color: tokens.ink),
                const SizedBox(width: Space.sm),
                Text(
                  l.weeklyActivity,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.graphic_eq_rounded,
                  value: '${activity.recordings}',
                  label: l.statRecordings,
                ),
              ),
              const SizedBox(width: Space.xs + 2),
              Expanded(
                child: _StatTile(
                  icon: Icons.schedule_rounded,
                  value: l.minutesShort(activity.recorded.inMinutes),
                  label: l.statRecorded,
                ),
              ),
              const SizedBox(width: Space.xs + 2),
              Expanded(
                child: _StatTile(
                  icon: Icons.description_outlined,
                  value: '${activity.summaries}',
                  label: l.summaries,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const new({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: '$value $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: tokens.surfaceCard.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: tokens.surfaceCard,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 15, color: tokens.ink),
            ),
            const SizedBox(height: Space.lg),
            Text(value, style: text.titleMedium?.copyWith(fontSize: 18)),
            Text(label, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}
