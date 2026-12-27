import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/phone_speech.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The list prices in US dollars, shown when the store can't give local
/// ones (a build from outside Google Play).
const Map<(Plan, bool), String> _listPrices = {
  (Plan.pro, false): r'$7.99',
  (Plan.pro, true): r'$59.99',
  (Plan.ultra, false): r'$19.99',
  (Plan.ultra, true): r'$149.99',
};

/// The three plans side by side, with buying, restoring and managing.
class PaywallScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  bool _yearly = true;
  List<PlanOffer> _offers = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(usageDataProvider).count(UsageEvent.plansOpened);
    unawaited(_load());
  }

  Future<void> _load() async {
    unawaited(ref.read(planProvider.notifier).refresh());
    final offers = await ref.read(billingServiceProvider).offers();
    if (mounted) setState(() => _offers = offers);
  }

  PlanOffer? _offer(Plan plan) =>
      _offers.where((o) => o.plan == plan && o.yearly == _yearly).firstOrNull;

  Future<void> _buy(PlanOffer offer, Plan current) async {
    final l = context.l10n;
    final toast = Toaster.of(context);
    final usage = ref.read(usageDataProvider);
    final trial = offer.trialDays > 0;
    usage.count(UsageEvent.purchaseStarted(yearly: offer.yearly, trial: trial));
    setState(() => _busy = true);
    try {
      final outcome = await ref
          .read(billingServiceProvider)
          .buy(offer, current: current);
      if (outcome == PurchaseOutcome.cancelled || !mounted) return;
      usage.count(UsageEvent.purchaseDone(yearly: offer.yearly, trial: trial));
      if (trial) {
        // Reminds the user before the trial turns into a charge.
        final ends = ref
            .read(clockProvider)()
            .add(Duration(days: offer.trialDays));
        ref.read(settingsProvider.notifier).setTrialEndsAt(ends);
      }
      final updated = await ref.read(planProvider.notifier).waitFor(offer.plan);
      if (!mounted) return;
      // Backup may have just become part of the plan.
      unawaited(ref.read(recordingsProvider.notifier).syncNow());
      unawaited(
        toast.show(
          updated ? l.purchaseDone(offer.plan.localized(l)) : l.purchasePending,
        ),
      );
    } on BillingFailure {
      unawaited(toast.show(l.purchaseFailed, kind: ToastKind.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final l = context.l10n;
    final toast = Toaster.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(billingServiceProvider).restore();
      await ref.read(planProvider.notifier).refresh();
      if (!mounted) return;
      unawaited(ref.read(recordingsProvider.notifier).syncNow());
      unawaited(toast.show(l.restoreDone));
    } on BillingFailure {
      unawaited(toast.show(l.purchaseFailed, kind: ToastKind.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final billing = ref.watch(billingServiceProvider);
    final info = ref.watch(knownPlanProvider);
    final current = info?.plan ?? Plan.free;

    return Scaffold(
      body: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.xxl,
            ),
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: l.back,
                    onPressed: () => context.pop(),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(l.plansTitle, style: text.headlineSmall),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              Center(
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(l.billingMonthly)),
                    ButtonSegment(value: true, label: Text(l.billingYearly)),
                  ],
                  selected: {_yearly},
                  onSelectionChanged: (v) => setState(() => _yearly = v.first),
                ),
              ),
              const SizedBox(height: Space.lg),
              for (final plan in Plan.values) ...[
                PlanCard(
                  plan: plan,
                  yearly: _yearly,
                  offer: _offer(plan),
                  current: plan == current,
                  // Paid plans are bought, never "bought down" to Free here:
                  // that's cancelling, in the store.
                  onBuy: switch (_offer(plan)) {
                    final o? when !_busy && plan.index > current.index =>
                      () => unawaited(_buy(o, current)),
                    _ => null,
                  },
                ),
                const SizedBox(height: Space.md),
              ],
              if (!billing.storeAvailable)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  child: Text(
                    l.plansNotOnSale,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: tokens.ink),
                  ),
                ),
              if (billing.storeAvailable)
                TextButton(
                  onPressed: _busy ? null : () => unawaited(_restore()),
                  style: TextButton.styleFrom(foregroundColor: tokens.ink),
                  child: Text(l.restorePurchases),
                ),
              if (current != Plan.free && billing.storeAvailable)
                TextButton(
                  onPressed: () => unawaited(
                    openLegalPage(context, ref, manageSubscriptionsUrl),
                  ),
                  style: TextButton.styleFrom(foregroundColor: tokens.ink),
                  child: Text(l.manageSubscription),
                ),
              const SizedBox(height: Space.md),
              Text(
                l.lengthNote,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
              const SizedBox(height: Space.md),
              const LegalNotice(),
            ],
          ),
        ),
      ),
    );
  }
}

/// One plan: its price, what it includes, and the button to get it.
class PlanCard extends ConsumerWidget {
  const new({
    required this.plan,
    required this.yearly,
    required this.current,
    this.offer,
    this.onBuy,
    super.key,
  });

  final Plan plan;
  final bool yearly;
  final bool current;

  /// The store's offer; null when the store has none (or no store).
  final PlanOffer? offer;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final hasOffline = ref.watch(phoneSpeechProvider).isSupported;
    final limits = PlanLimits.of(plan);
    final number = NumberFormat.decimalPattern(l.localeName);
    final price = offer?.price ?? _listPrices[(plan, yearly)];
    final trial = offer?.trialDays ?? 0;

    return GlassSurface(
      tint: tokens.surfaceCard.withValues(alpha: 0.9),
      radius: Radii.md,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.localized(l),
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (current) _Badge(label: l.currentPlan),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(switch (price) {
            null => l.priceFree,
            final p when yearly => l.pricePerYear(p),
            final p => l.pricePerMonth(p),
          }, style: text.titleMedium?.copyWith(color: tokens.inkMuted)),
          if (trial > 0 && !current) ...[
            const SizedBox(height: Space.sm),
            _Badge(label: l.trialBadge(trial), highlight: true),
          ],
          const SizedBox(height: Space.md),
          for (final feature in [
            l.featRecording,
            if (limits.transcriptions case final t?)
              l.featTranscriptions(t, limits.maxMinutes)
            else
              l.featMinutes(
                number.format(limits.minutes ?? 0),
                limits.maxMinutes,
              ),
            l.featSummaries,
            l.featMessages(number.format(limits.messages)),
            l.featFiles(limits.files),
            if (hasOffline && plan.isAtLeast(OfflineMode.minPlan))
              l.featOffline,
            if (limits.backup == BackupLevel.text) l.featBackupText,
            if (limits.backup == BackupLevel.all) l.featBackupAll,
            if (limits.beta) l.featBeta,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: tokens.brand,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(feature, style: text.bodyMedium)),
                ],
              ),
            ),
          if (plan != Plan.free && !current) ...[
            const SizedBox(height: Space.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onBuy,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.inkButton,
                  foregroundColor: tokens.onInkButton,
                ),
                child: Text(
                  trial > 0 ? l.startTrial : l.choosePlan(plan.localized(l)),
                ),
              ),
            ),
            if (price != null) ...[
              const SizedBox(height: Space.sm),
              Text(switch (yearly
                  ? l.pricePerYear(price)
                  : l.pricePerMonth(price)) {
                final p when trial > 0 => l.subscriptionTermsTrial(trial, p),
                final p => l.subscriptionTerms(p),
              }, style: text.bodySmall?.copyWith(color: tokens.inkMuted)),
            ],
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const new({required this.label, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: highlight
            ? tokens.brandTint
            : tokens.ink.withValues(alpha: 0.08),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: tokens.ink, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
