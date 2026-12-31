import 'package:convora/core/widgets/border_beam.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget beam({required bool active, bool still = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Center(
      child: BorderBeam(
        active: active,
        radius: 28,
        child: const SizedBox(width: 300, height: 56),
      ),
    ),
  );

  testWidgets('draws nothing and runs nothing until it is asked to', (
    tester,
  ) async {
    await tester.pumpWidget(beam(active: false));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('stays a moment for a quick answer, then stops by itself', (
    tester,
  ) async {
    await tester.pumpWidget(beam(active: false));
    await tester.pumpWidget(beam(active: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(beam(active: false));
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    // And comes back.
    await tester.pumpWidget(beam(active: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stays out of the way of touches', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: BorderBeam(
            active: true,
            radius: 28,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(BorderBeam));
    expect(taps, 1);
  });
}
