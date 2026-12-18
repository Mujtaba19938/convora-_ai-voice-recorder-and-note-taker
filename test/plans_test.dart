import 'dart:convert';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

PlanInfo planOf(Plan plan, {PlanUsage usage = const PlanUsage()}) =>
    PlanInfo(plan: plan, limits: PlanLimits.of(plan), usage: usage);

Recording rec({String? filePath, bool done = true}) => Recording(
  id: 'r1',
  name: 'Team sync',
  duration: const Duration(minutes: 3),
  createdAt: DateTime(2026, 12, 8, 10),
  filePath: filePath,
  transcript: done ? 'We agreed to ship on Friday.' : null,
  summary: done
      ? const AiSummary(title: 'Ship plan', overview: 'Ship Friday.')
      : null,
  aiStatus: done ? AiStatus.done : AiStatus.none,
);

void main() {
  group('plan data', () {
    test('reads the server plan, falling back to the known limits', () {
      final info = PlanInfo.fromJson(const {
        'plan': 'pro',
        'expiresAt': '2027-01-11T10:00:00.000Z',
        'usage': {'transcriptions': 4, 'minutes': '312.5', 'messages': 17},
        'limits': {'transcriptions': null, 'minutes': 1500, 'messages': 300},
      });
      expect(info.plan, Plan.pro);
      expect(
        info.usage,
        const PlanUsage(transcriptions: 4, minutes: 312.5, messages: 17),
      );
      expect(info.limits, PlanLimits.of(Plan.pro));
      expect(info.expiresAt, DateTime.utc(2027, 1, 11, 10).toLocal());
      expect(PlanInfo.fromJson(const {'plan': 'gold'}).plan, Plan.free);
      expect(Plan.ultra.isAtLeast(Plan.pro), isTrue);
      expect(Plan.free.isAtLeast(Plan.pro), isFalse);
    });

    test('a 402 from the server is a plan limit', () async {
      final service = HttpAiService(
        baseUrl: 'https://example.test',
        apiKey: 'pk',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'plan_limit',
                'message': 'x',
                'limit': 'messages',
                'plan': 'free',
              },
            }),
            402,
          ),
        ),
      );
      await expectLater(
        service.summarize('hello'),
        throwsA(
          isA<AiPlanLimit>()
              .having((e) => e.limit, 'limit', PlanLimitKind.messages)
              .having((e) => e.plan, 'plan', Plan.free),
        ),
      );
    });

    test('reads the summary and rewrite limits', () {
      expect(PlanLimitKind.parse('summaries'), PlanLimitKind.summaries);
      expect(PlanLimitKind.parse('rewrites'), PlanLimitKind.rewrites);
      expect(PlanLimitKind.parse('something-new'), PlanLimitKind.messages);
    });
  });

  group('screens', () {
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

    Future<void> openSettings(WidgetTester tester) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('Settings shows the plan and this month’s use', (tester) async {
      fakes.billing.plan = planOf(
        Plan.free,
        usage: const PlanUsage(transcriptions: 3, messages: 20),
      );
      await openSettings(tester);

      expect(find.text('Your plan'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Transcriptions: 3 of 15'), findsOneWidget);
      expect(find.text('AI messages: 20 of 20'), findsOneWidget);

      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();
      expect(find.text('Plans'), findsOneWidget);
    });

    testWidgets('buying Pro yearly starts the trial and updates the plan', (
      tester,
    ) async {
      fakes.billing.plan = planOf(Plan.free);
      await openSettings(tester);
      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();

      expect(find.text('Your current plan'), findsOneWidget);
      expect(find.text(r'$59.99 a year'), findsOneWidget);
      expect(find.text('7-day free trial'), findsOneWidget);
      expect(find.text('Cloud backup with the audio too'), findsOneWidget);

      await tester.tap(find.text('Start free trial'));
      await tester.pumpAndSettle();
      expect(fakes.billing.bought.single.plan, Plan.pro);
      expect(fakes.billing.bought.single.yearly, isTrue);
      expect(find.text('You’re on Pro now. Thank you!'), findsOneWidget);

      // Monthly has no trial.
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
      expect(find.text(r'$19.99 a month'), findsOneWidget);
      expect(find.text('Get Ultra'), findsOneWidget);
      expect(find.text('7-day free trial'), findsNothing);
    });

    testWidgets('a cancelled purchase changes nothing; restore asks again', (
      tester,
    ) async {
      fakes.billing
        ..plan = planOf(Plan.free)
        ..outcome = PurchaseOutcome.cancelled;
      await openSettings(tester);
      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Get Ultra'));
      await tester.pumpAndSettle();
      expect(fakes.billing.bought, isEmpty);
      expect(find.textContaining('now. Thank you'), findsNothing);

      final fetches = fakes.billing.fetches;
      await tester.tap(find.text('Restore purchases'));
      await tester.pumpAndSettle();
      expect(fakes.billing.restores, 1);
      expect(fakes.billing.fetches, greaterThan(fetches));
      expect(
        find.text('Purchases checked. Your plan is up to date.'),
        findsOneWidget,
      );
    });

    testWidgets('outside the Play Store the plans say so', (tester) async {
      fakes.billing.storeAvailable = false;
      await openSettings(tester);
      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();
      expect(
        find.text('Plans go on sale in the Google Play version of Convora.'),
        findsOneWidget,
      );
      expect(find.text(r'$7.99 a month'), findsNothing);
      expect(find.text(r'$59.99 a year'), findsOneWidget);
      expect(find.text('Restore purchases'), findsNothing);
      final buy = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Get Pro'),
      );
      expect(buy.onPressed, isNull);
    });

    testWidgets('a chat past the limit offers the plans, not a retry', (
      tester,
    ) async {
      fakes.store.saved = [rec()];
      fakes.ai
        ..chatReply = const []
        ..chatError = const AiPlanLimit(PlanLimitKind.messages);
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('AI'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'What about Friday?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'You’ve used this month’s AI messages. See plans to do more.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();
      expect(find.text('Plans'), findsOneWidget);
    });

    test('a transcription past the limit fails with the reason', () async {
      fakes.store.saved = [rec(filePath: '/a.m4a', done: false)];
      fakes.ai.transcribeError = const AiPlanLimit(
        PlanLimitKind.transcriptions,
      );
      final container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      await pumpEventQueue();

      await container.read(aiProcessorProvider.notifier).process('r1');

      final r = container.read(recordingsProvider.notifier).byId('r1')!;
      expect(r.aiStatus, AiStatus.failed);
      expect(
        r.aiError,
        'You’ve used this month’s transcriptions. See plans to do more.',
      );
      expect(fakes.ai.transcribeDurations.single, const Duration(minutes: 3));
    });
  });
}
