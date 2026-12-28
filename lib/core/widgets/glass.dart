import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// What a [GlassSurface] is part of.
enum GlassRole {
  /// A card, list group or panel that scrolls with the content.
  content,

  /// A bar that floats above the content: the tab pill, the chat box.
  controls,
}

/// Convora's surface for cards, bars and floating panels: a tinted fill
/// with a hairline border.
///
/// It never blurs what's behind it. A blur is redone on every frame that
/// something moves under it, which made scrolling and animations slow, so
/// a bar that floats over content needs a [tint] solid enough to read on.
/// With Increase Contrast on, controls turn opaque.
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
    final fill = tint ?? tokens.surfaceGlass;
    final opaque =
        role == GlassRole.controls && MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: opaque ? fill.withValues(alpha: 1) : fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: opaque
              ? tokens.ink.withValues(alpha: 0.5)
              : tokens.glassBorder,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Presses a control down slightly while it's touched, as iPhone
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
