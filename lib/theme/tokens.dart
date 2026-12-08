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
