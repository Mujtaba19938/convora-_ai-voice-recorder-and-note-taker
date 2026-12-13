import 'dart:ui';

import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// What a [GlassSurface] is part of. Apple keeps glass for the controls that
/// float above an app's content, and gives content solid surfaces (HIG,
/// Materials › Liquid Glass); on iPhone the two render differently.
enum GlassRole {
  /// A card, list group or panel that scrolls with the content.
  content,

  /// A bar or button that floats above the content: the tab pill, the
  /// recorder's buttons, the chat box.
  controls,
}

/// Frosted, translucent surface used for cards, chips and pill buttons.
///
/// On Android every role keeps Convora's frosted look. On iPhone, content is
/// a solid card and controls get a Liquid Glass look: a stronger, more
/// saturated blur, a lighter fill, a bright rim and a soft shadow. With
/// Increase Contrast on, controls turn opaque.
class GlassSurface extends StatelessWidget {
  const new({
    required this.child,
    super.key,
    this.radius = Radii.lg,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.blur = 18,
    this.role = GlassRole.content,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final double blur;
  final GlassRole role;

  @override
  Widget build(BuildContext context) {
    if (isApple(context)) {
      return role == GlassRole.controls
          ? _LiquidGlass(
              radius: radius,
              padding: padding,
              tint: tint,
              child: child,
            )
          : _SolidCard(
              radius: radius,
              padding: padding,
              tint: tint,
              child: child,
            );
    }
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

/// iPhone content: a solid card with the glass hairline.
class _SolidCard extends StatelessWidget {
  const new({
    required this.radius,
    required this.padding,
    required this.tint,
    required this.child,
  });

  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    // A caller's tint keeps its hue but loses its see-through.
    final fill = tint?.withValues(alpha: 1) ?? tokens.surfaceCard;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: tokens.ink.withValues(alpha: 0.06)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Saturation boost for what shows through the glass, about 1.4 times.
const List<double> _saturate = [
  1.315, -0.286, -0.029, 0, 0, //
  -0.085, 1.114, -0.029, 0, 0, //
  -0.085, -0.286, 1.371, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// iPhone controls: an imitation of Apple's Liquid Glass (regular variant),
/// following the Flutter recipe in the apple-design skill's Liquid Glass
/// guide.
class _LiquidGlass extends StatelessWidget {
  const new({
    required this.radius,
    required this.padding,
    required this.tint,
    required this.child,
  });

  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final shape = BorderRadius.circular(radius);
    if (MediaQuery.highContrastOf(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tint?.withValues(alpha: 1) ?? tokens.surfaceCard,
          borderRadius: shape,
          border: Border.all(color: tokens.ink.withValues(alpha: 0.5)),
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    final base =
        tint ??
        (tokens.isDark
            ? const Color(0xFF101614).withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.62));
    // Lighter than the caller's tint, so the content shows through.
    final fill = base.withValues(alpha: base.a > 0.62 ? 0.62 : base.a);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: tokens.isDark ? 0.35 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.compose(
            outer: const ColorFilter.matrix(_saturate),
            inner: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          ),
          child: CustomPaint(
            foregroundPainter: _GlassRim(radius: radius, dark: tokens.isDark),
            child: DecoratedBox(
              decoration: BoxDecoration(color: fill, borderRadius: shape),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bright hairline around Liquid Glass: strongest at the top-left, where
/// light catches the edge, fading towards the bottom-right.
class _GlassRim extends CustomPainter {
  const new({required this.radius, required this.dark});

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.45 : 0.95),
          Colors.white.withValues(alpha: dark ? 0.08 : 0.25),
          Colors.white.withValues(alpha: dark ? 0.2 : 0.6),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_GlassRim old) => old.radius != radius || old.dark != dark;
}

/// Presses a glass control down slightly while it's touched, as iPhone
/// controls do. Does nothing on Android or with Reduce Motion on.
class GlassPressable extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  State<GlassPressable> createState() => _GlassPressableState();
}

class _GlassPressableState extends State<GlassPressable> {
  bool _down = false;

  void _set(bool down) {
    if (down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!isApple(context) || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.94 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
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
        child: GlassPressable(
          child: GlassSurface(
            role: GlassRole.controls,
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
      ),
    );
  }
}
