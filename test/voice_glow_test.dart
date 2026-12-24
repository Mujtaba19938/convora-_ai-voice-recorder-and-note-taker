import 'package:convora/core/widgets/voice_glow.dart';
import 'package:convora/features/ai/answer_glow.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void run(VoiceGlowEngine engine, double seconds, double level) {
    for (var t = 0.0; t < seconds; t += 0.032) {
      engine.step(0.032, level: level, active: true);
    }
  }

  test('rises with a voice and settles after it', () {
    final engine = VoiceGlowEngine();
    run(engine, 2, 0);
    final quiet = engine.h;
    run(engine, 1.5, 0.6);
    final loud = engine.h;
    expect(loud, greaterThan(quiet * 2));
    run(engine, 5, 0);
    expect(engine.h, lessThan(loud / 2));
  });

  test('a broken level is silence', () {
    final engine = VoiceGlowEngine();
    run(engine, 1, double.nan);
    expect(engine.level, 0);
  });

  test('sways while reading and lifts when text arrives', () {
    for (var t = 0.0; t < 20; t += 0.1) {
      final reading = answerLevel(t, sinceText: double.infinity);
      expect(reading, inInclusiveRange(0.15, 0.65));
      expect(answerLevel(t, sinceText: 0), closeTo(reading + 0.4, 1e-9));
    }
  });

  testWidgets('runs while active, then stops drawing by itself', (
    tester,
  ) async {
    Widget glow({required bool active}) => MediaQuery(
      data: const MediaQueryData(),
      child: VoiceGlow(level: () => 0.8, active: active),
    );
    await tester.pumpWidget(glow(active: true));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(glow(active: false));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    // And comes back.
    await tester.pumpWidget(glow(active: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
  });
}
