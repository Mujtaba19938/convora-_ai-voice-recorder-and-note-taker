import 'dart:async';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/library/recording_detail_screen.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording ready(String id) => Recording(
  id: id,
  name: 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: DateTime(2026, 12, 8, 20),
  transcript: 'Hello',
  summary: const AiSummary(title: 'Hello', overview: 'Hi'),
  aiStatus: AiStatus.done,
  filePath: '/fake/$id.m4a',
);

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  setUp(() => fakes = Fakes());

  Future<void> pumpApp(WidgetTester tester, String tab) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(ConvoraApp)),
    );
    await tester.tap(find.bySemanticsLabel(tab).first);
    await tester.pumpAndSettle();
  }

  Future<void> tapPlus(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Add a voice note, photos or files'));
    await tester.pumpAndSettle();
  }

  group('AI chat', () {
    testWidgets('a voice note from Files is transcribed, then asked about', (
      tester,
    ) async {
      // Transcribed even with automatic processing off.
      fakes.settings.saved = fakes.settings.saved.copyWith(autoProcess: false);
      fakes.store.saved = [ready('old')];
      fakes.audioFiles.next = const [
        SharedFile('/storage/WhatsApp/PTT-20261208-WA0001.opus'),
      ];
      final gate = fakes.ai.gate = Completer<void>();
      await pumpApp(tester, 'AI');

      await tapPlus(tester);
      await tester.tap(find.text('Voice note, audio or video file'));
      // The transcribing spinner turns until the AI answers.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(fakes.audioFiles.asks, 1);
      expect(fakes.store.copies.single.$2, '/imported/1.ogg');
      expect(find.text('Voice note added. Transcribing…'), findsOneWidget);
      expect(find.textContaining('Transcribing Voice note'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(fakes.ai.calls.first, 'transcribe:/imported/1.ogg');
      final id = container
          .read(recordingsProvider)
          .firstWhere((r) => r.id != 'old')
          .id;
      expect(container.read(chatProvider).scopeId, id);
      expect(
        find.text('Ready. Ask anything about this voice note.'),
        findsOneWidget,
      );
      expect(find.textContaining('Transcribing Voice note'), findsNothing);
    });

    testWidgets('a video sent in the chat shows in the chat at once, '
        'and in History too', (tester) async {
      fakes.store.saved = [ready('old')];
      fakes.audioFiles.next = const [
        SharedFile('/storage/DCIM/lecture.mp4', mimeType: 'video/mp4'),
      ];
      final gate = fakes.ai.gate = Completer<void>();
      await pumpApp(tester, 'AI');

      await tapPlus(tester);
      await tester.tap(find.text('Voice note, audio or video file'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // In the conversation while it's still being transcribed.
      expect(find.text('Video · Dec 8'), findsOneWidget);
      expect(find.textContaining('Transcribing Video'), findsOneWidget);
      expect(find.text('Video added. Transcribing…'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      final video = container
          .read(recordingsProvider)
          .firstWhere((r) => r.video);
      expect(container.read(chatProvider).scopeId, video.id);
      // The upload is a message of the user's with no text, which the
      // server leaves out.
      final upload = container.read(chatProvider).messages.single;
      expect(upload.isUser, isTrue);
      expect(upload.text, isEmpty);
      expect(upload.files, ['Video · Dec 8']);

      // Asking about it sends the question, with the video's stills.
      await tester.enterText(find.byType(TextField), 'What was on the slides?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      final asked = fakes.ai.chatRequests.single;
      expect(asked.focused, isTrue);
      expect(asked.frames, isNotEmpty);
      expect(asked.messages.last.text, 'What was on the slides?');

      // And it's in History as well.
      // A touch brings back the tab bar, away since the answer.
      await tester.tap(find.text('What was on the slides?'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History').first);
      await tester.pumpAndSettle();
      expect(find.text(video.displayTitle), findsWidgets);
    });

    test('retry asks the last question again, past an upload', () async {
      final container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      final chat = container.read(chatProvider.notifier);
      fakes.store.saved = [ready('a')];
      container.read(recordingsProvider);
      await pumpEventQueue();
      fakes.ai.chatError = const AiNetworkFailure();
      chat
        ..send('Key notes?')
        ..addUpload('Video · Dec 8');
      for (var i = 0; i < 10; i++) {
        await pumpEventQueue();
      }
      expect(container.read(chatProvider).error, isNotNull);
      chat.retry();
      for (var i = 0; i < 10; i++) {
        await pumpEventQueue();
      }
      final messages = container.read(chatProvider).messages;
      expect(
        [
          for (final m in messages)
            if (m.isUser) 'you:${m.text}' else 'ai',
        ],
        ['you:', 'you:Key notes?', 'ai'],
      );
      expect(fakes.ai.chatRequests.last.messages.last.text, 'Key notes?');
    });

    testWidgets('with nothing recorded, "+" goes straight to Files', (
      tester,
    ) async {
      fakes.audioFiles.next = const [SharedFile('/downloads/lecture.mp3')];
      await pumpApp(tester, 'AI');

      expect(find.text('Add a voice note'), findsOneWidget);
      await tapPlus(tester);

      expect(fakes.audioFiles.asks, 1);
      expect(fakes.store.copies.single.$2, '/imported/1.mp3');
    });

    testWidgets('the empty chat button adds a voice note too', (tester) async {
      fakes.audioFiles.next = const [SharedFile('/downloads/memo.m4a')];
      await pumpApp(tester, 'AI');
      await tester.tap(find.text('Add a voice note'));
      await tester.pumpAndSettle();
      expect(fakes.store.copies.single.$2, '/imported/1.m4a');
    });

    testWidgets('a file that is not audio is refused', (tester) async {
      fakes.audioFiles.next = const [SharedFile('/downloads/notes.pdf')];
      await pumpApp(tester, 'AI');
      await tapPlus(tester);

      expect(fakes.store.copies, isEmpty);
      expect(container.read(recordingsProvider), isEmpty);
      expect(
        find.text(
          "That isn't an audio or video file. "
          'Pick a voice note, audio or video file.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('several files become several recordings', (tester) async {
      fakes.audioFiles.next = const [
        SharedFile('/f/a.opus'),
        SharedFile('/f/b.wav'),
      ];
      await pumpApp(tester, 'AI');
      await tapPlus(tester);
      expect(container.read(recordingsProvider), hasLength(2));
    });

    testWidgets('photos still go through the same "+"', (tester) async {
      fakes.store.saved = [ready('r1')];
      await pumpApp(tester, 'AI');
      await tapPlus(tester);
      await tester.tap(find.text('Photos and screenshots'));
      await tester.pumpAndSettle();
      expect(fakes.picker.asked.single.name, 'photos');
      expect(fakes.audioFiles.asks, 0);
    });
  });

  testWidgets('History "+" adds a voice note and opens it', (tester) async {
    fakes.store.saved = [ready('r1')];
    fakes.audioFiles.next = const [SharedFile('/f/PTT-1.opus')];
    await pumpApp(tester, 'History');
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a voice note or video from Files'));
    await tester.pumpAndSettle();

    expect(fakes.store.copies.single.$2, '/imported/1.ogg');
    expect(find.byType(RecordingDetailScreen), findsOneWidget);
  });
}
