// A Flutter port of the phone look of "Voice" from Libraries.dev, from its
// SwiftUI version (VoiceGlowKit): https://libraries.dev/voice
// Copyright (c) 2026 Jakub Antalik, MIT License. The licence text is
// in assets/licenses/VoiceGlow.txt. The names and numbers are the
// original's, so the iPhone app, which uses the package itself, looks alike.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A colourful glow along the bottom edge that rises with a voice.
///
/// Fills its parent and ignores touches: put it behind the content. It's
/// made for a dark or strongly coloured background.
class VoiceGlow extends StatefulWidget {
  const new({required this.level, this.active = true, super.key});

  /// How loud it is now, 0 to 1. Read on every frame, so it can change many
  /// times a second without rebuilding anything.
  final double Function() level;

  /// Fades the glow in and out. Nothing runs while it's out.
  final bool active;

  @override
  State<VoiceGlow> createState() => _VoiceGlowState();
}

class _VoiceGlowState extends State<VoiceGlow>
    with SingleTickerProviderStateMixin {
  /// The glow moves slowly; drawing it more often would only cost battery
  /// in a long recording.
  static const Duration _frame = Duration(milliseconds: 32);

  final _engine = VoiceGlowEngine();
  final ValueNotifier<int> _repaint = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _run();
  }

  @override
  void didUpdateWidget(VoiceGlow old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    if (_ticker.isActive || !(widget.active || _engine.isVisible)) return;
    _last = Duration.zero;
    _ticker.start().ignore();
  }

  void _tick(Duration now) {
    // Half a frame early is close enough on any screen.
    if (_last != Duration.zero && now - _last < _frame * 0.75) return;
    final dt = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    _engine.step(
      dt,
      level: widget.level(),
      active: widget.active,
      reduceMotion: _reduceMotion,
    );
    _repaint.value++;
    if (!widget.active && !_engine.isVisible) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _GlowPainter(_engine, _repaint),
        size: Size.infinite,
      ),
    ),
  );
}

/// One of the seven patches of colour: where it rests, its size, and how
/// it ripples.
typedef _Lobe = ({double x, double w, double h, int band});

const List<_Lobe> _lobes = [
  (x: 0, w: 74, h: 46, band: 0),
  (x: -36, w: 54, h: 40, band: 1),
  (x: 36, w: 54, h: 40, band: 1),
  (x: -72, w: 48, h: 32, band: 2),
  (x: 72, w: 48, h: 32, band: 2),
  (x: -108, w: 42, h: 26, band: 1),
  (x: 108, w: 42, h: 26, band: 1),
];

/// The "colorful" palette for dark backgrounds.
const _palette = [
  Color.fromRGBO(255, 70, 120, 1),
  Color.fromRGBO(60, 190, 255, 1),
  Color.fromRGBO(175, 70, 255, 1),
  Color.fromRGBO(60, 220, 130, 1),
  Color.fromRGBO(255, 150, 40, 1),
  Color.fromRGBO(90, 100, 255, 1),
  Color.fromRGBO(40, 200, 190, 1),
];

/// The original's `mobile` type on a dark theme.
abstract final class _G {
  static const double scale = 1.25;
  static const double reach = 3;
  static const double spread = 0.45;
  static const double idle = 0.18;
  static const double flow = 60 * scale;
  static const double bend = 70 * scale;
  static const double glowWidth = 1.15 * scale;
  static const double glowHeight = 2.1 * scale;
  static const double lobeSpacing = 1.35 * scale;
  static const double rangeWidth = 1.25 * scale;
  static const double rangeHeight = 1.2 * scale;
  static const double fade = 0.77;
  static const double bloomFade = 0.79;
  static const double blur = 10 * scale;
  static const double cornerFade = 28 * scale;

  static const double strokeOpacity = 1.16;
  static const double innerOpacity = 0.47;
  static const double bloomOpacity = 0.89;
  static const double brightness = 1.2;
  static const double saturation = 1.5;
  static const double hueRange = 24;
  static const double hueSeconds = 12;

  static const double bandStrength = 1.8;
  static const double bandWidth = 2.4 * scale;
  static const double bandPosition = 0.35;
  static const double bandCurve = 1.55;
  static const double bandSpread = 0.9;
  static const double bandSkew = 0.12;
  static const double bandOffset = -50 * scale;
  static const double bandTail = 0.62;
  static const double bandTailPosition = 0.42;
  static const double bandTailCurve = 2.7;
  static const double bandTailOverflow = 22 * scale;
  static const double bandSplit = 0.89;

  /// How far a lobe travels before it comes back on the other side.
  static const double span = 36.0 * 7 * lobeSpacing;
}

