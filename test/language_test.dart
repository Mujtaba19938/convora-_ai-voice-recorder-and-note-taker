import 'dart:convert';
import 'dart:io';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('AppSettings languages', () {
    test('round-trip through JSON', () {
      const s = AppSettings(
        appLanguage: AppLanguage.urdu,
        spokenLanguage: SpokenLanguage.arabic,
      );
      final back = AppSettings.fromJson(s.toJson());
      expect(back.appLanguage, AppLanguage.urdu);
      expect(back.spokenLanguage, SpokenLanguage.arabic);
    });

    test('default to the phone language and detection', () {
      final s = AppSettings.fromJson(const {'appLanguage': 'klingon'});
      expect(s.appLanguage, AppLanguage.system);
      expect(s.spokenLanguage, SpokenLanguage.auto);
      expect(SpokenLanguage.auto.code, isNull);
      expect(SpokenLanguage.urdu.code, 'ur');
    });
  });

  group('translations', () {
    Map<String, Object?> arb(String locale) =>
        jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
            as Map<String, Object?>;

    final english = arb('en');
    final keys = english.keys.where((k) => !k.startsWith('@')).toList();

    for (final locale in ['ur', 'ar']) {
      test('$locale has every string, with its placeholders', () {
        final other = arb(locale);
        for (final key in keys) {
          expect(other[key], isA<String>(), reason: '$locale is missing $key');
          final meta = english['@$key'] as Map<String, Object?>?;
          final placeholders =
              (meta?['placeholders'] as Map<String, Object?>?)?.keys ??
              const <String>[];
          for (final p in placeholders) {
            expect(
              other[key]! as String,
              contains('{$p'),
              reason: '$locale $key lacks {$p}',
            );
          }
        }
      });
    }

    test('AI failures read in the chosen language', () {
      final ur = lookupAppLocalizations(const Locale('ur'));
      final en = lookupAppLocalizations(const Locale('en'));
      expect(const AiNetworkFailure().localized(ur), ur.errNetwork);
      const server = AiServerFailure('Summary failed.', code: 'ai_failed');
      expect(server.localized(en), 'Summary failed.');
      expect(server.localized(ur), ur.errAiFailed);
    });
  });

  group('app language', () {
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

    TextDirection direction(WidgetTester tester) =>
        Directionality.of(tester.element(find.byType(AppShell).first));

    testWidgets('English by default, left to right', (tester) async {
      await pumpApp(tester);
      expect(find.text('Good evening,'), findsOneWidget);
      expect(direction(tester), TextDirection.ltr);
    });

    testWidgets('a saved Arabic choice opens right to left', (tester) async {
      fakes.settings.saved = const AppSettings(
        onboardingDone: true,
        appLanguage: AppLanguage.arabic,
      );
      await pumpApp(tester);
      expect(find.text('مساء الخير،'), findsOneWidget);
      expect(direction(tester), TextDirection.rtl);
    });

    testWidgets('picking Urdu in Settings switches the app', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('App language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اردو'));
      await tester.pumpAndSettle();

      expect(fakes.settings.saved.appLanguage, AppLanguage.urdu);
      expect(direction(tester), TextDirection.rtl);
      expect(find.text('ایپ کی زبان'), findsOneWidget);
      expect(find.bySemanticsLabel('ترتیبات'), findsWidgets);

      // And back to English.
      await tester.tap(find.text('ایپ کی زبان'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(direction(tester), TextDirection.ltr);
      expect(find.text('App language'), findsOneWidget);
    });

    testWidgets('picking a spoken language saves it', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Language you speak'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Language you speak'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();

      expect(fakes.settings.saved.spokenLanguage, SpokenLanguage.arabic);
      // The app itself stays in English.
      expect(direction(tester), TextDirection.ltr);
    });
  });

  group('spoken language reaches transcription', () {
    test('the processor passes the chosen language', () async {
      final fakes = Fakes();
      fakes.settings.saved = const AppSettings(
        onboardingDone: true,
        spokenLanguage: SpokenLanguage.urdu,
      );
      final container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      await pumpEventQueue();
      final id = container
          .read(recordingsProvider.notifier)
          .add(
            name: 'Note',
            duration: const Duration(seconds: 5),
            filePath: '/a.m4a',
          );

      await container.read(aiProcessorProvider.notifier).process(id);

      expect(fakes.ai.transcribeLanguages, ['ur']);
    });

    test('auto sends no language', () async {
      final fakes = Fakes();
      final container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      await pumpEventQueue();
      final id = container
          .read(recordingsProvider.notifier)
          .add(
            name: 'Note',
            duration: const Duration(seconds: 5),
            filePath: '/a.m4a',
          );

      await container.read(aiProcessorProvider.notifier).process(id);

      expect(fakes.ai.transcribeLanguages, [null]);
    });

    test('HttpAiService sends the language and purpose form fields', () async {
      final dir = await Directory.systemTemp.createTemp('convora');
      addTearDown(() => dir.delete(recursive: true));
      final audio = File('${dir.path}/a.m4a')..writeAsBytesSync([1, 2, 3]);
      final bodies = <String>[];
      final service = HttpAiService(
        baseUrl: 'https://example.test',
        apiKey: 'pk',
        client: MockClient((request) async {
          bodies.add(latin1.decode(request.bodyBytes));
          return http.Response.bytes(
            utf8.encode(jsonEncode({'text': 'سلام'})),
            200,
          );
        }),
      );

      expect(
        (await service.transcribe(audio.path, language: 'ur')).text,
        'سلام',
      );
      await service.transcribe(audio.path);
      await service.transcribe(audio.path, question: true);

      expect(bodies[0], contains('name="language"\r\n\r\nur\r\n'));
      expect(bodies[1], isNot(contains('name="language"')));
      // Only a question spoken in the chat says so: it's counted differently.
      expect(bodies[1], isNot(contains('name="purpose"')));
      expect(bodies[2], contains('name="purpose"\r\n\r\nchat\r\n'));
    });
  });
}
