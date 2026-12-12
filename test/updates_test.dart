import 'dart:io';

import 'package:convora/app.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/updates/updates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Map<String, Object?> githubRelease({
  String tag = 'v1.4.2-build.35',
  String asset = 'convora.apk',
  String url =
      'https://github.com/o/r/releases/download/v1.4.2-build.35/convora.apk',
}) => {
  'tag_name': tag,
  'name': 'Convora 1.4.2 (build 35)',
  'assets': [
    {
      'name': 'convora.aab',
      'size': 1,
      'browser_download_url': 'https://x/convora.aab',
    },
    {'name': asset, 'size': 75861269, 'browser_download_url': url},
  ],
};

final release35 = AppRelease(
  version: '1.4.2',
  build: 35,
  apkUrl: Uri.parse('https://example.com/convora.apk'),
  apkSize: 75861269,
);

void main() {
  late Fakes fakes;

  setUp(
    () => fakes = Fakes()
      ..selfUpdate = true
      ..updates.release = release35,
  );

  group('parseRelease', () {
    test('reads the version, build and APK', () {
      final release = parseRelease(githubRelease())!;
      expect(release.version, '1.4.2');
      expect(release.build, 35);
      expect(release.apkSize, 75861269);
      expect(release.apkUrl.path, endsWith('/convora.apk'));
    });

    test("ignores anything that isn't a Convora build with an APK", () {
      expect(parseRelease(githubRelease(tag: 'nightly')), isNull);
      expect(parseRelease(githubRelease(asset: 'other.apk')), isNull);
      expect(parseRelease(githubRelease(url: 'http://insecure/x.apk')), isNull);
      expect(parseRelease('nope'), isNull);
      expect(parseRelease(const <String, Object?>{}), isNull);
    });
  });

  group('controller', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
    });

    UpdateController ctrl() =>
        container.read(updateControllerProvider.notifier);
    UpdateState state() => container.read(updateControllerProvider);

    test('a newer build is offered', () async {
      expect(await ctrl().check(), release35);
      expect(state(), isA<UpdateAvailable>());
      expect(container.read(settingsProvider).lastUpdateCheck, fakes.clock.now);
    });

    test('the same or an older build is up to date', () async {
      fakes.build = 35;
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      expect(await ctrl().check(), isNull);
      expect(state(), isA<UpdateUpToDate>());
    });

    test('no release counts as up to date', () async {
      fakes.updates.release = null;
      expect(await ctrl().check(), isNull);
      expect(state(), isA<UpdateUpToDate>());
    });

    test('an unreachable GitHub is reported', () async {
      fakes.updates.error = const SocketException('offline');
      expect(await ctrl().check(), isNull);
      expect(state(), isA<UpdateCheckFailed>());
    });

    test('quiet checks run at most once a day', () async {
      expect(await ctrl().checkQuietly(), release35);
      expect(await ctrl().checkQuietly(), isNull);
      expect(fakes.updates.checks, 1);
      fakes.clock.advance(const Duration(hours: 24));
      expect(await ctrl().checkQuietly(), release35);
      expect(fakes.updates.checks, 2);
    });

    test("install downloads, then opens Android's installer", () async {
      await ctrl().check();
      expect(await ctrl().install(), InstallOutcome.started);
      expect(fakes.updates.downloads, [release35]);
      expect(fakes.installer.calls, ['install /cache/updates/update.apk']);
      expect(state(), isA<UpdateAvailable>());
    });

    test('without permission to install, nothing downloads', () async {
      fakes.installer.allowed = false;
      await ctrl().check();
      expect(await ctrl().install(), InstallOutcome.needsPermission);
      expect(fakes.updates.downloads, isEmpty);
    });

    test('a failed download is reported and can be retried', () async {
      fakes.updates.downloadError = const HttpException('cut off');
      await ctrl().check();
      expect(await ctrl().install(), InstallOutcome.failed);
      expect(state(), isA<UpdateAvailable>());
      expect(fakes.installer.calls, isEmpty);
    });

    test('does nothing in the Play build', () async {
      fakes.selfUpdate = false;
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      expect(await ctrl().check(), isNull);
      expect(await ctrl().checkQuietly(), isNull);
      expect(fakes.updates.checks, 0);
    });
  });

  test('the last check survives a save and load', () {
    final at = DateTime(2026, 12, 12, 9);
    final settings = AppSettings(lastUpdateCheck: at);
    expect(AppSettings.fromJson(settings.toJson()).lastUpdateCheck, at);
  });

  group('app', () {
    Future<void> scrollToAbout(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Open-source licences'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
    }

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('offers a newer build when the app opens', (tester) async {
      await pumpApp(tester);
      expect(find.text('Update available'), findsOneWidget);
      expect(find.textContaining('Convora 1.4.2 (build 35)'), findsOneWidget);

      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(fakes.installer.calls, ['install /cache/updates/update.apk']);
    });

    testWidgets('Later dismisses it until tomorrow', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(fakes.installer.calls, isEmpty);
    });

    testWidgets('no dialog when up to date or checked today', (tester) async {
      fakes.settings.saved = AppSettings(
        onboardingDone: true,
        lastUpdateCheck: fakes.clock.now.subtract(const Duration(hours: 2)),
      );
      await pumpApp(tester);
      expect(find.text('Update available'), findsNothing);
      expect(fakes.updates.checks, 0);
    });

    testWidgets('asks to allow installing when Android needs it', (
      tester,
    ) async {
      fakes.installer.allowed = false;
      await pumpApp(tester);
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(find.text('Allow Convora to install updates'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(fakes.installer.calls, ['settings']);
    });

    testWidgets('Settings checks on demand and shows the build', (
      tester,
    ) async {
      fakes.updates.release = null;
      await pumpApp(tester);
      await scrollToAbout(tester);
      expect(find.text('Check for updates'), findsOneWidget);

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('You’re up to date'), findsOneWidget);

      fakes.updates.release = release35;
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update available: 1.4.2'), findsOneWidget);
    });

    testWidgets('the Play build has no update option', (tester) async {
      fakes.selfUpdate = false;
      await pumpApp(tester);
      expect(find.text('Update available'), findsNothing);
      await scrollToAbout(tester);
      expect(find.text('Privacy Policy'), findsWidgets);
      expect(find.text('Check for updates'), findsNothing);
      expect(fakes.updates.checks, 0);
    });
  });
}