/// Turns how loud it is into the glow's shape and colours, frame by frame.
@visibleForTesting
class VoiceGlowEngine {
  static const _threshold = 0.015;
  static const _attack = 0.325;
  static const _release = 0.86;
  static const _breathe = 5.2;

  double level = 0;
  double _presence = 0;
  double _t = 0;
  double _phase = 0;
  final List<double> _bands = List.filled(3, 0);

  double glow = 0;
  double h = 0.5;
  double w = 0.85;
  double lift = 0;
  final List<double> lobeX = List.filled(7, 0);
  final List<double> lobeL = List.filled(7, 0);
  List<double> _matrix = _colorMatrix(0);

  /// The whole effect, 0 (gone) to 1, eased.
  double get presence => _presence * _presence * (3 - 2 * _presence);
  bool get isVisible => _presence > 0.002;

  void step(
    double seconds, {
    required double level,
    required bool active,
    bool reduceMotion = false,
  }) {
    final dt = seconds.clamp(0.0, 0.05);
    _t += dt;
    _presence = (_presence + (active ? dt / 0.6 : -dt / 0.5)).clamp(0.0, 1.0);

    final raw = level.isFinite ? level.clamp(0.0, 1.0) : 0.0;
    this.level = _follow(this.level, _shape(raw, _threshold), dt, _release);
    // There's one level, not a spectrum: the three bands wobble out of step
    // so that the colours still ripple.
    final rawBands = [
      raw,
      raw * (0.72 + 0.28 * math.sin(_t * 9.1)),
      raw * (0.6 + 0.4 * math.sin(_t * 13.7 + 2)),
    ];
    for (var b = 0; b < 3; b++) {
      _bands[b] = _follow(
        _bands[b],
        _shape(rawBands[b], _threshold * 0.6),
        dt,
        _release * 1.15,
      );
    }

    // It breathes a little while nobody talks.
    final breath = reduceMotion
        ? 0.5
        : 0.5 + 0.5 * math.sin(2 * math.pi * _t / _breathe);
    final eff = this.level + (1 - this.level) * _G.idle * breath;
    glow = 0.15 + 0.85 * eff;
    h = 0.5 + _G.reach * eff;
    w = 0.85 + _G.spread * eff;
    lift = _G.bend * eff;

    // The colours slide sideways as the voice comes in.
    if (!reduceMotion) _phase = (_phase + _G.flow * eff * dt) % _G.span;
    for (final (i, lobe) in _lobes.indexed) {
      const half = _G.span / 2;
      final x = (lobe.x * _G.lobeSpacing + _phase + half) % _G.span - half;
      // Gone where it changes sides, so it never jumps.
      final edge = x / (half + 4);
      lobeX[i] = x;
      lobeL[i] = (0.6 + 0.7 * _bands[lobe.band]) * math.max(0, 1 - edge * edge);
    }

    final drift = (1 - math.cos(2 * math.pi * _t / _G.hueSeconds)) / 2;
    _matrix = _colorMatrix(
      reduceMotion ? 0 : -_G.hueRange + 2 * _G.hueRange * drift,
    );
  }

  /// [c] after the drift in hue, brightness and saturation.
  Color color(Color c) {
    final m = _matrix;
    double row(int i) =>
        (m[i] * c.r + m[i + 1] * c.g + m[i + 2] * c.b).clamp(0.0, 1.0);
    return Color.from(alpha: 1, red: row(0), green: row(3), blue: row(6));
  }

  /// A noise gate, then rounded off so that a shout doesn't clip.
  static double _shape(double raw, double threshold) {
    if (raw <= threshold) return 0;
    final t = (raw - threshold) / (1 - threshold);
    return ((1 - math.exp(-3 * t)) / (1 - math.exp(-3))).clamp(0.0, 1.0);
  }

  /// Fast up, slow down.
  static double _follow(double was, double to, double dt, double release) =>
      was + (to - was) * (1 - math.exp(-dt / (to > was ? _attack : release)));

  /// CSS's hue-rotate, brightness and saturate as one 3×3 matrix.
  static List<double> _colorMatrix(double degrees) {
    final c = math.cos(degrees * math.pi / 180);
    final s = math.sin(degrees * math.pi / 180);
    final hue = [
      0.213 + c * 0.787 - s * 0.213,
      0.715 - c * 0.715 - s * 0.715,
      0.072 - c * 0.072 + s * 0.928,
      0.213 - c * 0.213 + s * 0.143,
      0.715 + c * 0.285 + s * 0.140,
      0.072 - c * 0.072 - s * 0.283,
      0.213 - c * 0.213 - s * 0.787,
      0.715 - c * 0.715 + s * 0.715,
      0.072 + c * 0.928 + s * 0.072,
    ];
    const k = _G.saturation;
    const sat = [
      0.213 + 0.787 * k, 0.715 - 0.715 * k, 0.072 - 0.072 * k, //
      0.213 - 0.213 * k, 0.715 + 0.285 * k, 0.072 - 0.072 * k,
      0.213 - 0.213 * k, 0.715 - 0.715 * k, 0.072 + 0.928 * k,
    ];
    return [
      for (var r = 0; r < 3; r++)
        for (var col = 0; col < 3; col++)
          _G.brightness *
              (sat[r * 3] * hue[col] +
                  sat[r * 3 + 1] * hue[3 + col] +
                  sat[r * 3 + 2] * hue[6 + col]),
    ];
  }
}

