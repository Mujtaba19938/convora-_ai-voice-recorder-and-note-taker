import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  AiProcessor processor() => container.read(aiProcessorProvider.notifier);

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
  });

  String addOne() => repo().add(
    name: 'Standup',
    duration: const Duration(minutes: 3),
    filePath: '/a.m4a',
  );

  group('transcript writing', () {
    test('as spoken: no rewrite', () async {
      final id = addOne();
      await processor().process(id);
      expect(fakes.ai.calls, ['transcribe:/a.m4a', 'summarize']);
      expect(repo().byId(id)!.originalTranscript, isNull);
    });

    test(
      'Roman Urdu: rewrites, keeps the original, summarizes the rewrite',
      () async {
        container
            .read(settingsProvider.notifier)
            .setTranscriptScript(TranscriptScript.romanUrdu);
        final id = addOne();
        await processor().process(id);

        expect(fakes.ai.calls, [
          'transcribe:/a.m4a',
          'rewrite:roman_urdu',
          'summarize',
        ]);
        final r = repo().byId(id)!;
        expect(r.originalTranscript, 'We agreed to ship the beta on Friday.');
        expect(r.transcript, '[roman_urdu] ${r.originalTranscript}');
        expect(fakes.ai.summarized.single, r.transcript);
        expect(r.aiStatus, AiStatus.done);
      },
    );

    test('a failed rewrite keeps the original and still summarizes', () async {
      container
          .read(settingsProvider.notifier)
          .setTranscriptScript(TranscriptScript.urdu);
      fakes.ai.rewriteError = const AiNetworkFailure();
      final id = addOne();
      await processor().process(id);

      final r = repo().byId(id)!;
      expect(r.transcript, 'We agreed to ship the beta on Friday.');
      expect(r.originalTranscript, isNull);
      expect(r.aiStatus, AiStatus.done);
      expect(fakes.ai.summarized.single, r.transcript);
    });

    test(
      'auto-detect sends no language, so the server can fix Hindi',
      () async {
        await processor().process(addOne());
        expect(fakes.ai.transcribeLanguages, [null]);
      },
    );

    test('transcribe again redoes the transcript and summary', () async {
      final id = addOne();
      await processor().process(id);
      container
          .read(settingsProvider.notifier)
          .setTranscriptScript(TranscriptScript.english);
      fakes.ai.transcript = 'Kal beta launch karenge.';

      await processor().redo(id);
      final r = repo().byId(id)!;
      expect(r.originalTranscript, 'Kal beta launch karenge.');
      expect(r.transcript, '[english] Kal beta launch karenge.');
      expect(
        fakes.ai.calls.where((c) => c.startsWith('transcribe')),
        hasLength(2),
      );
    });

    test('the setting is saved', () async {
      container
          .read(settingsProvider.notifier)
          .setTranscriptScript(TranscriptScript.romanUrdu);
      await pumpEventQueue();
      expect(fakes.settings.saved.transcriptScript, TranscriptScript.romanUrdu);
    });
  });

  group('shared audio', () {
    test('a WhatsApp .opus voice note becomes an .ogg recording', () async {
      final result = await container
          .read(audioImporterProvider)
          .import(
            const SharedFile(
              '/cache/PTT-20261210-WA0003.opus',
              mimeType: 'audio/ogg',
            ),
          );
      final id = (result as Imported).id;
      final r = repo().byId(id)!;
      expect(r.filePath, '/imported/1.ogg');
      expect(fakes.store.copies.single, (
        '/cache/PTT-20261210-WA0003.opus',
        '/imported/1.ogg',
      ));
      expect(r.duration, const Duration(seconds: 42));
      expect(r.name, 'Voice note · Dec 8');
      await pumpEventQueue();
      expect(fakes.ai.calls.first, 'transcribe:/imported/1.ogg');
    });

    test('a file with no extension is read by its type', () {
      expect(
        importExtension(const SharedFile('/c/x', mimeType: 'audio/mpeg')),
        'mp3',
      );
      expect(importExtension(const SharedFile('/c/a.M4A')), 'm4a');
    });

    test('non-audio is refused', () async {
      final result = await container
          .read(audioImporterProvider)
          .import(const SharedFile('/c/doc.pdf', mimeType: 'application/pdf'));
      expect(result, isA<ImportUnsupported>());
      expect(container.read(recordingsProvider), isEmpty);
    });

    testWidgets('opening the app with a shared voice note opens it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fakes.inbox.initialFiles = const [
        SharedFile('/cache/PTT-1.opus', mimeType: 'audio/ogg'),
      ];
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Voice note · Dec 8'), findsOneWidget);
      expect(find.text('Voice note added. Transcribing…'), findsOneWidget);
      expect(fakes.inbox.doneCalls, 1);

      // A share while the app is open is picked up too.
      await tester.pageBack();
      await tester.pumpAndSettle();
      fakes.inbox.share(const [SharedFile('/cache/song.mp3')]);
      await tester.pumpAndSettle();
      expect(fakes.store.copies.map((c) => c.$2), [
        '/imported/1.ogg',
        '/imported/2.mp3',
      ]);
    });

    testWidgets('a signed-out share waits until sign-in', (tester) async {
      fakes = Fakes(signedIn: false);
      fakes.inbox.initialFiles = const [SharedFile('/cache/PTT-1.opus')];
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      expect(fakes.store.copies, isEmpty);
      expect(fakes.inbox.doneCalls, 0);
    });
  });
}
