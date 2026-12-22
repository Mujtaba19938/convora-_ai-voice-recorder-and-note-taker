import 'package:convora/app.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/l10n/generated/app_localizations_en.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  setUp(() => fakes = Fakes());

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
  }

  group('deleting the account', () {
    setUp(() => fakes.auth.accounts['sara@example.com'] = 'correct-horse');

    Future<void> deleteWithPassword(WidgetTester tester) async {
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
    }

    testWidgets('deletes the server data first, then the account', (
      tester,
    ) async {
      await openSettings(tester);
      await tapText(tester, 'Delete account');
      await deleteWithPassword(tester);
      expect(fakes.cloud.accountDeletes, 1);
      expect(fakes.auth.accounts, isEmpty);
    });

    testWidgets('keeps the account when the server data can’t go', (
      tester,
    ) async {
      fakes.cloud.offline = true;
      await openSettings(tester);
      await tapText(tester, 'Delete account');
      await deleteWithPassword(tester);
      expect(fakes.auth.accounts, isNotEmpty);
      expect(find.textContaining('your account was kept'), findsOneWidget);
    });

    testWidgets('warns a subscriber that the subscription goes on', (
      tester,
    ) async {
      await openSettings(tester);
      await tapText(tester, 'Delete account');
      expect(
        find.textContaining('doesn’t cancel your subscription'),
        findsOneWidget,
      );
      await tester.tap(find.text('Manage subscription'));
      await tester.pumpAndSettle();
      expect(fakes.links.opened.single.host, 'play.google.com');
    });

    testWidgets('no subscription warning on Free', (tester) async {
      fakes.billing.plan = PlanInfo(
        plan: Plan.free,
        limits: PlanLimits.of(Plan.free),
      );
      await openSettings(tester);
      await tapText(tester, 'Delete account');
      expect(
        find.textContaining('doesn’t cancel your subscription'),
        findsNothing,
      );
    });
  });

  group('the plans screen', () {
    setUp(
      () => fakes.billing.plan = PlanInfo(
        plan: Plan.free,
        limits: PlanLimits.of(Plan.free),
      ),
    );

    Future<void> openPlans(WidgetTester tester) async {
      await openSettings(tester);
      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();
    }

    testWidgets('says what a trial costs after, and how to cancel', (
      tester,
    ) async {
      await openPlans(tester);
      expect(
        find.text(
          r'7 days free, then $59.99 a year. Renews automatically until '
          'you cancel. Cancel anytime in Google Play, at least 24 hours '
          'before the trial ends, to avoid being charged.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          r'$149.99 a year. Renews automatically until you cancel in '
          'Google Play.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('about 50 minutes'), findsOneWidget);
      expect(find.textContaining('up to 50 min a recording'), findsNWidgets(2));
      expect(find.textContaining('Terms of Use'), findsOneWidget);
      expect(find.text('Free forever'), findsNothing);
    });

    testWidgets('a trial sets a reminder 2 days before it ends', (
      tester,
    ) async {
      await openPlans(tester);
      await tester.tap(find.text('Start free trial'));
      await tester.pumpAndSettle();

      final ends = fakes.clock.now.add(const Duration(days: 7));
      expect(fakes.settings.saved.trialEndsAt, ends);
      final reminder = fakes.reminders.scheduled[reminderId('trial', 0)];
      expect(reminder?.at, ends.subtract(const Duration(days: 2)));
      expect(reminder?.title, 'Your Convora trial ends soon');
    });

    testWidgets('a plan without a trial sets no reminder', (tester) async {
      await openPlans(tester);
      await tester.tap(find.text('Get Ultra'));
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.trialEndsAt, isNull);
    });
  });

  test('the trial reminder is skipped once its time has passed', () {
    final l = AppLocalizationsEn();
    final now = DateTime(2026, 12, 8, 21);
    final ends = now.add(const Duration(days: 7));
    expect(trialReminder(ends, now, l)?.at, DateTime(2026, 12, 13, 21));
    expect(trialReminder(ends, now.add(const Duration(days: 6)), l), isNull);
    expect(trialReminder(null, now, l), isNull);
  });

  testWidgets('the first recording asks to get consent, once', (tester) async {
    fakes.consentSeen = false;
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Recording other people?'), findsOneWidget);
    expect(fakes.recorder.calls, isNot(contains('start')));
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(fakes.recorder.calls, contains('start'));
    expect(fakes.settings.saved.consentShown, isTrue);
  });

  group('AI content', () {
    final done = Recording(
      id: 'r1',
      name: 'Team sync',
      duration: const Duration(minutes: 3),
      createdAt: DateTime(2026, 12, 8, 10),
      transcript: 'We agreed to ship on Friday.',
      summary: const AiSummary(title: 'Ship plan', overview: 'Ship Friday.'),
      aiStatus: AiStatus.done,
    );

    testWidgets('a chat answer is labelled and can be reported', (
      tester,
    ) async {
      fakes.store.saved = [done];
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('AI'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'When do we ship?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Made by AI. It can make mistakes.'), findsOneWidget);
      await tester.tap(find.byTooltip('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Report this AI content?'), findsOneWidget);
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Report'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      final (kind, text, recordingId) = fakes.cloud.reports.single;
      expect(kind, 'chat');
      expect(text, contains('Beta ships Friday'));
      expect(recordingId, isNull);
      expect(find.text('Thanks. We’ll look into it.'), findsOneWidget);
    });

    testWidgets('a summary can be reported with its recording', (tester) async {
      fakes.store.saved = [done];
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ship plan'));
      await tester.pumpAndSettle();

      expect(find.text('Made by AI. It can make mistakes.'), findsOneWidget);
      await tester.tap(find.byTooltip('Report'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Report'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      final (kind, text, recordingId) = fakes.cloud.reports.single;
      expect(kind, 'summary');
      expect(text, contains('Ship Friday.'));
      expect(recordingId, 'r1');
    });

    testWidgets('a failed report says so', (tester) async {
      fakes
        ..store.saved = [done]
        ..cloud.offline = true;
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ship plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Report'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(GlassAlert),
              matching: find.text('Report'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(
        find.text('The report couldn’t be sent. Try again later.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('Settings opens the open-source licences', (tester) async {
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Open-source licences'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
