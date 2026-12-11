import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:purchases_flutter/purchases_flutter.dart';

/// The user's plan (from the backend) and buying one (from the store).
abstract interface class BillingService {
  /// Whether plans can be bought in this build: a Play Store install with
  /// the store set up.
  bool get storeAvailable;

  /// The signed-in user's plan and this month's use.
  Future<PlanInfo> fetchPlan();

  /// The plans on sale, with prices in the user's currency. Empty when the
  /// store can't be reached.
  Future<List<PlanOffer>> offers();

  /// Buys [offer]. [current] is the plan held now, so an upgrade replaces
  /// it rather than adding a second subscription.
  Future<PurchaseOutcome> buy(PlanOffer offer, {Plan current = Plan.free});

  /// Brings back purchases made on this store account before.
  Future<void> restore();
}

/// Play's page for managing the user's subscriptions.
final Uri manageSubscriptionsUrl = Uri.parse(
  'https://play.google.com/store/account/subscriptions'
  '?package=com.convora.convora',
);

/// The plan from the `convora-ai` backend, purchases through RevenueCat.
class AppBillingService implements BillingService {
  new({
    required this.baseUrl,
    required this.apiKey,
    required this.storeKey,
    required this._userToken,
    required this._userId,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final String apiKey;

  /// RevenueCat's public SDK key; empty until the store is set up.
  final String storeKey;
  final Future<String?> Function() _userToken;
  final String? Function() _userId;
  final http.Client _client;

  String? _storeUser;

  @override
  bool get storeAvailable =>
      storeKey.isNotEmpty && !kIsWeb && defaultTargetPlatform == .android;

  @override
  Future<PlanInfo> fetchPlan() async {
    final token = await _userToken();
    if (token == null) return PlanInfo.free();
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl/functions/v1/convora-ai/plan'),
            headers: {
              'apikey': apiKey,
              'Authorization': 'Bearer $apiKey',
              'X-User-Token': token,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const BillingFailure('timeout');
    } on http.ClientException {
      throw const BillingFailure('network');
    } on SocketException {
      throw const BillingFailure('network');
    }
    if (response.statusCode != 200) {
      throw BillingFailure('HTTP ${response.statusCode}');
    }
    try {
      return PlanInfo.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>,
      );
    } on Object {
      throw const BillingFailure('bad reply');
    }
  }

  /// Sets up RevenueCat for the signed-in user, whose purchases the
  /// backend then credits by their account id.
  Future<void> _ready() async {
    final uid = _userId();
    if (uid == null) throw const BillingFailure('signed out');
    if (_storeUser == uid) return;
    if (await Purchases.isConfigured) {
      await Purchases.logIn(uid);
    } else {
      await Purchases.configure(
        PurchasesConfiguration(storeKey)..appUserID = uid,
      );
    }
    _storeUser = uid;
  }

  @override
  Future<List<PlanOffer>> offers() async {
    if (!storeAvailable) return const [];
    try {
      await _ready();
      final offering = (await Purchases.getOfferings()).current;
      return [
        for (final p in offering?.availablePackages ?? const <Package>[])
          ?_offer(p),
      ];
    } on PlatformException catch (e) {
      debugPrint('store offers failed: ${e.code}');
      return const [];
    }
  }

  static PlanOffer? _offer(Package package) {
    final product = package.storeProduct;
    // Play ids look like "ultra:yearly" (subscription:base plan).
    final id = product.identifier.toLowerCase();
    final plan = id.startsWith('ultra')
        ? Plan.ultra
        : id.startsWith('pro')
        ? Plan.pro
        : null;
    if (plan == null) return null;
    final yearly =
        package.packageType == PackageType.annual ||
        id.contains('year') ||
        id.contains('annual');
    final free = product.defaultOption?.freePhase?.billingPeriod;
    final trialDays = switch (free?.unit) {
      PeriodUnit.day => free!.value,
      PeriodUnit.week => free!.value * 7,
      PeriodUnit.month => free!.value * 30,
      _ => 0,
    };
    return PlanOffer(
      plan: plan,
      yearly: yearly,
      price: product.priceString,
      trialDays: trialDays,
      handle: package,
    );
  }

  @override
  Future<PurchaseOutcome> buy(
    PlanOffer offer, {
    Plan current = Plan.free,
  }) async {
    final package = offer.handle;
    if (package is! Package) throw const BillingFailure('not on sale');
    try {
      await _ready();
      final info = await Purchases.getCustomerInfo();
      final owned = info.activeSubscriptions
          .where((id) => id != package.storeProduct.identifier)
          .firstOrNull;
      await Purchases.purchase(
        PurchaseParams.package(
          package,
          // Switching plans replaces the old subscription at once, with
          // what's left of it credited.
          productChangeInfo: owned == null
              ? null
              : StoreProductChangeInfo(
                  owned,
                  replacementMode: StoreReplacementMode.withTimeProration,
                ),
        ),
      );
      return PurchaseOutcome.bought;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return PurchaseOutcome.cancelled;
      }
      throw BillingFailure(code.name);
    }
  }

