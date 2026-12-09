import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/pill_button.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Three setup steps: what you record, summary style, microphone.
class OnboardingScreen extends ConsumerStatefulWidget {
  const new({super.key});

  static const stepCount = 3;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _step = 0;
  late final Set<UseCase> _useCases = {...ref.read(settingsProvider).useCases};
  late SummaryStyle _style = ref.read(settingsProvider).summaryStyle;
  MicPermission? _mic;
  bool _askingMic = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _goTo(int step) async {
    setState(() => _step = step);
    await _pages.animateToPage(
      step,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_step == 0) {
      context.go('/welcome');
    } else {
      unawaited(_goTo(_step - 1));
    }
  }

  void _finish() {
    ref.read(settingsProvider.notifier)
      ..setUseCases(_useCases)
      ..setSummaryStyle(_style)
      ..completeOnboarding();
    // Without accounts the router sends us home on its own.
    if (ref.read(authServiceProvider).isAvailable) {
      context.go('/auth?mode=signup');
    } else {
      context.go('/');
    }
  }

  Future<void> _micAction() async {
    final recorder = ref.read(recorderServiceProvider);
    if (_mic == MicPermission.granted) return _finish();
    if (_mic == MicPermission.permanentlyDenied) {
      return await recorder.openSettings();
    }
    setState(() => _askingMic = true);
    final result = await recorder.ensurePermission();
    if (!mounted) return;
    setState(() {
      _askingMic = false;
      _mic = result;
    });
  }

  void _toggle(UseCase useCase) => setState(() {
    if (!_useCases.remove(useCase)) _useCases.add(useCase);
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final (String primary, VoidCallback? onPrimary) = switch (_step) {
      0 => ('Continue', _useCases.isEmpty ? null : () => unawaited(_goTo(1))),
      1 => ('Continue', () => unawaited(_goTo(2))),
      _ => (
        switch (_mic) {
          MicPermission.granted => 'Continue',
          MicPermission.permanentlyDenied => 'Open settings',
          _ => 'Allow microphone',
        },
        () => unawaited(_micAction()),
      ),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: GradientBackground(
          colors: tokens.onboardingGradient,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.xl - 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: Space.sm),
                  _TopBar(step: _step, onBack: _back, onSkip: _finish),
                  const SizedBox(height: Space.xl),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _UseCaseStep(selected: _useCases, onToggle: _toggle),
                        _StyleStep(
                          selected: _style,
                          onSelect: (s) => setState(() => _style = s),
                        ),
                        _MicStep(status: _mic),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  InkPillButton(
                    label: primary,
                    onPressed: onPrimary,
                    busy: _askingMic,
                  ),
                  SizedBox(
                    height: kMinTap + Space.sm,
                    child: _step == 2 && _mic != MicPermission.granted
                        ? TextButton(
                            onPressed: _finish,
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.ink,
                            ),
                            child: const Text('Maybe later'),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back button, "01 ━━━ 3" progress and Skip.
class _TopBar extends StatelessWidget {
  const new({required this.step, required this.onBack, required this.onSkip});

  final int step;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    const total = OnboardingScreen.stepCount;
    return Row(
      children: [
        CircleIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Back',
          onPressed: onBack,
        ),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Semantics(
            label: 'Step ${step + 1} of $total',
            excludeSemantics: true,
            child: Row(
              children: [
                Text(
                  (step + 1).toString().padLeft(2, '0'),
                  style: text.labelLarge?.copyWith(color: tokens.ink),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: (step + 1) / total),
                      duration: const Duration(milliseconds: 320),
                      builder: (_, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        color: tokens.ink,
                        backgroundColor: tokens.cardBorder,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Text(
                  '$total',
                  style: text.labelLarge?.copyWith(color: tokens.inkMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        TextButton(
          onPressed: onSkip,
          style: TextButton.styleFrom(
            foregroundColor: tokens.ink,
            minimumSize: const Size(kMinTap, kMinTap),
          ),
          child: const Text('Skip'),
        ),
      ],
    );
  }
}

class _StepHeader extends StatelessWidget {
  const new({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: text.headlineLarge?.copyWith(
              color: tokens.headline,
              fontWeight: FontWeight.w500,
              height: 1.15,
              letterSpacing: -0.6,
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          subtitle,
          style: text.bodyLarge?.copyWith(color: tokens.inkMuted, height: 1.4),
        ),
        const SizedBox(height: Space.xl),
      ],
    );
  }
}

const Map<UseCase, IconData> _useCaseIcons = {
  UseCase.meetings: Icons.groups_outlined,
  UseCase.lectures: Icons.school_outlined,
  UseCase.interviews: Icons.record_voice_over_outlined,
  UseCase.voiceNotes: Icons.lightbulb_outline_rounded,
  UseCase.podcasts: Icons.podcasts_rounded,
  UseCase.salesCalls: Icons.handshake_outlined,
};

class _UseCaseStep extends StatelessWidget {
  const new({required this.selected, required this.onToggle});

  final Set<UseCase> selected;
  final ValueChanged<UseCase> onToggle;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: _StepHeader(
            title: 'What Will You\nRecord Most.',
            subtitle:
                "Pick all that apply. We'll tailor summary templates and "
                'vocabulary to match.',
          ),
        ),
        SliverGrid.count(
          crossAxisCount: 2,
          mainAxisSpacing: Space.md,
          crossAxisSpacing: Space.md,
          childAspectRatio: 1.2,
          children: [
            for (final u in UseCase.values)
              _ChoiceCard(
                icon: _useCaseIcons[u]!,
                title: u.label,
                detail: u.detail,
                selected: selected.contains(u),
                multiSelect: true,
                onTap: () => onToggle(u),
              ),
          ],
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
      ],
    );
  }
}

const Map<SummaryStyle, IconData> _styleIcons = {
  SummaryStyle.balanced: Icons.dashboard_outlined,
  SummaryStyle.brief: Icons.short_text_rounded,
  SummaryStyle.detailed: Icons.article_outlined,
  SummaryStyle.actionFocused: Icons.checklist_rounded,
};

class _StyleStep extends StatelessWidget {
  const new({required this.selected, required this.onSelect});

  final SummaryStyle selected;
  final ValueChanged<SummaryStyle> onSelect;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const _StepHeader(
          title: 'How Should\nSummaries Read.',
          subtitle: 'You can change this any time in Settings.',
        ),
        for (final s in SummaryStyle.values) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: _ChoiceCard(
              icon: _styleIcons[s]!,
              title: s.label,
              detail: s.detail,
              selected: s == selected,
              multiSelect: false,
              horizontal: true,
              onTap: () => onSelect(s),
            ),
          ),
          const SizedBox(height: Space.md),
        ],
      ],
    );
  }
}

