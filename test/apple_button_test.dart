import 'package:convora/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, Fakes fakes) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  for (final (screen, fakes) in [
    ('welcome', () => Fakes(onboarded: false, signedIn: false)),
    ('sign-in', () => Fakes(signedIn: false)),
  ]) {
    testWidgets('Apple button on $screen only says it is coming', (
      tester,
    ) async {
      final f = fakes();
      await pumpApp(tester, f);
      final button = find.text('Continue with Apple');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.textContaining('coming soon'), findsOneWidget);
      expect(f.auth.calls, isEmpty);
      expect(f.settings.saved.onboardingDone, screen == 'sign-in');
    });
  }

  testWidgets('no Apple button when the build has no accounts', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Fakes(onboarded: false, signedIn: false, accounts: false),
    );
    expect(find.text('Continue with Apple'), findsNothing);
  });
}