class _GlowPainter extends CustomPainter {
  new(this.e, Listenable repaint) : super(repaint: repaint);

  final VoiceGlowEngine e;

  @override
  bool shouldRepaint(_GlowPainter old) => old.e != e;

  @override
  void paint(Canvas canvas, Size size) {
    if (!e.isVisible || size.isEmpty) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final base = e.presence * e.glow;

    // The light inside, near the edges.
    _layer(canvas, size, base * _G.innerOpacity, () {
      _paintLobes(canvas, size, 0.46, 0.9, 0.9, _G.fade);
      _edges(canvas, size);
      _mask(
        canvas,
        size,
        170,
        64,
        const [1, 0.5, 0.3, 0],
        const [0, 0.45, 0.85, 1],
      );
    });

    // A bright line on the edge itself.
    _layer(canvas, size, base * _G.strokeOpacity, () {
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(0, size.height - 1, size.width, 1));
      _paintLobes(canvas, size, 1, 1, 1, _G.fade, y: 2);
      final white = e.color(const Color(0xFFFFFFFF));
      _ellipse(
        canvas,
        Offset(size.width / 2, size.height + 2),
        30 * _G.scale * e.w,
        30 * _G.scale * e.h,
        [
          white.withValues(alpha: 0.45),
          white.withValues(alpha: 0.14),
          white.withValues(alpha: 0),
        ],
        const [0, 0.3, 0.65],
      );
      canvas.restore();
      _mask(canvas, size, 170, 64, const [1, 0.5, 0], const [0, 0.45, 1]);
    });

