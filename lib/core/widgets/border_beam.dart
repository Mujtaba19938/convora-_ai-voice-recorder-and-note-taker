import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:convora/core/widgets/voice_glow.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A light that runs around the edge of [child], in the voice glow's greens.
class BorderBeam extends StatefulWidget {
  const new({
    required this.active,
    required this.radius,
    required this.child,
    super.key,
  });

  /// Fades the light in and out. Nothing runs while it's out.
  final bool active;

  /// The corner radius of [child].
  final double radius;
  final Widget child;

  /// Once around the edge.
  static const lap = Duration(milliseconds: 2600);

  /// It stays at least this long, so that a quick answer doesn't make it
  /// flicker.
  static const shortest = Duration(milliseconds: 1200);

  @override
  State<BorderBeam> createState() => _BorderBeamState();
}

class _BorderBeamState extends State<BorderBeam>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<_Beam> _beam = ValueNotifier((at: 0, presence: 0));
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _shown = 0;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _run();
  }

  @override
  void didUpdateWidget(BorderBeam old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _shown = 0;
    _run();
  }

  void _run() {
    if (_ticker.isActive || !widget.active) return;
    _last = Duration.zero;
    _ticker.start().ignore();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    _shown += dt;
    final on =
        widget.active ||
        _shown <
            BorderBeam.shortest.inMicroseconds / Duration.microsecondsPerSecond;
    final was = _beam.value;
    final presence = (was.presence + (on ? dt / 0.25 : -dt / 0.5)).clamp(
      0.0,
      1.0,
    );
    const lap =
        Duration.microsecondsPerSecond / Duration.microsecondsPerMillisecond;
    _beam.value = (
      at: (was.at + dt * lap / BorderBeam.lap.inMilliseconds) % 1,
      presence: presence,
    );
    if (!on && presence == 0) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _beam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: _BeamPainter(
        _beam,
        radius: widget.radius,
        still: _reduceMotion,
      ),
      child: widget.child,
    ),
  );
}

/// Where the light's head is, 0 to 1 around the edge, and how much of it
/// shows.
typedef _Beam = ({double at, double presence});

class _BeamPainter extends CustomPainter {
  new(this.beam, {required this.radius, required this.still})
    : super(repaint: beam);

  final ValueNotifier<_Beam> beam;
  final double radius;

  /// The whole edge lit, without movement: for "Remove animations".
  final bool still;

  /// How much of the edge the light covers, and in how many steps it fades.
  static const _length = 0.42;
  static const _steps = 40;

  @override
  bool shouldRepaint(_BeamPainter old) =>
      old.beam != beam || old.radius != radius || old.still != still;

  @override
  void paint(Canvas canvas, Size size) {
    final (:at, :presence) = beam.value;
    if (presence == 0 || size.isEmpty) return;
    final box = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final edge = box.computeMetrics().first;
    // A soft halo, then the bright line, smoothed where its pieces meet.
    for (final (width, blur) in const [(20.0, 7.0), (4.0, 0.9)]) {
      canvas.saveLayer(
        (Offset.zero & size).inflate(36),
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      );
      _light(canvas, edge, at, presence, width);
      canvas.restore();
    }
  }

  void _light(
    Canvas canvas,
    ui.PathMetric edge,
    double at,
    double opacity,
    double width,
  ) {
    final all = still ? 1.0 : _length;
    final step = edge.length * all / _steps;
    for (var i = 0; i < _steps; i++) {
      // 0 at the tail, 1 at the head.
      final t = (i + 0.5) / _steps;
      final alpha = still ? 0.8 : math.pow(math.sin(math.pi * t * t), 1.2);
      final start = (at * edge.length + i * step) % edge.length;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        // Adds up where two pieces meet, so that nothing shows there.
        ..blendMode = BlendMode.plus
        ..color = _colour(t).withValues(alpha: opacity * alpha);
      canvas.drawPath(edge.extractPath(start, start + step), paint);
      // Round the end of the outline, onto its start.
      final over = start + step - edge.length;
      if (over > 0) canvas.drawPath(edge.extractPath(0, over), paint);
    }
  }

  /// The glow's bright greens, without its two greyer ones, in a row along
  /// the light.
  static final List<Color> _colours = [
    for (final i in const [1, 2, 1, 4, 1]) voiceGlowColors[i],
  ];

  static Color _colour(double t) {
    final x = t * (_colours.length - 1);
    final i = x.floor().clamp(0, _colours.length - 2);
    return Color.lerp(_colours[i], _colours[i + 1], x - i)!;
  }
}