class _MicStep extends StatelessWidget {
  const new({required this.status});

  final MicPermission? status;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final (String note, Color color) = switch (status) {
      MicPermission.granted => (
        'Microphone allowed. You’re ready to record.',
        tokens.brand,
      ),
      MicPermission.denied => (
        'Not allowed. Convora will ask again when you record.',
        tokens.recordDot,
      ),
      MicPermission.permanentlyDenied => (
        'Microphone is blocked. Turn it on in system settings.',
        tokens.recordDot,
      ),
      null => (
        'Only used while you record. Audio stays on your phone until you '
            'ask for a summary.',
        tokens.inkMuted,
      ),
    };
    final granted = status == MicPermission.granted;
    return ListView(
      children: [
        const _StepHeader(
          title: 'Let Convora\nHear You.',
          subtitle:
              'Convora needs your microphone to record meetings, lectures '
              'and notes.',
        ),
        const SizedBox(height: Space.lg),
        Center(
          child: ExcludeSemantics(
            child: Container(
              width: 168,
              height: 168,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tokens.accentGradient,
                ),
              ),
              alignment: Alignment.center,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: tokens.brandDeep,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  granted ? Icons.check_rounded : Icons.mic_none_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        Semantics(
          liveRegion: true,
          child: Text(
            note,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: color, height: 1.4),
          ),
        ),
      ],
    );
  }
}

/// Selectable card with an icon tile, two lines of text and a check badge.
class _ChoiceCard extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.multiSelect,
    required this.onTap,
    this.horizontal = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final bool multiSelect;
  final bool horizontal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.md),
      side: BorderSide(
        color: selected ? tokens.brand : tokens.cardBorder,
        width: selected ? 1.6 : 1,
      ),
    );
    final tile = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: selected ? tokens.brand : tokens.brandTint,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Icon(
        icon,
        size: 22,
        color: selected ? Colors.white : tokens.headline,
      ),
    );
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.titleMedium?.copyWith(color: tokens.ink)),
        const SizedBox(height: 2),
        Text(detail, style: text.bodySmall?.copyWith(color: tokens.inkMuted)),
      ],
    );
    final badge = _CheckBadge(selected: selected, round: !multiSelect);

    return Semantics(
      button: true,
      selected: selected,
      checked: multiSelect ? selected : null,
      inMutuallyExclusiveGroup: !multiSelect,
      label: '$title, $detail',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? Color.alphaBlend(
                tokens.brandTint.withValues(alpha: 0.55),
                tokens.surfaceCard,
              )
            : tokens.surfaceCard.withValues(alpha: 0.92),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg - 2),
            child: horizontal
                ? Row(
                    children: [
                      tile,
                      const SizedBox(width: Space.md),
                      Expanded(child: labels),
                      badge,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [tile, const Spacer(), badge],
                      ),
                      Expanded(
                        // Clips instead of overflowing with large text.
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: AlignmentDirectional.bottomStart,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: labels,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _CheckBadge extends StatelessWidget {
  const new({required this.selected, required this.round});

  final bool selected;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: round ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: round ? null : BorderRadius.circular(7),
        color: selected ? tokens.inkButton : Colors.transparent,
        border: Border.all(
          color: selected
              ? tokens.inkButton
              : tokens.ink.withValues(alpha: 0.25),
          width: 1.5,
        ),
      ),
      child: selected
          ? Icon(Icons.check_rounded, size: 16, color: tokens.onInkButton)
          : null,
    );
  }
}
