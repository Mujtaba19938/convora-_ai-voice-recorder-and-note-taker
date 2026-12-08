import 'dart:async';

import 'package:convora/features/recording/audio_level_source.dart';

/// Audio source driven manually by the test via [emit].
class ManualAudioLevelSource implements AudioLevelSource {
  StreamController<double>? _controller;
  int starts = 0;
  int stops = 0;

  bool get isActive => _controller != null;

  void emit(double level) => _controller?.add(level);

  @override
  Stream<double> start() {
    starts++;
    final c = StreamController<double>(sync: true);
    _controller = c;
    return c.stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    // Don't await: once the listener has cancelled, close()'s future
    // never completes, which would hang pause/stop.
    unawaited(_controller?.close());
    _controller = null;
  }
}

/// Settable clock.
class FakeClock {
  new(this.now);

  DateTime now;

  void advance(Duration d) => now = now.add(d);

  DateTime call() => now;
}
