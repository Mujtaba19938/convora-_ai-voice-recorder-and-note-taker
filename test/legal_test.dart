import 'dart:io';

import 'package:convora/app.dart';
import 'package:convora/core/config.dart';
import 'package:convora/features/legal/legal_document.dart';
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

  /// Taps the link [name] inside rich text, scrolling to it first.
  Future<void> tapLink(WidgetTester tester, String name) async {
    final any = find.textContaining(name, findRichText: true);
    // Pages are built lazily: scroll down until the link exists.
    for (var i = 0; i < 40 && any.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
      await tester.pump();
    }
    final where = any.first;
    await tester.ensureVisible(where);
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring(name).first);
    await tester.pumpAndSettle();
  }

  List<LegalBlock> parse(String file) =>
      parseLegalDocument(File('legal/$file').readAsStringSync());

  Iterable<String> headings(List<LegalBlock> blocks) =>
      blocks.whereType<LegalHeading>().map((h) => h.text);

  group('parseLegalDocument', () {
    test('reads the Privacy Policy without the logo or footer', () {
      final blocks = parse('privacy.html');
      expect(headings(blocks), contains('1. Information we collect'));
      expect(headings(blocks).first, 'Privacy Policy');

      final table = blocks.whereType<LegalTable>().single;
      expect(table.rows.first, [
        'Provider',
        'What it does',
        'Data it receives',
      ]);
      expect(table.rows.skip(1).map((r) => r.first), [
        'Groq',
        'Anthropic (Claude)',
        'Google Play',
        'RevenueCat',
        'Google Firebase',
        'Google Firebase Crashlytics',
        'PostHog',
        'GitHub',
        'Supabase',
      ]);

      final runs = [
        for (final b in blocks)
          if (b is LegalParagraph) ...b.runs,
      ];
      expect(
        runs.map((r) => r.href),
        contains('mailto:convora.support@gmail.com'),
      );
      // The footer's links and the header's brand link are left out.
      expect(runs.where((r) => r.href == './'), isEmpty);

      final summary = blocks.whereType<LegalCard>().single;
      expect(
        (summary.children.first as LegalParagraph).text,
        'The short version',
      );
      expect(
        blocks.whereType<LegalParagraph>().first,
        isA<LegalParagraph>().having((p) => p.muted, 'muted', isTrue),
      );
    });

    test('reads the Terms, with whitespace collapsed', () {
      final blocks = parse('terms.html');
      expect(headings(blocks), contains('4. Recording other people'));
      expect(headings(blocks), contains('8. Plans and payments'));
      final law = blocks.whereType<LegalParagraph>().firstWhere(
        (p) => p.text.contains('the country where you live'),
      );
      expect(law.text, isNot(contains('  ')));
      expect(law.text, isNot(contains('\n')));
    });

    test('maps links between the pages', () {
      expect(LegalDoc.fromHref('terms.html'), LegalDoc.terms);
      expect(LegalDoc.fromHref('delete-account.html'), LegalDoc.deleteAccount);
      expect(LegalDoc.fromHref('mailto:x@y.z'), isNull);
      expect(LegalDoc.fromSlug('nope'), LegalDoc.privacy);
    });
  });

  test('the legal pages are open to everyone', () {
    for (final (onboarded, signedIn) in [
      (false, false),
      (true, false),
      (true, true),
    ]) {
      expect(
        entryRedirect(
          location: '/legal/terms',
          onboardingDone: onboarded,
          signedIn: signedIn,
          accountsAvailable: true,
        ),
        isNull,
      );
    }
  });

  testWidgets('welcome opens the Terms inside the app', (tester) async {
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
    expect(find.text('1. Who can use Convora'), findsOneWidget);
    expect(fakes.links.opened, isEmpty);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('1. Who can use Convora'), findsNothing);
  });

  testWidgets('sign-in opens the Privacy Policy inside the app', (
    tester,
  ) async {
    fakes = Fakes(signedIn: false);
    await pumpApp(tester, height: 1400);
    await tapLink(tester, 'Privacy Policy');
    expect(find.text('The short version'), findsOneWidget);
    expect(fakes.links.opened, isEmpty);
  });

  testWidgets('links inside a page: other pages in-app, email and web out', (
    tester,
  ) async {
    fakes = Fakes(signedIn: false);
    await pumpApp(tester, height: 1400);
    await tapLink(tester, 'Privacy Policy');

    // Another legal page opens in the app, on top of this one.
    await tapLink(tester, 'how to delete your account');
    expect(find.text('In the app (fastest)'), findsOneWidget);
    expect(fakes.links.opened, isEmpty);
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();

    await tapLink(tester, 'convora.support@gmail.com');
    expect(fakes.links.opened, [Uri.parse('mailto:convora.support@gmail.com')]);

    await tester.tap(find.byTooltip('Open on the web'));
    await tester.pumpAndSettle();
    expect(fakes.links.opened.last, AppConfig.privacyUrl);
  });

  testWidgets('a web link that will not open says so', (tester) async {
    fakes = Fakes(signedIn: false);
    fakes.links.works = false;
    await pumpApp(tester, height: 1400);
    await tapLink(tester, 'Privacy Policy');
    await tester.tap(find.byTooltip('Open on the web'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't open the page"), findsOneWidget);
  });

  testWidgets('Settings opens all three pages and explains backup', (
    tester,
  ) async {
    fakes = Fakes();
    await pumpApp(tester, height: 4400);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('backed up to your account'), findsOneWidget);

    for (final (tile, inside) in [
      ('Privacy Policy', 'The short version'),
      ('Terms of Use', '1. Who can use Convora'),
      ('Deleting your account', 'In the app (fastest)'),
    ]) {
      await tester.tap(find.text(tile));
      await tester.pumpAndSettle();
      expect(find.text(inside), findsOneWidget, reason: tile);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }
    expect(fakes.links.opened, isEmpty);
  });

  testWidgets('the English page stays left to right in Urdu', (tester) async {
    fakes = Fakes(signedIn: false);
    fakes.settings.saved = fakes.settings.saved.copyWith(
      appLanguage: AppLanguage.urdu,
    );
    await pumpApp(tester, height: 1400);
    await tapLink(tester, 'رازداری کی پالیسی');
    final body = find.text('The short version');
    expect(body, findsOneWidget);
    expect(Directionality.of(tester.element(body)), TextDirection.ltr);
    expect(find.text('رازداری کی پالیسی'), findsOneWidget); // localized title
  });
}