    // The bloom, which is most of what you see.
    _layer(canvas, size, base * _G.bloomOpacity, () {
      canvas.saveLayer(
        null,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: _G.blur,
            sigmaY: _G.blur,
            tileMode: TileMode.decal,
          ),
      );
      _paintLobes(canvas, size, 0.9, 1.15, 1.5, _G.bloomFade);
      canvas.restore();
      _mask(canvas, size, 200, 130, const [1, 0.5, 0], const [0, 0.35, 1]);
    });

    _band(canvas, size);
    canvas.restore();
  }

  void _layer(Canvas canvas, Size size, double opacity, VoidCallback draw) {
    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..color = Color.from(
          alpha: opacity.clamp(0.0, 1.0),
          red: 0,
          green: 0,
          blue: 0,
        ),
    );
    draw();
    canvas.restore();
  }

  void _paintLobes(
    Canvas canvas,
    Size size,
    double alpha,
    double sw,
    double sh,
    double fade, {
    double y = 0,
  }) {
    // The first one is on top.
    for (var i = _lobes.length - 1; i >= 0; i--) {
      final c = e.color(_palette[i]);
      _ellipse(
        canvas,
        Offset(size.width / 2 + e.lobeX[i] * e.w, size.height + y),
        _lobes[i].w * _G.glowWidth * sw * e.w,
        _lobes[i].h * _G.glowHeight * sh * e.h * e.lobeL[i],
        [c.withValues(alpha: alpha), c.withValues(alpha: 0)],
        [0, fade],
      );
    }
  }

  void _ellipse(
    Canvas canvas,
    Offset centre,
    double rx,
    double ry,
    List<Color> colors,
    List<double> stops,
  ) {
    if (rx < 0.5 || ry < 0.5) return;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(1, ry / rx)
      ..drawCircle(
        Offset.zero,
        rx,
        Paint()..shader = ui.Gradient.radial(Offset.zero, rx, colors, stops),
      )
      ..restore();
  }

  /// Cuts what was drawn to the ellipse the glow rises in.
  void _mask(
    Canvas canvas,
    Size size,
    double w,
    double h,
    List<double> alphas,
    List<double> stops,
  ) {
    final rx = w * _G.rangeWidth * e.w;
    final ry = h * _G.rangeHeight * e.h + e.lift;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(
          Offset.zero,
          rx,
          [for (final a in alphas) Color.fromRGBO(0, 0, 0, a)],
          stops,
          TileMode.clamp,
          (Matrix4.translationValues(
            size.width / 2,
            size.height,
            0,
          )..scaleByDouble(1, ry / rx, 1, 1)).storage,
        ),
    );
  }

  /// Keeps only what's near the left, right and bottom edges.
  void _edges(Canvas canvas, Size size) {
    const ink = Color(0xFF000000);
    const none = Color(0x00000000);
    final all = Offset.zero & size;
    void edge(Offset from, Offset to) => canvas.drawRect(
      all,
      Paint()..shader = ui.Gradient.linear(from, to, const [ink, none]),
    );
    canvas.saveLayer(all, Paint()..blendMode = BlendMode.dstIn);
    edge(Offset.zero, const Offset(_G.cornerFade, 0));
    edge(Offset(size.width, 0), Offset(size.width - _G.cornerFade, 0));
    edge(Offset(0, size.height), Offset(0, size.height - _G.cornerFade));
    canvas.restore();
  }

  /// The line of light over the glow, red above and blue below, that splits
  /// further as the voice gets louder.
  void _band(Canvas canvas, Size size) {
    final alpha = math.min(1, 0.6 * _G.bandStrength * e.lift / _G.bend);
    if (alpha < 0.005) return;
    final points = _bandPoints(size);
    final x0 = points.first.dx;
    final x1 = points.last.dx;
    const bw = _G.bandWidth;
    final split = _G.bandSplit * (0.35 + 0.65 * e.level);
    final dy = (4 + 12 * split) * _G.scale;
    final dx = 4 * split * _G.scale;
    final base = 0.42 * alpha;
    final thickness = 14 * bw * (1 + 0.35 * e.level);
    const blur = 3.5 * bw / 2;
    final path = Path()..addPolygon(points, false);

    void stroke(Color c, double a, double width) {
      final on = e.color(c).withValues(alpha: a);
      final off = on.withValues(alpha: 0);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..shader = ui.Gradient.linear(
            Offset(x0, 0),
            Offset(x1, 0),
            [off, on, on, off],
            const [0, 0.015, 0.985, 1],
          ),
      );
    }

    void blurred(double sigma, VoidCallback draw) {
      canvas.saveLayer(
        null,
        Paint()
          ..color = Color.from(alpha: e.presence, red: 0, green: 0, blue: 0)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.decal,
          ),
      );
      draw();
      canvas.restore();
    }

    const white = Color(0xFFFFFFFF);
    blurred(blur * 3, () => stroke(white, base * 0.3, thickness * 2.2));
    final ridges = [
      (const Color.fromRGBO(255, 70, 80, 1), 1.0, dx, -dy),
      (const Color.fromRGBO(90, 255, 150, 1), 0.55, dx * 0.35, -dy * 0.35),
      (const Color.fromRGBO(80, 140, 255, 1), 1.0, -dx, dy),
      (white, 0.9, 0.0, 0.0),
    ];
    blurred(blur, () {
      for (final (color, a, ox, oy) in ridges) {
        canvas
          ..save()
          ..translate(ox, oy);
        for (final (wide, strong) in const [
          (1.0, 0.16),
          (0.72, 0.2),
          (0.46, 0.26),
          (0.22, 0.34),
        ]) {
          stroke(color, base * a * strong, thickness * wide);
        }
        canvas.restore();
      }
    });
  }

  List<Offset> _bandPoints(Size size) {
    const samples = 56;
    const over = _G.bandTailOverflow;
    final centre = size.width / 2;
    final half = 170 * _G.rangeWidth * e.w;
    final apex = math.min(
      size.height * 0.82,
      (64 * _G.rangeHeight * e.h + e.lift) * _G.bandPosition,
    );
    return [
      for (var i = 0; i <= samples; i++)
        () {
          final x = -over + (size.width + 2 * over) * i / samples;
          final y =
              _bell(((x - centre) / half).clamp(-1.0, 1.0)) +
              _tail((x - centre).abs(), centre + over);
          return Offset(x, size.height - _G.bandOffset - apex * y);
        }(),
    ];
  }

  /// 1 in the middle, 0 at both ends.
  static double _bell(double t) {
    const p = _G.bandCurve;
    final s = _G.bandSpread * (t < 0 ? 1 - _G.bandSkew : 1 + _G.bandSkew);
    final v = math.exp(-math.pow(t.abs() / s, p));
    final end = math.exp(-math.pow(1 / s, p));
    return math.max(0, (v - end) / (1 - end));
  }

  /// The ends rise again toward the corners.
  static double _tail(double distance, double edge) {
    final start = edge * _G.bandTailPosition;
    if (distance <= start) return 0;
    final u = math.min(1, (distance - start) / (edge - start));
    return _G.bandTail * math.pow(u, _G.bandTailCurve);
  }
}