  @override
  Future<void> restore() async {
    if (!storeAvailable) throw const BillingFailure('no store');
    try {
      await _ready();
      await Purchases.restorePurchases();
    } on PlatformException catch (e) {
      throw BillingFailure(PurchasesErrorHelper.getErrorCode(e).name);
    }
  }
}

/// Scripted stand-in for tests.
class FakeBillingService implements BillingService {
  PlanInfo plan = PlanInfo.free();

  @override
  bool storeAvailable = true;

  List<PlanOffer> onSale = const [
    PlanOffer(plan: Plan.pro, yearly: false, price: r'$7.99'),
    PlanOffer(plan: Plan.pro, yearly: true, price: r'$59.99', trialDays: 7),
    PlanOffer(plan: Plan.ultra, yearly: false, price: r'$19.99'),
    PlanOffer(plan: Plan.ultra, yearly: true, price: r'$149.99'),
  ];

  /// What the next buy does; a purchase also moves [plan] to the offer's.
  PurchaseOutcome outcome = PurchaseOutcome.bought;

  /// Thrown by the next call, then cleared.
  BillingFailure? error;

  final bought = <PlanOffer>[];
  int restores = 0;
  int fetches = 0;

  void _throwIfSet() {
    final e = error;
    if (e != null) {
      error = null;
      throw e;
    }
  }

  @override
  Future<PlanInfo> fetchPlan() async {
    fetches++;
    _throwIfSet();
    return plan;
  }

  @override
  Future<List<PlanOffer>> offers() async => storeAvailable ? onSale : const [];

  @override
  Future<PurchaseOutcome> buy(
    PlanOffer offer, {
    Plan current = Plan.free,
  }) async {
    _throwIfSet();
    if (outcome == PurchaseOutcome.bought) {
      bought.add(offer);
      plan = PlanInfo(plan: offer.plan, limits: PlanLimits.of(offer.plan));
    }
    return outcome;
  }

  @override
  Future<void> restore() async {
    restores++;
    _throwIfSet();
  }
}

final billingServiceProvider = Provider<BillingService>(
  (ref) => AppBillingService(
    baseUrl: AppConfig.supabaseUrl,
    apiKey: AppConfig.supabaseKey,
    storeKey: AppConfig.revenueCatKey,
    userToken: () => ref.read(authServiceProvider).idToken(),
    userId: () => ref.read(authProvider)?.id,
  ),
);

/// The signed-in user's plan; null while unknown (signed out, offline, or
/// no backend). Unknown never blocks anything: the server has the last word.
class PlanNotifier extends AsyncNotifier<PlanInfo?> {
  @override
  Future<PlanInfo?> build() async {
    final user = ref.watch(authProvider.select((u) => u?.id));
    if (user == null || !AppConfig.hasBackend) return null;
    try {
      return await ref.read(billingServiceProvider).fetchPlan();
    } on BillingFailure catch (e) {
      debugPrint('plan lookup failed: ${e.reason}');
      return null;
    }
  }

  /// Asks the server again, keeping what's known if that fails.
  Future<void> refresh() async {
    try {
      final info = await ref.read(billingServiceProvider).fetchPlan();
      if (ref.mounted) state = AsyncData(info);
    } on BillingFailure catch (e) {
      debugPrint('plan refresh failed: ${e.reason}');
    }
  }

  /// After a purchase the store tells the backend within seconds; waits
  /// until the plan reaches at least [wanted]. Whether it did.
  Future<bool> waitFor(Plan wanted, {int tries = 6}) async {
    for (var i = 0; i < tries; i++) {
      await refresh();
      if (!ref.mounted) return false;
      if (state.value?.plan.isAtLeast(wanted) ?? false) return true;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return false;
  }
}

final planProvider = AsyncNotifierProvider<PlanNotifier, PlanInfo?>(
  PlanNotifier.new,
);

/// The plan in use when it's known, for gates that should hold back only
/// when the plan surely doesn't allow something.
final knownPlanProvider = Provider<PlanInfo?>(
  (ref) => ref.watch(planProvider).value,
);

/// How many photos and files one recording may hold: the plan's number, or
/// the app's own most while the plan isn't known.
final attachmentLimitProvider = Provider<int>(
  (ref) => ref.watch(knownPlanProvider)?.limits.files ?? maxAttachments,
);
