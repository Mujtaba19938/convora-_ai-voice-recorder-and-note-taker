import 'dart:async';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/pill_button.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/auth/apple_button.dart';
import 'package:convora/features/auth/google_button.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:convora/theme/tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// First screen on a fresh install.
class WelcomeScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        colors: tokens.onboardingGradient,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Space.xl - 4),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: Space.md),
                      const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ConvoraLogo(),
                      ),
                      const SizedBox(height: Space.xxl - 4),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AccentPill(
                          icon: Icons.mic_none_rounded,
                          label: context.l10n.voiceRecording,
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      Semantics(
                        header: true,
                        child: Text(
                          context.l10n.welcomeHeadline,
                          style: text.displaySmall?.copyWith(
                            color: tokens.headline,
                            fontWeight: FontWeight.w500,
                            height: 1.12,
                            letterSpacing: AppTheme.tracking(context, -0.8),
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      Text(
                        context.l10n.welcomeBody,
                        style: text.bodyLarge?.copyWith(
                          color: tokens.inkMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      const _PlayerPill(),
                      const SizedBox(height: Space.md),
                      const SizedBox(
                        height: 236,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _SummaryPreview()),
                            SizedBox(width: Space.md),
                            Expanded(child: _TranscriptPreview()),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: Space.xl),
                      InkPillButton(
                        label: context.l10n.getStarted,
                        onPressed: () => context.go('/onboarding'),
                      ),
                      const SizedBox(height: Space.sm),
                      GoogleSignInButton(
                        onError: (message) => unawaited(
                          Toaster.of(context)
                              .show(message, kind: ToastKind.error),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      const AppleSignInButton(),
                      const SizedBox(height: Space.xs),
                      TextButton(
                        onPressed: () => context.go('/auth?mode=login'),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.ink,
                          minimumSize: const Size.fromHeight(kMinTap),
                          textStyle: text.titleSmall,
                        ),
                        child: Text(context.l10n.alreadyHaveAccount),
                      ),
                      const LegalNotice(),
                      const SizedBox(height: Space.md),
                    ],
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

/// Small warm-to-sage pill with an icon, e.g. "Voice Recording".
class AccentPill extends StatelessWidget {
  const new({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.pill),
        gradient: LinearGradient(colors: tokens.accentGradient),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.xs + 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: tokens.headline),
            const SizedBox(width: Space.xs + 2),
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: tokens.headline),
            ),
          ],
        ),
      ),
    );
  }
}

/// Decorative mini player: play button, waveform, duration.
class _PlayerPill extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return ExcludeSemantics(
      child: _Raised(
        radius: Radii.pill,
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.sm - 2,
          Space.sm - 2,
          Space.lg,
          Space.sm - 2,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tokens.inkButton,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.play_arrow_rounded,
                color: tokens.onInkButton,
                size: 22,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: StaticWaveform(
                color: tokens.brand,
                bars: 34,
                seed: 3,
                height: 30,
              ),
            ),
            const SizedBox(width: Space.md),
            Text(
              '00:00:37',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: tokens.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryPreview extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    const white = Colors.white;
    final l = context.l10n;
    return Semantics(
      label: l.exampleSummaryLabel,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.lg),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tokens.brandDeep, tokens.brand],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.lg - 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_awesome, color: white, size: 18),
              const SizedBox(height: Space.sm),
              Text(
                l.exampleTitle,
                style: text.titleMedium?.copyWith(color: white),
              ),
              Text(
                l.exampleActions,
                style: text.bodySmall?.copyWith(
                  color: white.withValues(alpha: 0.75),
                ),
              ),
              const SizedBox(height: Space.sm),
              Expanded(
                // Clips instead of overflowing with large text.
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final item in [
                        l.exampleItemShip,
                        l.exampleItemNotes,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.xs),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: white.withValues(alpha: 0.85),
                              ),
                              const SizedBox(width: Space.xs + 2),
                              Expanded(
                                child: Text(
                                  item,
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                  style: text.bodySmall?.copyWith(color: white),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              const _CardActions(dark: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _TranscriptPreview extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: context.l10n.exampleTranscriptLabel,
      excludeSemantics: true,
      child: _Raised(
        radius: Radii.lg,
        padding: const EdgeInsets.all(Space.lg - 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.notes_rounded, color: tokens.brand, size: 18),
            const SizedBox(height: Space.sm),
            Text(
              context.l10n.transcript,
              style: text.titleMedium?.copyWith(color: tokens.ink),
            ),
            const SizedBox(height: Space.xs),
            Expanded(
              child: Text(
                context.l10n.exampleQuote,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            const _CardActions(dark: false),
          ],
        ),
      ),
    );
  }
}

/// Play and share glyphs at the bottom of a preview card (decorative).
class _CardActions extends StatelessWidget {
  const new({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final fill = dark ? Colors.white : tokens.inkButton;
    final glyph = dark ? tokens.brandDeep : tokens.onInkButton;
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
          child: Icon(Icons.play_arrow_rounded, size: 18, color: glyph),
        ),
        const Spacer(),
        Icon(
          Icons.ios_share_rounded,
          size: 18,
          color: dark ? Colors.white : tokens.ink,
        ),
      ],
    );
  }
}

/// White card with a hairline border and soft shadow, so it reads on the
/// light background.
class _Raised extends StatelessWidget {
  const new({required this.radius, required this.padding, required this.child});

  final double radius;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceCard,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: [
          BoxShadow(
            color: tokens.brandDeep.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
