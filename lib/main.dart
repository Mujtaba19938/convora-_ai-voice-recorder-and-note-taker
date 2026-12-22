import 'dart:async';

import 'package:convora/app.dart';
import 'package:convora/core/config.dart';
import 'package:convora/core/font_licenses.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final settingsStore = SharedPrefsSettingsStore();
  final (settings, auth, _, _) = await (
    settingsStore.load(),
    _initAuth(),
    // Dates on to-dos in Urdu and Arabic.
    initializeDateFormatting(),
    LiquidGlassWidgets.initialize(),
  ).wait;
  runApp(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(settingsStore),
        initialSettingsProvider.overrideWithValue(settings),
        authServiceProvider.overrideWithValue(auth),
      ],
      child: LiquidGlassWidgets.wrap(
        // Steps the glass down on phones that can't draw it smoothly.
        adaptiveQuality: true,
        brightnessResolver: Theme.maybeBrightnessOf,
        theme: const GlassThemeData(),
        child: const ConvoraApp(),
      ),
    ),
  );
}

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
