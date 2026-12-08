import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supplies normalised (0..1) microphone input levels while recording.
///
/// The UI prototype uses [FakeAudioLevelSource]; a real implementation can
/// wrap a recorder plugin and be swapped in via [audioLevelSourceProvider].
abstract interface class AudioLevelSource {
  /// Starts (or resumes) emitting levels.
  Stream<double> start();

  /// Stops emitting levels; [start] may be called again to resume.
  Future<void> stop();
}

/// Emits smoothed pseudo-random speech-like levels at ~30 Hz.
class FakeAudioLevelSource implements AudioLevelSource {
  new({math.Random? random, this.interval = const Duration(milliseconds: 33)})
    : _random = random ?? math.Random();

  final math.Random _random;
  final Duration interval;
  Timer? _timer;
  StreamController<double>? _controller;
  double _value = 0.3;
  int _tick = 0;

  @override
  Stream<double> start() {
    _timer?.cancel();
    final controller = StreamController<double>();
    _controller = controller;
    _timer = Timer.periodic(interval, (_) {
      _tick++;
      // Syllable-ish envelope with occasional pauses between "words".
      final speaking = math.sin(_tick / 9) > -0.6;
      final target = speaking ? 0.2 + _random.nextDouble() * 0.8 : 0.06;
      _value += (target - _value) * 0.55;
      controller.add(_value.clamp(0.0, 1.0));
    });
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    // Don't await: once the listener has cancelled, close()'s future
    // never completes, which would hang pause/stop.
    unawaited(_controller?.close());
    _controller = null;
  }
}

final audioLevelSourceProvider = Provider<AudioLevelSource>((ref) {
  final source = FakeAudioLevelSource();
  ref.onDispose(source.stop);
  return source;
});

/// Wall clock, injectable for tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
