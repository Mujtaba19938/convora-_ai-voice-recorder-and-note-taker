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
      // Material's off switch draws its thumb and border in `outline`,
      // which in the dark scheme nearly matches the cards; use the muted
      // ink instead so an off switch is still plainly a switch.
      switchTheme: SwitchThemeData(
        thumbColor: _offOnly(scheme.onSurfaceVariant),
        trackOutlineColor: _offOnly(scheme.onSurfaceVariant),
        trackColor: _offOnly(tokens.isDark ? Palette.night800 : null),
      ),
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

  /// [color] for an enabled switch that is off; Material's default
  /// otherwise (null).
  static WidgetStateProperty<Color?> _offOnly(Color? color) =>
      WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ||
                states.contains(WidgetState.disabled)
            ? null
            : color,
      );

  /// [theme] for Arabic-script languages: no letter tracking, which pulls
  /// joined letters apart, and default line height for their taller marks.
  static ThemeData forArabicScript(ThemeData theme) {
    TextStyle? loosen(TextStyle? s) =>
        s?.copyWith(letterSpacing: 0, height: s.height == null ? null : 1.3);
    final t = theme.textTheme;
    return theme.copyWith(
      textTheme: TextTheme(
        displayLarge: loosen(t.displayLarge),
        displayMedium: loosen(t.displayMedium),
        displaySmall: loosen(t.displaySmall),
        headlineLarge: loosen(t.headlineLarge),
        headlineMedium: loosen(t.headlineMedium),
        headlineSmall: loosen(t.headlineSmall),
        titleLarge: loosen(t.titleLarge),
        titleMedium: loosen(t.titleMedium),
        titleSmall: loosen(t.titleSmall),
        bodyLarge: loosen(t.bodyLarge),
        bodyMedium: loosen(t.bodyMedium),
        bodySmall: loosen(t.bodySmall),
        labelLarge: loosen(t.labelLarge),
        labelMedium: loosen(t.labelMedium),
        labelSmall: loosen(t.labelSmall),
      ),
    );
  }

  /// [value] as letter spacing, or none for right-to-left (Arabic-script)
  /// text.
  static double tracking(BuildContext context, double value) =>
      Directionality.of(context) == TextDirection.rtl ? 0 : value;
}
