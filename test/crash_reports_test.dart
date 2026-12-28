import 'package:convora/app.dart';
import 'package:convora/core/crash_reports.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('describeError', () {
    test('never quotes the text an error was working on', () {
      const secret = 'The client agreed to pay on Friday';
      for (final error in <Object>[
        const FormatException('Unexpected character', secret),
        Exception(secret),
        ArgumentError.value(secret),
        PlatformException(code: 'read_failed', message: secret),
        secret,
      ]) {
        expect(describeError(error), isNot(contains('client')));
      }
      expect(
        describeError(const FormatException('x', secret)),
        'FormatException',
      );
      expect(
        describeError(PlatformException(code: 'read_failed')),
        'PlatformException(read_failed)',
      );
    });

    test("keeps Flutter's and Dart's own messages", () {
      expect(describeError(StateError('No element')), contains('No element'));
      expect(
        describeError(FlutterError('setState() called after dispose()\nMore')),
        'setState() called after dispose()',
      );
    });
  });

  test('uncaught errors are reported and still reach the log', () {
    final oldFlutter = FlutterError.onError;
    final oldPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = oldFlutter;
      PlatformDispatcher.instance.onError = oldPlatform;
    });
    final logged = <Object>[];
    FlutterError.onError = (d) => logged.add(d.exception);
    final reporter = FakeCrashReporter();
    reportUncaughtErrors(reporter);

    FlutterError.onError!(const FlutterErrorDetails(exception: 'build'));
    FlutterError.onError!(
      const FlutterErrorDetails(exception: 'quiet', silent: true),
    );
    final handled = PlatformDispatcher.instance.onError!(
      'async',
      StackTrace.empty,
    );

    expect(logged, ['build', 'quiet']);
    expect(handled, isFalse);
    expect(reporter.records, [
      (error: 'build', fatal: true),
      (error: 'async', fatal: false),
    ]);
  });

  test('the choice is on at first, saved, and kept when signing up again', () {
    expect(AppSettings.fromJson(const {}).crashReports, isTrue);
    final off = const AppSettings().copyWith(crashReports: false);
    expect(AppSettings.fromJson(off.toJson()).crashReports, isFalse);
  });

  Future<void> openSettings(WidgetTester tester, Fakes fakes) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('App lock'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Settings turns reports off', (tester) async {
    final fakes = Fakes();
    await openSettings(tester, fakes);
    final tile = find.widgetWithText(SwitchListTile, 'Send crash reports');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(fakes.crashes.enabled, isFalse);
    expect(fakes.settings.saved.crashReports, isFalse);
  });

  testWidgets('the switch is hidden in builds without reports', (tester) async {
    final fakes = Fakes()..crashes.isSupported = false;
    await openSettings(tester, fakes);
    expect(find.text('Send crash reports'), findsNothing);
  });
}
