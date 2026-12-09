import 'dart:ui';

import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Frosted, translucent surface used for cards, chips and pill buttons.
class GlassSurface extends StatelessWidget {
  const new({
    required this.child,
    super.key,
    this.radius = Radii.lg,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.blur = 18,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint ?? tokens.surfaceGlass,
            borderRadius: shape,
            border: Border.all(color: tokens.glassBorder),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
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

/// Round white icon button with a soft shadow (back, bell, close).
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
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: background ?? tokens.surfaceCard,
          shape: const CircleBorder(),
          elevation: 0,
          shadowColor: Colors.black12,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, size: 20, color: foreground ?? tokens.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass pill button with an optional leading icon (Stop / Pause).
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
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: GlassSurface(
          radius: Radii.pill,
          tint: Colors.white.withValues(alpha: 0.16),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg + 2,
            vertical: Space.md,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: Space.sm),
              ],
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
      ),
    );
  }
}
