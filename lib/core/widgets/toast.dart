import 'dart:async';
import 'dart:math' as math;

import 'package:convora/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// What a pop-up says about what happened; it picks the badge.
enum ToastKind { success, info, error }

/// Why a pop-up went away.
enum ToastClosedReason {
  /// Its time ran out.
  timeout,

  /// Its action button was pressed.
  action,

  /// It was tapped or swiped away, or [ToasterState.hide] was called.
  dismissed,

  /// Another pop-up took its place.
  replaced,
}

/// Holds the app's pop-up notifications: one card at a time that drops in
/// from the top, over whatever screen is showing.
class Toaster extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  /// The toaster above [context]; there is one around the whole app.
  static ToasterState of(BuildContext context) {
    final state = maybeOf(context);
    assert(state != null, 'No Toaster above this context');
    return state!;
  }

  static ToasterState? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_ToasterScope>()?.state;

  @override
  State<Toaster> createState() => ToasterState();
}

class _Entry {
  new({
    required this.id,
    required this.message,
    required this.kind,
    this.actionLabel,
    this.onAction,
  });

  final int id;
  final String message;
  final ToastKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;
  final closed = Completer<ToastClosedReason>();
}

class ToasterState extends State<Toaster> {
  _Entry? _current;
  Timer? _timer;
  int _serial = 0;

  /// Shows [message], replacing any pop-up already up. The future says how
  /// it went away: [ToastClosedReason.action] when the action was pressed.
  Future<ToastClosedReason> show(
    String message, {
    ToastKind kind = ToastKind.success,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    _close(ToastClosedReason.replaced);
    final entry = _Entry(
      id: _serial++,
      message: message,
      kind: kind,
      actionLabel: actionLabel,
      onAction: onAction,
    );
    setState(() => _current = entry);
    _timer = Timer(
      duration ??
          (actionLabel == null
              ? const Duration(seconds: 3)
              : const Duration(seconds: 5)),
      () => _close(ToastClosedReason.timeout),
    );
    if (kind == ToastKind.success) {
      unawaited(HapticFeedback.lightImpact());
    }
    return entry.closed.future;
  }

  /// Takes the current pop-up away, if there is one.
  void hide() => _close(ToastClosedReason.dismissed);

  void _close(ToastClosedReason reason) {
    final entry = _current;
    if (entry == null) return;
    _timer?.cancel();
    _timer = null;
    _current = null;
    entry.closed.complete(reason);
    if (mounted) setState(() {});
  }

  void _act(_Entry entry) {
    if (_current != entry) return;
    entry.onAction?.call();
    _close(ToastClosedReason.action);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final entry = _current;
    return _ToasterScope(
      state: this,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              minimum: const EdgeInsets.fromLTRB(
                Space.md,
                Space.sm,
                Space.md,
                0,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: AnimatedSwitcher(
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 320),
                    reverseDuration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, -0.6),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: entry == null
                        ? const SizedBox.shrink()
                        : _ToastCard(
                            key: ValueKey(entry.id),
                            message: entry.message,
                            kind: entry.kind,
                            actionLabel: entry.actionLabel,
                            onAction: () => _act(entry),
                            onDismiss: () {
                              if (_current == entry) hide();
                            },
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToasterScope extends InheritedWidget {
  const new({required this.state, required super.child});

  final ToasterState state;

  @override
  bool updateShouldNotify(_ToasterScope oldWidget) => false;
}

/// The card itself: badge, message and an optional action. Tap it or
/// flick it up to send it away.
class _ToastCard extends StatefulWidget {
  const new({
    required this.message,
    required this.kind,
    required this.onAction,
    required this.onDismiss,
    this.actionLabel,
    super.key,
  });

  final String message;
  final ToastKind kind;
  final String? actionLabel;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> {
  double _drag = 0;

  void _onDragEnd(DragEndDetails details) {
    final flung = (details.primaryVelocity ?? 0) < -250;
    if (flung || _drag < -24) {
      widget.onDismiss();
    } else {
      setState(() => _drag = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final label = widget.actionLabel;
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        container: true,
        liveRegion: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          onVerticalDragUpdate: (d) =>
              setState(() => _drag = math.min(0, _drag + d.delta.dy)),
          onVerticalDragEnd: _onDragEnd,
          child: Transform.translate(
            offset: Offset(0, _drag),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surfaceCard,
                borderRadius: BorderRadius.circular(Radii.lg),
                border: Border.all(color: tokens.cardBorder),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: tokens.isDark ? 0.45 : 0.14,
                    ),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  Space.md,
                  Space.md,
                  label == null ? Space.lg : Space.xs,
                  Space.md,
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(child: ToastBadge(kind: widget.kind)),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(
                        widget.message,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyLarge?.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (label != null) ...[
                      const SizedBox(width: Space.xs),
                      TextButton(
                        onPressed: widget.onAction,
                        child: Text(label),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The round badge at the start of a pop-up. For [ToastKind.success] it
/// pops in and then draws a tick.
@visibleForTesting
class ToastBadge extends StatefulWidget {
  const new({required this.kind, super.key});

  final ToastKind kind;

  @override
  State<ToastBadge> createState() => _ToastBadgeState();
}

class _ToastBadgeState extends State<ToastBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final Animation<double> _pop = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.55, curve: Curves.easeOutBack),
  );
  late final Animation<double> _draw = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.4, 1, curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = AppTokens.of(context);
    final (fill, ink) = switch (widget.kind) {
      ToastKind.error => (tokens.recordDot, Colors.white),
      _ => (scheme.primary, scheme.onPrimary),
    };
    return ScaleTransition(
      scale: _pop,
      child: SizedBox.square(
        dimension: 32,
        child: DecoratedBox(
          decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
          child: switch (widget.kind) {
            ToastKind.success => AnimatedBuilder(
              animation: _draw,
              builder: (_, _) => CustomPaint(
                painter: TickPainter(progress: _draw.value, color: ink),
              ),
            ),
            ToastKind.error => Icon(
              Icons.priority_high_rounded,
              size: 20,
              color: ink,
            ),
            ToastKind.info => Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: ink,
            ),
          },
        ),
      ),
    );
  }
}

/// A tick drawn up to [progress] (0 to 1) of its length.
@visibleForTesting
class TickPainter extends CustomPainter {
  const new({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final tick = Path()
      ..moveTo(size.width * 0.29, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.72, size.height * 0.36);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metrics = tick.computeMetrics().toList();
    final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
    var left = total * progress.clamp(0, 1);
    final drawn = Path();
    for (final metric in metrics) {
      if (left <= 0) break;
      drawn.addPath(
        metric.extractPath(0, math.min(left, metric.length)),
        Offset.zero,
      );
      left -= metric.length;
    }
    canvas.drawPath(drawn, paint);
  }

  @override
  bool shouldRepaint(TickPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
