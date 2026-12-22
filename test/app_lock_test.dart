import 'package:convora/app.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/features/lock/app_lock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;

  setUp(() => fakes = Fakes());

  Future<void> pumpApp(WidgetTester tester, {bool lock = true}) async {
    tester.view.physicalSize = const Size(390, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    fakes.settings.saved = AppSettings(onboardingDone: true, appLock: lock);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> away(WidgetTester tester, Duration time) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    fakes.clock.advance(time);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  final locked = find.text('Convora is locked');

  testWidgets('off: no lock and no prompt', (tester) async {
    await pumpApp(tester, lock: false);
    expect(locked, findsNothing);
    expect(fakes.deviceAuth.reasons, isEmpty);
  });

  testWidgets('on: asks at launch and opens on success', (tester) async {
    await pumpApp(tester);
    expect(fakes.deviceAuth.reasons, ['Unlock Convora']);
    expect(locked, findsNothing);
  });

  testWidgets('a failed unlock stays locked, with nothing showing', (
    tester,
  ) async {
    fakes.deviceAuth.results.add(AuthResult.failed);
    await pumpApp(tester);
    expect(locked, findsOneWidget);
    // The app underneath is neither visible nor read out.
    expect(find.bySemanticsLabel('History'), findsNothing);

    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(locked, findsNothing);
    expect(fakes.deviceAuth.reasons, hasLength(2));
  });

  testWidgets('a phone with no screen lock left lets the user in', (
    tester,
  ) async {
    fakes.deviceAuth.results.add(AuthResult.unavailable);
    await pumpApp(tester);
    expect(locked, findsNothing);
  });

  testWidgets('locks again after 30 seconds away, not after a quick switch', (
    tester,
  ) async {
    await pumpApp(tester);
    await away(tester, const Duration(seconds: 10));
    expect(fakes.deviceAuth.reasons, hasLength(1));

    fakes.deviceAuth.results.add(AuthResult.failed);
    await away(tester, const Duration(minutes: 2));
    expect(locked, findsOneWidget);
    expect(fakes.deviceAuth.reasons, hasLength(2));
  });

  testWidgets('the screens open underneath come back after unlocking', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    fakes.deviceAuth.results.add(AuthResult.failed);
    await away(tester, const Duration(minutes: 5));
    expect(locked, findsOneWidget);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('App lock'), findsOneWidget);
  });

  group('Settings switch', () {
    Future<void> openSettings(WidgetTester tester) async {
      await pumpApp(tester, lock: false);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
    }

    bool lockOn(WidgetTester tester) => tester
        .widget<GlassSwitchTile>(
          find.widgetWithText(GlassSwitchTile, 'App lock'),
        )
        .value;

    testWidgets('turning it on needs an unlock first', (tester) async {
      await openSettings(tester);
      fakes.deviceAuth.results.add(AuthResult.failed);
      await tester.tap(find.text('App lock'));
      await tester.pumpAndSettle();
      expect(lockOn(tester), isFalse);

      await tester.tap(find.text('App lock'));
      await tester.pumpAndSettle();
      expect(lockOn(tester), isTrue);
      expect(fakes.settings.saved.appLock, isTrue);
      expect(
        fakes.deviceAuth.reasons.last,
        "Confirm it's you to turn on the app lock",
      );

      await tester.tap(find.text('App lock'));
      await tester.pumpAndSettle();
      expect(lockOn(tester), isFalse);
    });

    testWidgets('without a screen lock it says so', (tester) async {
      await openSettings(tester);
      fakes.deviceAuth.available = false;
      await tester.tap(find.text('App lock'));
      await tester.pumpAndSettle();
      expect(find.text('Set a screen lock on your phone first.'), findsOne);
      expect(lockOn(tester), isFalse);
    });
  });
}
