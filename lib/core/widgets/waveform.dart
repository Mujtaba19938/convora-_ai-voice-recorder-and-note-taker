import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A static, decorative bar waveform that fades towards [fadeTowards].
///
/// Used on the home screen either side of the mic button and in the
/// save-sheet mini player.
class StaticWaveform extends StatelessWidget {
  const new({
    required this.color,
    super.key,
    this.bars = 22,
    this.seed = 7,
    this.fadeTowards,
    this.barWidth = 2,
    this.height = 64,
  });

  final Color color;
  final int bars;
  final int seed;

  /// Which edge fades out; null means no fade.
  final AxisDirection? fadeTowards;
  final double barWidth;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _StaticWavePainter(
            levels: _levels(bars, seed),
            color: color,
            fade: fadeTowards,
            barWidth: barWidth,
          ),
        ),
      ),
    );
  }

  static List<double> _levels(int n, int seed) {
    final rnd = math.Random(seed);
    return List.generate(n, (i) {
      final envelope = 0.45 + 0.55 * math.sin(math.pi * (i + 0.5) / n);
      return (0.25 + rnd.nextDouble() * 0.75) * envelope;
    });
  }
}

class _StaticWavePainter extends CustomPainter {
  new({
    required this.levels,
    required this.color,
    required this.fade,
    required this.barWidth,
  });

  final List<double> levels;
  final Color color;
  final AxisDirection? fade;
  final double barWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    final step = size.width / levels.length;
    final cy = size.height / 2;
    final paint = Paint()
      ..strokeWidth = barWidth
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < levels.length; i++) {
      final t = i / (levels.length - 1);
      final alpha = switch (fade) {
        AxisDirection.left => 0.15 + 0.85 * t,
        AxisDirection.right => 1 - 0.85 * t,
        _ => 1.0,
      };
      paint.color = color.withValues(alpha: color.a * alpha);
      final x = step * (i + 0.5);
      final h = math.max(2, levels[i] * size.height) / 2;
      canvas.drawLine(Offset(x, cy - h), Offset(x, cy + h), paint);
    }
  }

  @override
  bool shouldRepaint(_StaticWavePainter old) =>
      old.color != color || old.fade != fade || old.levels != levels;
}

/// Live, scrolling waveform for the recording screen.
///
/// Recent [levels] are drawn left of a playhead as solid bars; a soft band
/// highlights the newest audio and the area right of the playhead shows a
/// faint "upcoming" track.
class LiveWaveform extends StatelessWidget {
  const new({
    required this.levels,
    super.key,
    this.color = Colors.white,
    this.height = 96,
    this.playhead = 0.58,
  });

  final List<double> levels;
  final Color color;
  final double height;

  /// Horizontal position of the playhead as a fraction of the width.
  final double playhead;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _LiveWavePainter(
              levels: levels,
              color: color,
              playhead: playhead,
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveWavePainter extends CustomPainter {
  new({required this.levels, required this.color, required this.playhead});

  static const double _step = 5;
  static const double _bar = 2;

  final List<double> levels;
  final Color color;
  final double playhead;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final headX = size.width * playhead;

    // Highlight band over the newest audio, tapering into the playhead.
    final bandW = size.width * 0.22;
    final band = Path()
      ..moveTo(headX - bandW, cy - size.height * 0.22)
      ..lineTo(headX, cy - size.height * 0.5)
      ..lineTo(headX, cy + size.height * 0.5)
      ..lineTo(headX - bandW, cy + size.height * 0.22)
      ..close();
    canvas.drawPath(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [color.withValues(alpha: 0), color.withValues(alpha: 0.22)],
        ).createShader(Rect.fromLTWH(headX - bandW, 0, bandW, size.height)),
    );

    // Past audio: newest bar sits at the playhead, older bars scroll left.
    final paint = Paint()
      ..strokeWidth = _bar
      ..strokeCap = StrokeCap.round;
    final visible = (headX / _step).floor();
    final start = math.max(0, levels.length - visible);
    for (var i = start; i < levels.length; i++) {
      final age = levels.length - 1 - i;
      final x = headX - 4 - age * _step;
      final t = x / headX; // 0 at left edge, 1 at playhead
      paint.color = color.withValues(alpha: 0.35 + 0.65 * t.clamp(0.0, 1.0));
      final h = math.max(3, levels[i] * size.height * 0.9) / 2;
      canvas.drawLine(Offset(x, cy - h), Offset(x, cy + h), paint);
    }

    // Upcoming: faint short ticks.
    paint
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 1.2;
    for (var x = headX + _step; x < size.width; x += _step * 0.8) {
      canvas.drawLine(Offset(x, cy - 6), Offset(x, cy + 6), paint);
    }

    // Playhead.
    canvas.drawLine(
      Offset(headX, 0),
      Offset(headX, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_LiveWavePainter old) =>
      !identical(old.levels, levels) || old.color != color;
}
