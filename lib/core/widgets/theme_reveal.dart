import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Circular theme reveal: the new theme grows out of a point as a circle,
/// over a snapshot of the old one.
///
/// Wrap the app's content (e.g. in `MaterialApp.builder`) and call
/// [ThemeRevealState.reveal] with the change to make.
class ThemeReveal extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  static const duration = Duration(milliseconds: 600);

  static ThemeRevealState of(BuildContext context) {
    final state = context.findAncestorStateOfType<ThemeRevealState>();
    assert(state != null, 'No ThemeReveal above this context');
    return state!;
  }

  @override
  State<ThemeReveal> createState() => ThemeRevealState();
}

class ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundary = GlobalKey();
  late final _controller = AnimationController(
    vsync: this,
    duration: ThemeReveal.duration,
  );
  late final _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubic,
  );
  ui.Image? _snapshot;
  Offset _center = Offset.zero;

  /// Whether a reveal is playing.
  bool get isRevealing => _snapshot != null;

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  /// Runs [change] (which switches the theme) and reveals the result as a
  /// circle growing from [center], in global coordinates.
  ///
  /// With reduced motion, or while a reveal is already playing, the change
  /// happens at once.
  Future<void> reveal({
    required Offset center,
    required VoidCallback change,
  }) async {
    final boundary =
        _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (MediaQuery.disableAnimationsOf(context) ||
        isRevealing ||
        boundary == null ||
        !boundary.hasSize) {
      change();
      return;
    }
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // On the web the sync snapshot is drawn lazily, after the theme has
    // already changed, so wait for a real one there.
    final image = kIsWeb
        ? await boundary.toImage(pixelRatio: pixelRatio)
        : boundary.toImageSync(pixelRatio: pixelRatio);
    if (!mounted) {
      image.dispose();
      change();
      return;
    }
    setState(() {
      _snapshot = image;
      _center = center;
    });
    change();
    try {
      await _controller.forward(from: 0).orCancel;
    } on TickerCanceled {
      // Disposed mid-reveal.
    }
    if (!mounted) return;
    setState(() => _snapshot = null);
    image.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        RepaintBoundary(key: _boundary, child: widget.child),
        if (snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _RevealPainter(
                  image: snapshot,
                  center: _center,
                  progress: _progress,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Paints the old frame with a growing circular hole showing the new one.
class _RevealPainter extends CustomPainter {
  new({required this.image, required this.center, required this.progress})
    : super(repaint: progress);

  final ui.Image image;
  final Offset center;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    // Far enough to cover the farthest corner.
    final maxRadius = [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomLeft,
      bounds.bottomRight,
    ].map((c) => (c - center).distance).reduce(math.max);

    canvas.saveLayer(bounds, Paint());
    paintImage(canvas: canvas, rect: bounds, image: image, fit: BoxFit.fill);
    canvas
      ..drawCircle(
        center,
        maxRadius * progress.value,
        Paint()..blendMode = BlendMode.clear,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.image != image || old.center != center;
}
