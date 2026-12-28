import 'package:convora/app.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

import 'helpers.dart';

void main() {
  group('PostHogUsageData', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('posthog_flutter');
    late List<MethodCall> calls;
    // PostHog keeps this on the phone, even when it's closed.
    late bool optedOut;

    setUp(() {
      calls = [];
      optedOut = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'disable') optedOut = true;
            if (call.method == 'enable') optedOut = false;
            return call.method == 'isOptOut' ? optedOut : null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test('nothing at all reaches PostHog before a yes', () async {
      final usage = PostHogUsageData('phc_test')..count(UsageEvent.appOpened);
      await usage.setEnabled(enabled: false);
      expect(calls, isEmpty);
    });

    test('after a yes it starts, then counts; after a no it stops', () async {
      final usage = PostHogUsageData('phc_test');
      final on = usage.setEnabled(enabled: true);
      usage.count(UsageEvent.plansOpened);
      await on;
      await usage.setEnabled(enabled: false);
      usage.count(UsageEvent.appOpened);
      await pumpEventQueue();

      final names = calls.map((c) => c.method).toList();
      expect(names.first, 'setup');
      expect(names.indexOf('capture'), greaterThan(0));
      expect(names.where((n) => n == 'capture'), hasLength(1));
      expect(names.skip(names.indexOf('capture') + 1), ['disable', 'close']);
      // It would ask PostHog's server for feature flags, after a no.
      expect(names, isNot(contains('reset')));
    });

    test('a yes after a no starts again with a new random ID', () async {
      final usage = PostHogUsageData('phc_test');
      await usage.setEnabled(enabled: true);
      expect(calls.map((c) => c.method), isNot(contains('reset')));
      await usage.setEnabled(enabled: false);
      calls.clear();
      await usage.setEnabled(enabled: true);
      usage.count(UsageEvent.appOpened);
      await pumpEventQueue();
      expect(
        calls.map((c) => c.method),
        containsAllInOrder(['setup', 'reset', 'enable', 'capture']),
      );
    });

    test('saying yes twice starts it once', () async {
      final usage = PostHogUsageData('phc_test');
      await usage.setEnabled(enabled: true);
      await usage.setEnabled(enabled: true);
      expect(calls.where((c) => c.method == 'setup'), hasLength(1));
    });

    test('everything PostHog collects by itself is off', () {
      final c = PostHogUsageData.config('phc_test');
      expect(c.host, 'https://eu.i.posthog.com');
      expect(c.personProfiles, PostHogPersonProfiles.never);
      expect(c.disableGeoIp, isTrue);
      expect(c.captureApplicationLifecycleEvents, isFalse);
      expect(c.sessionReplay, isFalse);
      expect(c.surveys, isFalse);
      expect(c.preloadFeatureFlags, isFalse);
      expect(c.errorTrackingConfig.captureFlutterErrors, isFalse);
      expect(c.errorTrackingConfig.captureNativeExceptions, isFalse);
    });
  });

  test('a recording is counted by its rough length', () {
    expect(
      UsageEvent.recordingSaved(
        const Duration(minutes: 7, seconds: 12),
        video: false,
      ).details,
      {'length': '5-15 min', 'video': false},
    );
  });

  group('where the question comes up', () {
    String? go(
      String location, {
      bool done = true,
      bool signedIn = true,
      bool ask = true,
      String? mode,
    }) => entryRedirect(
      location: location,
      onboardingDone: done,
      signedIn: signedIn,
      accountsAvailable: true,
      askUsage: ask,
      authMode: mode,
    );

    test('after setup, and once for people already in the app', () {
      expect(go('/onboarding', done: false, signedIn: false), isNull);
      expect(
        go('/auth', signedIn: false, mode: 'signup'),
        '/usage?mode=signup',
      );
      expect(go('/'), '/usage');
      expect(go('/usage'), isNull);
    });

    test('never before a one-tap recording or an opened reminder', () {
      expect(go('/record'), isNull);
      expect(go('/recording/1'), isNull);
      expect(go('/legal/privacy'), isNull);
    });

    test('not again once answered', () {
      expect(go('/', ask: false), isNull);
      expect(go('/usage', ask: false), '/');
      expect(go('/usage', ask: false, signedIn: false), '/auth?mode=login');
    });
  });

  group('in the app', () {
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

    testWidgets('yes is remembered and starts sharing', (tester) async {
      fakes = Fakes()..usage.isSupported = true;
      await pumpApp(tester);
      expect(find.text('Help improve Convora?'), findsOneWidget);
      await tester.tap(find.text('Yes, share'));
      await tester.pumpAndSettle();
      expect(find.text('Help improve Convora?'), findsNothing);
      expect(fakes.settings.saved.shareUsage, isTrue);
      expect(fakes.usage.enabled, isTrue);
    });

    testWidgets('no is remembered and starts nothing', (tester) async {
      fakes = Fakes()..usage.isSupported = true;
      await pumpApp(tester);
      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();
      expect(find.text('Help improve Convora?'), findsNothing);
      expect(fakes.settings.saved.shareUsage, isFalse);
      expect(fakes.usage.enabled, isNull);
    });

    testWidgets('someone signing up goes on to that', (tester) async {
      fakes = Fakes(signedIn: false)..usage.isSupported = true;
      await pumpApp(tester);
      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
    });

    testWidgets('Settings turns it off again', (tester) async {
      fakes = Fakes()..usage.isSupported = true;
      fakes.settings.saved = fakes.settings.saved.copyWith(shareUsage: true);
      await pumpApp(tester, height: 3600);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share usage data'));
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.shareUsage, isFalse);
      expect(fakes.usage.enabled, isFalse);
    });

    testWidgets('builds without it have no question and no switch', (
      tester,
    ) async {
      fakes = Fakes();
      await pumpApp(tester, height: 3600);
      expect(find.text('Help improve Convora?'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Share usage data'), findsNothing);
    });

    testWidgets('the question fits large text in Urdu', (tester) async {
      fakes = Fakes()..usage.isSupported = true;
      fakes.settings.saved = fakes.settings.saved.copyWith(
        appLanguage: AppLanguage.urdu,
      );
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('نہیں شکریہ'), findsOneWidget);
    });
  });
}
