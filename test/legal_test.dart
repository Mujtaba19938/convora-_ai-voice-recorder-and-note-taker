import 'package:convora/app.dart';
import 'package:convora/core/config.dart';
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

  Future<void> tapLink(WidgetTester tester, String name) async {
    await tester.ensureVisible(
      find.textContaining(name, findRichText: true).first,
    );
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring(name));
    await tester.pumpAndSettle();
  }

  test('the pages live under the published legal site', () {
    expect(AppConfig.privacyUrl.scheme, 'https');
    expect(AppConfig.privacyUrl.path, endsWith('/privacy.html'));
    expect(AppConfig.termsUrl.path, endsWith('/terms.html'));
    expect(AppConfig.deleteAccountUrl.path, endsWith('/delete-account.html'));
  });

  testWidgets('welcome links to the Terms and the Privacy Policy', (
    tester,
  ) async {
    fakes = Fakes(onboarded: false, signedIn: false);
    await pumpApp(tester);
    expect(
      find.textContaining(
        'By continuing you agree to the Terms of Use and Privacy Policy.',
        findRichText: true,
      ),
      findsOneWidget,
    );

    await tapLink(tester, 'Terms of Use');
    await tapLink(tester, 'Privacy Policy');
    expect(fakes.links.opened, [AppConfig.termsUrl, AppConfig.privacyUrl]);
  });

  testWidgets('sign-in links to the pages too', (tester) async {
    fakes = Fakes(signedIn: false);
    await pumpApp(tester, height: 1400);
    expect(find.byType(TextFormField), findsWidgets); // the sign-in form

    await tapLink(tester, 'Privacy Policy');
    expect(fakes.links.opened, [AppConfig.privacyUrl]);
  });

  testWidgets('a page that will not open says so', (tester) async {
    fakes = Fakes(onboarded: false, signedIn: false);
    fakes.links.works = false;
    await pumpApp(tester);

    await tapLink(tester, 'Terms of Use');
    expect(find.textContaining("Couldn't open the page"), findsOneWidget);
  });

  testWidgets('Settings opens the policy and terms, and explains backup', (
    tester,
  ) async {
    fakes = Fakes();
    tester.view.physicalSize = const Size(390, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();

    expect(find.textContaining('backed up to your account'), findsOneWidget);

    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terms of Use'));
    await tester.pumpAndSettle();
    expect(fakes.links.opened, [AppConfig.privacyUrl, AppConfig.termsUrl]);
  });
}
