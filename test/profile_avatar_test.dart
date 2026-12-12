import 'package:convora/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('the avatar on the Record tab opens the profile in Settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: Fakes().overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();

    // Leave Settings scrolled to the bottom, away from the profile.
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(find.text('Your name').hitTestable(), findsNothing);

    await tester.tap(find.bySemanticsLabel('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Profile')));
    await tester.pumpAndSettle();

    expect(find.text('Your name').hitTestable(), findsOneWidget);
  });
}
