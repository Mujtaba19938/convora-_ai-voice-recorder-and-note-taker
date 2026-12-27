import 'dart:async';

import 'package:convora/app.dart';
import 'package:convora/core/config.dart';
import 'package:convora/core/crash_reports.dart';
import 'package:convora/core/licenses.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicenses();
  final settingsStore = SharedPrefsSettingsStore();
  final (settings, auth, _) = await (
    settingsStore.load(),
    _initAuth(),
    // Dates on to-dos in Urdu and Arabic.
    initializeDateFormatting(),
  ).wait;
  final crashes = _crashReporter(auth);
  reportUncaughtErrors(crashes);
  unawaited(crashes.setEnabled(enabled: settings.crashReports));
  final usage = _usageData();
  if (settings.shareUsage ?? false) {
    unawaited(usage.setEnabled(enabled: true));
  }
  runApp(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(settingsStore),
        initialSettingsProvider.overrideWithValue(settings),
        authServiceProvider.overrideWithValue(auth),
        crashReporterProvider.overrideWithValue(crashes),
        usageDataProvider.overrideWithValue(usage),
      ],
      child: const ConvoraApp(),
    ),
  );
}

/// Crash reports from released Android builds. They need Firebase running,
/// which is when [auth] has accounts.
CrashReporter _crashReporter(AuthService auth) =>
    kReleaseMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        auth.isAvailable
    ? const FirebaseCrashReporter()
    : const NoCrashReporter();

/// Usage data from released Android builds that were given a PostHog key.
UsageData _usageData() =>
    kReleaseMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        AppConfig.postHogKey.isNotEmpty
    ? PostHogUsageData(AppConfig.postHogKey)
    : const NoUsageData();

/// Firebase accounts when this build has a Firebase config, else none.
Future<AuthService> _initAuth() async {
  final FirebaseOptions options;
  try {
    options = DefaultFirebaseOptions.currentPlatform;
    // `flutterfire configure` throws this for platforms it wasn't run for.
    // ignore: avoid_catching_errors
  } on UnsupportedError {
    return const UnconfiguredAuthService();
  }
  if (options.apiKey.isEmpty) return const UnconfiguredAuthService();
  try {
    await Firebase.initializeApp(options: options);
    return FirebaseAuthService(
      googleServerClientId: AppConfig.googleServerClientId,
    );
  } on FirebaseException catch (e, st) {
    debugPrint('Firebase failed to start: ${e.code}\n$st');
    return const UnconfiguredAuthService();
  }
}
