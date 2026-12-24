import 'dart:math' as math;

import 'package:convora/core/widgets/voice_glow.dart';
import 'package:flutter/widgets.dart';

/// The glow behind the chat during a voice message: it follows the voice,
/// then sways while the recordings are read, and lifts as each piece of the
/// answer arrives.
class AnswerGlow extends StatefulWidget {
  const new({
    required this.active,
    required this.progress,
    this.voice,
    super.key,
  });

  /// Whether a voice message is being spoken or answered.
  final bool active;

  /// How loud the voice is, 0 to 1, while it's being listened to.
  final double Function()? voice;

  /// How much of the answer is here; each increase lifts the glow.
  final int progress;

  /// How long the glow takes to go once the answer is complete.
  static const fadeOut = Duration(milliseconds: 550);

  @override
  State<AnswerGlow> createState() => _AnswerGlowState();
}

class _AnswerGlowState extends State<AnswerGlow> {
  final _clock = Stopwatch()..start();
  double _arrivedAt = double.negativeInfinity;

  double get _now =>
      _clock.elapsedMicroseconds / Duration.microsecondsPerSecond;

  @override
  void didUpdateWidget(AnswerGlow old) {
    super.didUpdateWidget(old);
    if (widget.progress > old.progress) _arrivedAt = _now;
  }

  @override
  Widget build(BuildContext context) => VoiceGlow(
    level:
        widget.voice ?? () => answerLevel(_now, sinceText: _now - _arrivedAt),
    active: widget.active,
  );
}

/// The glow's height, 0 to 1, at [seconds], when text last arrived
/// [sinceText] seconds ago. The iPhone app's `AnswerPulse` does the same.
double answerLevel(double seconds, {required double sinceText}) {
  final sway =
      0.4 + 0.14 * math.sin(seconds * 1.9) + 0.06 * math.sin(seconds * 3.1);
  return sway + 0.4 * math.exp(-math.max(0, sinceText) / 0.6);
}
