import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/widgets/theme_reveal.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/catch_up.dart';
import 'package:convora/features/auth/auth_screen.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/paywall_screen.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/legal/legal_document.dart';
import 'package:convora/features/legal/legal_screen.dart';
import 'package:convora/features/library/recording_detail_screen.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/lock/app_lock.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/onboarding/onboarding_screen.dart';
import 'package:convora/features/onboarding/welcome_screen.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_screen.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todos_screen.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/updates/updates.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/features/usage/usage_question_screen.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Screens reachable before the user is in the app.
const _publicPaths = {'/welcome', '/onboarding', '/auth'};

/// Where to send someone on [location], or null to let them stay.
///
/// The app proper needs onboarding done and, when this build has accounts,
/// a signed-in user.
String? entryRedirect({
  required String location,
  required bool onboardingDone,
  required bool signedIn,
  required bool accountsAvailable,
  bool askUsage = false,
  String? authMode,
}) {
  // The legal pages are readable by everyone, signed in or not.
  if (location.startsWith('/legal/')) return null;
  final inside = onboardingDone && (signedIn || !accountsAvailable);
  // Once setup is done, whether to share usage data. Only on the way to
  // these two: a one-tap recording or a reminder must never wait for it.
  if (askUsage && onboardingDone) {
    if (location == '/usage' || (inside && location == '/')) {
      return location == '/usage' ? null : '/usage';
    }
    if (location == '/auth' && !inside) {
      return '/usage?mode=${authMode == 'signup' ? 'signup' : 'login'}';
    }
  }
  final public = location == '/usage' || _publicPaths.contains(location);
  if (inside) return public ? '/' : null;
  if (public && location != '/usage') return null;
  return onboardingDone ? '/auth?mode=login' : '/welcome';
}

GoRouter buildRouter(WidgetRef ref, Listenable refresh) => GoRouter(
  refreshListenable: refresh,
  redirect: (_, state) => entryRedirect(
    location: state.matchedLocation,
    onboardingDone: ref.read(settingsProvider).onboardingDone,
    signedIn: ref.read(authProvider) != null,
    accountsAvailable: ref.read(authServiceProvider).isAvailable,
    askUsage:
        ref.read(usageDataProvider).isSupported &&
        ref.read(settingsProvider).shareUsage == null,
    authMode: state.uri.queryParameters['mode'],
  ),
  routes: [
    GoRoute(path: '/', builder: (_, _) => const AppShell()),
    GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
    GoRoute(
      path: '/auth',
      builder: (_, state) => AuthScreen(
        key: ValueKey(state.uri.queryParameters['mode']),
        initialMode: state.uri.queryParameters['mode'] == 'login'
            ? AuthMode.logIn
            : AuthMode.signUp,
      ),
    ),
    GoRoute(
      path: '/record',
      pageBuilder: (_, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: const RecordingScreen(),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    ),
    GoRoute(
      path: '/usage',
      builder: (_, state) =>
          UsageQuestionScreen(authMode: state.uri.queryParameters['mode']),
    ),
    GoRoute(path: '/todos', builder: (_, _) => const TodosScreen()),
    GoRoute(path: '/plans', builder: (_, _) => const PaywallScreen()),
    GoRoute(
      path: '/legal/:doc',
      builder: (_, state) =>
          LegalScreen(doc: LegalDoc.fromSlug(state.pathParameters['doc'])),
    ),
    GoRoute(
      path: '/recording/:id',
      builder: (_, state) => RecordingDetailScreen(
        id: state.pathParameters['id']!,
        query: state.uri.queryParameters['q'] ?? '',
        openIn: state.uri.queryParameters['in'],
      ),
    ),
  ],
);

class ConvoraApp extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ConvoraApp> createState() => _ConvoraAppState();
}

class _ConvoraAppState extends ConsumerState<ConvoraApp> {
  /// Ticks when sign-in or onboarding state changes, so routes re-check.
  final ValueNotifier<int> _refresh = ValueNotifier(0);
  late final GoRouter _router = buildRouter(ref, _refresh);

  /// Back from Android's settings, reminders may now come on the minute.
  late final AppLifecycleListener _lifecycle;

  /// When the app was last left, to count coming back to it.
  DateTime? _left;

  @override
  void initState() {
    super.initState();
    ref.read(usageDataProvider).count(UsageEvent.appOpened);
    _lifecycle = AppLifecycleListener(
      onHide: () => _left = ref.read(clockProvider)(),
      onResume: () {
        // Not for a moment in another app or a permission dialog.
        final left = _left;
        if (left != null &&
            ref.read(clockProvider)().difference(left) >=
                const Duration(minutes: 30)) {
          ref.read(usageDataProvider).count(UsageEvent.appOpened);
        }
        _left = null;
        ref.read(reminderKeeperProvider.notifier)
          ..recheckExact()
          ..refresh();
        unawaited(ref.read(offlineModeProvider.notifier).resume());
        // Recordings made without internet.
        unawaited(ref.read(catchUpProvider.notifier).run());
        // A plan bought, renewed or cancelled meanwhile.
        if (ref.read(authProvider) != null) {
          unawaited(ref.read(planProvider.notifier).refresh());
        }
      },
    );
    ref
      ..listenManual(authProvider, (_, _) => _refresh.value++)
      ..listenManual(catchUpProvider, (_, _) {})
      // A plan that now includes backup starts it.
      ..listenManual(knownPlanProvider.select((p) => p?.limits.backup), (
        before,
        now,
      ) {
        if (now != null && now != BackupLevel.none && before != now) {
          unawaited(ref.read(recordingsProvider.notifier).syncNow());
        }
      })
      ..listenManual(
        settingsProvider.select((s) => s.onboardingDone),
        (_, _) => _refresh.value++,
      )
      // A tapped reminder opens its recording.
      ..listenManual(reminderKeeperProvider, (_, id) {
        if (id == null) return;
        ref.read(reminderKeeperProvider.notifier).opened();
        if (ref.read(recordingsProvider.notifier).byId(id) != null) {
          unawaited(_router.push('/recording/$id'));
        }
      }, fireImmediately: true)
      // Everything plays at the speed last picked.
      ..listenManual(
        settingsProvider.select((s) => s.playbackSpeed),
        (_, speed) =>
            unawaited(ref.read(playbackServiceProvider).setSpeed(speed)),
        fireImmediately: true,
      );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = ref.watch(settingsProvider.select((s) => s.darkMode));
    return MaterialApp.router(
      title: 'Convora',
      locale: ref.watch(appLocaleProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      // The reveal snapshots the old frame, so the theme must switch at
      // once rather than cross-fade.
      themeAnimationDuration: Duration.zero,
      routerConfig: _router,
      builder: (context, child) {
        Widget content = AppLockGate(
          // Above every screen: an update required covers them all.
          child: UpdateGate(
            child: ThemeReveal(
              child: Toaster(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
        // Urdu and Arabic: the only right-to-left languages the app has.
        if (Directionality.of(context) == TextDirection.rtl) {
          content = Theme(
            data: AppTheme.forArabicScript(Theme.of(context)),
            child: content,
          );
        }
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: content,
        );
      },
    );
  }
}
