import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/pill_button.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Asks once whether to share usage data. Yes and No weigh the same.
class UsageQuestionScreen extends ConsumerWidget {
  const new({super.key, this.authMode});

  /// Where to go on: signing up or logging in, or null for the app.
  final String? authMode;

  void _answer(BuildContext context, WidgetRef ref, {required bool share}) {
    final usage = ref.read(usageDataProvider);
    ref.read(settingsProvider.notifier).setShareUsage(enabled: share);
    if (share) {
      unawaited(usage.setEnabled(enabled: true));
      usage.count(
        authMode == 'signup' ? UsageEvent.setupFinished : UsageEvent.appOpened,
      );
    }
    context.go(authMode == null ? '/' : '/auth?mode=$authMode');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    Widget point(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: tokens.brand),
          const SizedBox(width: Space.md),
          Expanded(
            child: Text(
              label,
              style: text.bodyLarge?.copyWith(color: tokens.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      body: GradientBackground(
        colors: tokens.onboardingGradient,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xl - 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(top: Space.xl * 2),
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l.usageTitle,
                          style: text.headlineLarge?.copyWith(
                            color: tokens.headline,
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                            letterSpacing: AppTheme.tracking(context, -0.6),
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        l.usageBody,
                        style: text.bodyLarge?.copyWith(
                          color: tokens.inkMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      point(Icons.mic_off_outlined, l.usageNever),
                      point(Icons.shuffle_rounded, l.usageRandom),
                      point(Icons.settings_outlined, l.usageChange),
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                InkPillButton(
                  label: l.usageYes,
                  onPressed: () => _answer(context, ref, share: true),
                ),
                const SizedBox(height: Space.md),
                InkPillButton(
                  label: l.usageNo,
                  onPressed: () => _answer(context, ref, share: false),
                ),
                const SizedBox(height: Space.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
