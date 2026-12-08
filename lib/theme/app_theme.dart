import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static const String fontFamily = 'Outfit';

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Palette.sage700,
      onPrimary: Palette.white,
      secondary: Palette.sage500,
      onSecondary: Palette.white,
      error: Palette.recordRed,
      onError: Palette.white,
      surface: Palette.white,
      onSurface: Palette.ink,
      surfaceContainerHighest: Palette.mist,
      onSurfaceVariant: Palette.inkMuted,
      outline: Palette.sage100,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: Palette.white,
      extensions: const [AppTokens.light],
    );

    return base.copyWith(
      textTheme: base.textTheme
          .copyWith(
            displaySmall: const TextStyle(
              fontSize: 34,
              height: 1.12,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.6,
              color: Palette.ink,
            ),
            displayLarge: const TextStyle(
              fontSize: 56,
              height: 1,
              fontWeight: FontWeight.w400,
              letterSpacing: -1.5,
              color: Palette.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            headlineMedium: const TextStyle(
              fontSize: 30,
              height: 1.15,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.4,
              color: Palette.ink,
            ),
            titleMedium: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Palette.ink,
            ),
            bodyMedium: const TextStyle(fontSize: 14, color: Palette.ink),
            bodySmall: const TextStyle(fontSize: 12, color: Palette.inkMuted),
            labelLarge: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          )
          .apply(fontFamily: fontFamily),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Palette.mist,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.sm),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
