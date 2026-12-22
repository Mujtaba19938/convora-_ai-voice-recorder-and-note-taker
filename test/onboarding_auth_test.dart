import 'package:convora/app.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/features/settings/settings_repository.dart';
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
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Taps an onboarding choice card by its label.
  Future<void> choose(WidgetTester tester, String title) async {
    final card = find.bySemanticsLabel(RegExp('^$title, '));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String value) =>
      tester.enterText(find.widgetWithText(TextFormField, label), value);

  group('entryRedirect', () {
    String? go(
      String location, {
      bool onboarded = false,
      bool signedIn = false,
      bool accounts = true,
    }) => entryRedirect(
      location: location,
      onboardingDone: onboarded,
      signedIn: signedIn,
      accountsAvailable: accounts,
    );

    test('a fresh install starts at welcome', () {
      expect(go('/'), '/welcome');
      expect(go('/welcome'), isNull);
      expect(go('/onboarding'), isNull);
      expect(go('/auth'), isNull);
    });

    test('onboarded but signed out goes to log in', () {
      expect(go('/', onboarded: true), '/auth?mode=login');
      expect(go('/record', onboarded: true), '/auth?mode=login');
    });

    test('signed in skips the public screens', () {
      expect(go('/', onboarded: true, signedIn: true), isNull);
      expect(go('/welcome', onboarded: true, signedIn: true), '/');
      expect(go('/auth', onboarded: true, signedIn: true), '/');
    });

    test('without accounts, onboarding alone lets you in', () {
      expect(go('/', onboarded: true, accounts: false), isNull);
      expect(go('/onboarding', onboarded: true, accounts: false), '/');
      expect(go('/', accounts: false), '/welcome');
    });
  });

  testWidgets('welcome → steps → sign up lands on Home', (tester) async {
    fakes = Fakes(onboarded: false, signedIn: false);
    await pumpApp(tester);
    expect(find.text('Every Word Is\nCarefully Captured'), findsOneWidget);

    await tapText(tester, 'Get started');
    expect(find.text('What Will You\nRecord Most.'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);

    // Continue needs at least one choice.
    final continueButton = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
    await choose(tester, 'Meetings');
    await choose(tester, 'Sales Calls');
    await choose(tester, 'Meetings'); // toggles off again
    await choose(tester, 'Lectures');
    await tapText(tester, 'Continue');

    expect(find.text('How Should\nSummaries Read.'), findsOneWidget);
    await choose(tester, 'Action-focused');
    await tapText(tester, 'Continue');

    expect(find.text('Let Convora\nHear You.'), findsOneWidget);
    await tapText(tester, 'Allow microphone');
    expect(fakes.recorder.permissionRequests, 1);
    expect(find.textContaining('Microphone allowed'), findsOneWidget);
    await tapText(tester, 'Continue');

    final settings = fakes.settings.saved;
    expect(settings.onboardingDone, isTrue);
    expect(settings.useCases, {UseCase.salesCalls, UseCase.lectures});
    expect(settings.summaryStyle, SummaryStyle.actionFocused);

    expect(find.text('Create Your\nAccount.'), findsOneWidget);
    await fill(tester, 'Name', 'Sara Khan');
    await fill(tester, 'Email', 'sara@example.com');
    await fill(tester, 'Password', 'short');
    await tapText(tester, 'Create account');
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(fakes.auth.calls, isEmpty);

    await fill(tester, 'Password', 'correct-horse');
    await tapText(tester, 'Create account');
    expect(fakes.auth.calls, ['signUp:sara@example.com']);
    expect(find.text('Sara Khan'), findsOneWidget); // Home greeting
    expect(fakes.settings.saved.userName, 'Sara Khan');
  });

  testWidgets('Skip finishes onboarding with the choices so far', (
    tester,
  ) async {
    fakes = Fakes(onboarded: false, signedIn: false);
    await pumpApp(tester);
    await tapText(tester, 'Get started');
    await choose(tester, 'Podcasts');
    await tapText(tester, 'Skip');

    expect(fakes.settings.saved.onboardingDone, isTrue);
    expect(fakes.settings.saved.useCases, {UseCase.podcasts});
    expect(find.text('Create Your\nAccount.'), findsOneWidget);
  });

  testWidgets('without accounts, finishing onboarding opens the app', (
    tester,
  ) async {
    fakes = Fakes(onboarded: false, signedIn: false, accounts: false);
    await pumpApp(tester);
    await tapText(tester, 'Get started');
    await tapText(tester, 'Skip');
    expect(find.text('Tap to start'), findsOneWidget);
  });

  testWidgets('log in: wrong password shows inline, right one gets in', (
    tester,
  ) async {
    fakes = Fakes(onboarded: false, signedIn: false);
    fakes.auth.accounts['sara@example.com'] = 'correct-horse';
    await pumpApp(tester);
    await tapText(tester, 'I Already Have An Account');
    expect(find.text('Welcome\nBack.'), findsOneWidget);

    await fill(tester, 'Email', 'sara@example.com');
    await fill(tester, 'Password', 'nope');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Email or password is wrong.'), findsOneWidget);

    await fill(tester, 'Password', 'correct-horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Tap to start'), findsOneWidget);
    expect(fakes.settings.saved.onboardingDone, isTrue);
  });

  testWidgets('forgot password sends a reset link', (tester) async {
    fakes = Fakes(signedIn: false);
    await pumpApp(tester);
    expect(find.text('Welcome\nBack.'), findsOneWidget);

    await tapText(tester, 'Forgot password?');
    expect(find.text('Enter your email above first.'), findsOneWidget);

    await fill(tester, 'Email', 'sara@example.com');
    await tapText(tester, 'Forgot password?');
    expect(fakes.auth.calls, ['reset:sara@example.com']);
    expect(find.textContaining('reset link is on its way'), findsOneWidget);
  });

  testWidgets('signing up with a used email explains what to do', (
    tester,
  ) async {
    fakes = Fakes(signedIn: false);
    fakes.auth.accounts['sara@example.com'] = 'correct-horse';
    await pumpApp(tester);
    await tapText(tester, 'Sign up');
    await fill(tester, 'Name', 'Sara');
    await fill(tester, 'Email', 'sara@example.com');
    await fill(tester, 'Password', 'another-pass');
    await tapText(tester, 'Create account');
    expect(find.textContaining('already exists'), findsOneWidget);
  });

  group('Settings account', () {
    Future<void> openSettings(WidgetTester tester) async {
      await pumpApp(tester, height: 2000);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the email and signs out to log in', (tester) async {
      fakes = Fakes();
      await openSettings(tester);
      expect(find.text('sara@example.com'), findsOneWidget);

      await tapText(tester, 'Sign out');
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Sign out'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(fakes.auth.calls, ['signOut']);
      expect(find.text('Welcome\nBack.'), findsOneWidget);
    });

    testWidgets('delete account checks the password and clears data', (
      tester,
    ) async {
      fakes = Fakes();
      fakes.auth.accounts['sara@example.com'] = 'correct-horse';
      await openSettings(tester);

      await tapText(tester, 'Delete account');
      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Delete account'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Email or password is wrong.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'correct-horse');
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Delete account'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(fakes.auth.accounts, isEmpty);
      expect(fakes.settings.saved.onboardingDone, isFalse);
      expect(find.text('Every Word Is\nCarefully Captured'), findsOneWidget);
    });

    testWidgets('summary style can be changed', (tester) async {
      fakes = Fakes();
      await openSettings(tester);
      await tapText(tester, 'Summary style');
      await tapText(tester, 'Detailed');
      expect(fakes.settings.saved.summaryStyle, SummaryStyle.detailed);
    });
  });
}
