import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static const String fontFamily = 'Outfit';

  static ThemeData light() => _build(
    const ColorScheme(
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
    ),
    AppTokens.light,
  );

  static ThemeData dark() => _build(
    const ColorScheme(
      brightness: Brightness.dark,
      primary: Palette.nightSage,
      onPrimary: Palette.night,
      secondary: Palette.sage500,
      onSecondary: Palette.night,
      error: Color(0xFFF0704F),
      onError: Palette.night,
      surface: Palette.night700,
      onSurface: Palette.nightInk,
      surfaceContainerHighest: Palette.night600,
      onSurfaceVariant: Palette.nightInkMuted,
      outline: Palette.night600,
    ),
    AppTokens.dark,
  );

  static ThemeData _build(ColorScheme scheme, AppTokens tokens) {
    final ink = tokens.ink;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: tokens.homeGradient.first,
      extensions: [tokens],
    );

    return base.copyWith(
      textTheme: base.textTheme
          .copyWith(
            displaySmall: TextStyle(
              fontSize: 34,
              height: 1.12,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.6,
              color: ink,
            ),
            displayLarge: TextStyle(
              fontSize: 56,
              height: 1,
              fontWeight: FontWeight.w400,
              letterSpacing: -1.5,
              color: ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            headlineMedium: TextStyle(
              fontSize: 30,
              height: 1.15,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.4,
              color: ink,
            ),
            titleMedium: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: ink,
            ),
            bodyMedium: TextStyle(fontSize: 14, color: ink),
            bodySmall: TextStyle(fontSize: 12, color: tokens.inkMuted),
            labelLarge: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          )
          .apply(fontFamily: fontFamily),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceMuted,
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
