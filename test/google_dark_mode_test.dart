import 'package:convora/app.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/core/widgets/theme_reveal.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  Future<void> pumpApp(WidgetTester tester, {double height = 844}) async {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await pumpApp(tester, height: 2800);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
  }

  const google = 'Continue with Google';

  group('Continue with Google', () {
    testWidgets('from sign up, lands on Home with the Google name', (
      tester,
    ) async {
      fakes = Fakes(signedIn: false);
      await pumpApp(tester);
      await tapText(tester, 'Sign up');
      await tapText(tester, google);
      expect(fakes.auth.calls, ['google']);
      expect(find.text('Tap to start'), findsOneWidget);
      expect(fakes.settings.saved.userName, 'Sara Google');
    });

    testWidgets('from welcome, skips onboarding', (tester) async {
      fakes = Fakes(onboarded: false, signedIn: false);
      await pumpApp(tester);
      await tapText(tester, google);
      expect(find.text('Tap to start'), findsOneWidget);
      expect(fakes.settings.saved.onboardingDone, isTrue);
    });

    testWidgets('closing the picker shows nothing', (tester) async {
      fakes = Fakes(signedIn: false)..auth.googleAccount = null;
      await pumpApp(tester);
      await tapText(tester, google);
      expect(find.text('Welcome\nBack.'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    });

    testWidgets('an email with a password account says to log in', (
      tester,
    ) async {
      fakes = Fakes(signedIn: false)
        ..auth.nextError = const AuthUseOtherMethod();
      await pumpApp(tester);
      await tapText(tester, google);
      expect(find.text(const AuthUseOtherMethod().message), findsOneWidget);
    });

    testWidgets('hidden when this build has no accounts', (tester) async {
      fakes = Fakes(onboarded: false, signedIn: false, accounts: false);
      await pumpApp(tester);
      expect(find.text(google), findsNothing);
    });
  });

  testWidgets('a Google user deletes the account without a password', (
    tester,
  ) async {
    fakes = Fakes(user: Fakes().auth.googleAccount!);
    await openSettings(tester);
    await tapText(tester, 'Delete account');
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Pick your Google account'), findsOneWidget);

    await tester.tap(
      find
          .descendant(
            of: find.byType(GlassAlert),
            matching: find.text('Delete account'),
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(fakes.auth.calls, ['delete']);
    expect(find.text('Every Word Is\nCarefully Captured'), findsOneWidget);
  });

  group('Dark mode', () {
    Brightness brightness(WidgetTester tester) =>
        Theme.of(tester.element(find.text('Dark mode'))).brightness;

    testWidgets('the switch reveals the dark theme and is saved', (
      tester,
    ) async {
      fakes = Fakes();
      await openSettings(tester);
      expect(brightness(tester), Brightness.light);

      await tapText(tester, 'Dark mode');
      expect(brightness(tester), Brightness.dark);
      expect(fakes.settings.saved.darkMode, isTrue);
      expect(
        tester.state<ThemeRevealState>(find.byType(ThemeReveal)).isRevealing,
        isFalse,
      );

      await tapText(tester, 'Dark mode');
      expect(brightness(tester), Brightness.light);
      expect(fakes.settings.saved.darkMode, isFalse);
    });

    testWidgets('the reveal covers the screen while it plays', (tester) async {
      fakes = Fakes();
      await openSettings(tester);
      await tester.ensureVisible(find.text('Dark mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark mode'));
      await tester.pump();
      await tester.pump(ThemeReveal.duration ~/ 2);
      final reveal = tester.state<ThemeRevealState>(find.byType(ThemeReveal));
      expect(reveal.isRevealing, isTrue);
      await tester.pumpAndSettle();
      expect(reveal.isRevealing, isFalse);
    });

    testWidgets('a saved dark theme is used from the first frame', (
      tester,
    ) async {
      fakes = Fakes();
      await fakes.settings.save(fakes.settings.saved.copyWith(darkMode: true));
      await openSettings(tester);
      expect(brightness(tester), Brightness.dark);
    });

    test('darkMode survives JSON', () {
      const s = AppSettings(darkMode: true);
      expect(AppSettings.fromJson(s.toJson()).darkMode, isTrue);
      expect(AppSettings.fromJson(const {}).darkMode, isFalse);
    });
  });
}
