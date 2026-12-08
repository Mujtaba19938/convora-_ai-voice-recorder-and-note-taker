import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// "Convora" wordmark: a small waveform glyph with a spark, plus italic name.
class ConvoraLogo extends StatelessWidget {
  const new({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppTokens.of(context).ink;
    return Semantics(
      label: 'Convora',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(size: const Size(20, 18), painter: _GlyphPainter(c)),
          const SizedBox(width: 6),
          Text(
            'Convora',
            style: TextStyle(
              color: c,
              fontSize: 17,
              fontWeight: FontWeight.w500,
              fontStyle: FontStyle.italic,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  new(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    const heights = [0.35, 0.75, 1.0, 0.55];
    final cy = size.height * 0.6;
    for (var i = 0; i < heights.length; i++) {
      final x = 1.5 + i * 3.6;
      final h = heights[i] * size.height * 0.75 / 2;
      canvas.drawLine(Offset(x, cy - h), Offset(x, cy + h), p);
    }
    // Spark (four-point star) at top right.
    final c = Offset(size.width - 3.5, 3.5);
    const r = 3.5;
    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(star, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.color != color;
}
