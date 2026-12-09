import 'package:material_ui/material_ui.dart';

/// Raw design values for Convora. Only `lib/theme/` should reference these
/// directly; widgets read them through [AppTokens].
abstract final class Palette {
  static const Color ink = Color(0xFF111413);
  static const Color inkMuted = Color(0xFF5F6664);
  static const Color white = Color(0xFFFFFFFF);
  static const Color mist = Color(0xFFF4F6F5);
  static const Color sage900 = Color(0xFF234A3D);
  static const Color sage700 = Color(0xFF2F5D4E);
  static const Color sage500 = Color(0xFF5C8676);
  static const Color sage300 = Color(0xFF9DB8AD);
  static const Color sage100 = Color(0xFFDCE7E2);
  static const Color recordRed = Color(0xFFE5532D);
  static const Color peach = Color(0xFFF7DCC8);

  // Night palette.
  static const Color night = Color(0xFF0D1311);
  static const Color night800 = Color(0xFF131C19);
  static const Color night700 = Color(0xFF1B2723);
  static const Color night600 = Color(0xFF24332D);
  static const Color nightInk = Color(0xFFEEF3F0);
  static const Color nightInkMuted = Color(0xFFA2AFAA);
  static const Color nightSage = Color(0xFF86B5A3);
  static const Color nightHeadline = Color(0xFFCFE4DA);
  static const Color nightPeach = Color(0xFF4A3529);
}

/// Semantic design tokens, exposed on the theme as an extension.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const new({
    required this.brand,
    required this.brandDeep,
    required this.ink,
    required this.inkMuted,
    required this.surfaceGlass,
    required this.glassBorder,
    required this.recordDot,
    required this.homeGradient,
    required this.recordingGradient,
    required this.onboardingGradient,
    required this.accentGradient,
    required this.brandTint,
    required this.headline,
    required this.surfaceCard,
    required this.surfaceMuted,
    required this.cardBorder,
    required this.inkButton,
    required this.onInkButton,
    required this.isDark,
  });

  static const AppTokens light = AppTokens(
    brand: Palette.sage700,
    brandDeep: Palette.sage900,
    ink: Palette.ink,
    inkMuted: Palette.inkMuted,
    surfaceGlass: Color(0x99FFFFFF),
    glassBorder: Color(0xCCFFFFFF),
    recordDot: Palette.recordRed,
    homeGradient: [
      Palette.white,
      Palette.mist,
      Palette.sage300,
      Palette.sage500,
      Palette.sage500,
    ],
    recordingGradient: [
      Palette.white,
      Palette.mist,
      Palette.sage500,
      Palette.sage700,
    ],
    onboardingGradient: [
      Palette.white,
      Palette.white,
      Palette.mist,
      Palette.sage100,
    ],
    accentGradient: [Palette.peach, Palette.sage100],
    brandTint: Palette.sage100,
    headline: Palette.sage900,
    surfaceCard: Palette.white,
    surfaceMuted: Palette.mist,
    cardBorder: Color(0x14111413),
    inkButton: Palette.ink,
    onInkButton: Palette.white,
    isDark: false,
  );

  static const AppTokens dark = AppTokens(
    brand: Palette.nightSage,
    brandDeep: Palette.sage700,
    ink: Palette.nightInk,
    inkMuted: Palette.nightInkMuted,
    surfaceGlass: Color(0x991B2723),
    glassBorder: Color(0x26FFFFFF),
    recordDot: Color(0xFFF0704F),
    homeGradient: [
      Palette.night,
      Palette.night800,
      Palette.night700,
      Palette.sage900,
      Palette.sage900,
    ],
    recordingGradient: [
      Palette.night,
      Palette.night800,
      Palette.sage700,
      Palette.sage900,
    ],
    onboardingGradient: [
      Palette.night,
      Palette.night,
      Palette.night800,
      Palette.night700,
    ],
    accentGradient: [Palette.nightPeach, Palette.night600],
    brandTint: Palette.night600,
    headline: Palette.nightHeadline,
    surfaceCard: Palette.night700,
    surfaceMuted: Palette.night600,
    cardBorder: Color(0x1FFFFFFF),
    inkButton: Palette.nightInk,
    onInkButton: Palette.night,
    isDark: true,
  );

  final Color brand;
  final Color brandDeep;
  final Color ink;
  final Color inkMuted;
  final Color surfaceGlass;
  final Color glassBorder;
  final Color recordDot;
  final List<Color> homeGradient;
  final List<Color> recordingGradient;

  /// Light background for welcome, onboarding and sign-in.
  final List<Color> onboardingGradient;

  /// Warm-to-sage fill for small highlight pills.
  final List<Color> accentGradient;

  /// Pale brand fill for selected cards and icon tiles.
  final Color brandTint;

  /// Large display headlines (welcome, onboarding, sign-in).
  final Color headline;

  /// Opaque card and sheet fill; use with alpha for frosted cards.
  final Color surfaceCard;

  /// Quieter fill: secondary buttons, inputs.
  final Color surfaceMuted;

  /// Hairline around cards and outlined buttons.
  final Color cardBorder;

  /// Fill of the main call-to-action button and selected states.
  final Color inkButton;

  /// Text and icons on [inkButton].
  final Color onInkButton;

  final bool isDark;

  static AppTokens of(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>();
    assert(tokens != null, 'AppTokens missing from ThemeData.extensions');
    return tokens!;
  }

  @override
  AppTokens copyWith() => this;

  @override
  AppTokens lerp(AppTokens? other, double t) => this;
}

abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double sm = 12;
  static const double md = 18;
  static const double lg = 24;
  static const double xl = 32;
  static const double pill = 999;
}

/// Minimum tap target size used across the app.
const double kMinTap = 44;
