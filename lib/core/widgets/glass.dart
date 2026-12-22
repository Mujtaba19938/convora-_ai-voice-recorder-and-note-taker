import 'package:convora/theme/tokens.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What a [GlassSurface] is part of. Apple keeps glass for the controls that
/// float above an app's content, and gives content solid surfaces (HIG,
/// Materials › Liquid Glass).
enum GlassRole {
  /// A card, list group or panel that scrolls with the content.
  content,

  /// A bar or button that floats above the content: the tab pill, the
  /// recorder's buttons, the chat box.
  controls,
}

/// The theme's Liquid Glass, filled with [tint]: the more opaque the tint,
/// the less of what's behind shows through.
LiquidGlassSettings tintedGlass(BuildContext context, Color tint) {
  const plain = LiquidGlassSettings();
  final theme = GlassThemeData.of(context).settingsFor(context);
  return (theme?.applyTo(plain) ?? plain).copyWith(glassColor: tint);
}

/// The app's surface for cards, bars and floating panels.
///
/// Content is a tinted card with no blur, so it reads clearly and long
/// lists scroll smoothly. Controls are real Liquid Glass; with Increase
/// Contrast on, they turn opaque.
class GlassSurface extends StatelessWidget {
  const new({
    required this.child,
    super.key,
    this.radius = Radii.lg,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.role = GlassRole.content,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final GlassRole role;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final opaque = MediaQuery.highContrastOf(context);
    if (role == GlassRole.controls && !opaque) {
      final base = tint ?? tokens.surfaceGlass;
      return GlassContainer(
        useOwnLayer: true,
        quality: GlassQuality.premium,
        shape: LiquidRoundedSuperellipse(borderRadius: radius),
        // Lighter than the caller's tint, so the content shows through.
        settings: tintedGlass(
          context,
          base.withValues(alpha: base.a > 0.62 ? 0.62 : base.a),
        ),
        padding: padding,
        child: child,
      );
    }
    final fill = tint ?? tokens.surfaceGlass;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: role == GlassRole.controls ? fill.withValues(alpha: 1) : fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: role == GlassRole.controls
              ? tokens.ink.withValues(alpha: 0.5)
              : tokens.glassBorder,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Full-screen vertical gradient background.
class GradientBackground extends StatelessWidget {
  const new({required this.colors, required this.child, super.key});

  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: child,
    );
  }
}

/// Round Liquid Glass icon button (back, bell, close), filled with
/// [background] when given.
class CircleIconButton extends StatelessWidget {
  const new({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
    this.size = kMinTap,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Tooltip(
      message: tooltip,
      child: GlassIconButton(
        icon: Icon(icon),
        semanticLabel: tooltip,
        size: size,
        iconSize: 20,
        iconColor: foreground ?? tokens.ink,
        tintColor: background,
        style: background == null
            ? GlassButtonStyle.filled
            : GlassButtonStyle.prominent,
        useOwnLayer: true,
        onPressed: onPressed,
      ),
    );
  }
}

/// Liquid Glass pill button with an optional leading icon (Stop / Pause).
class GlassPillButton extends StatelessWidget {
  const new({
    required this.label,
    required this.onPressed,
    super.key,
    this.leading,
  });

  final String label;
  final Widget? leading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GlassButton.custom(
      label: label,
      size: GlassButtonSize.large,
      useOwnLayer: true,
      enabled: onPressed != null,
      onTap: onPressed ?? () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg + 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: Space.sm)],
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
