import 'dart:convert';
import 'dart:typed_data';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/styled_notes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording rec(String id, String name, {String? transcript = 'Hello there.'}) =>
    Recording(
      id: id,
      name: name,
      duration: const Duration(minutes: 3),
      createdAt: DateTime(2026, 12, 9, 10),
      transcript: transcript,
      summary: AiSummary(title: '$name plan', overview: 'About $name.'),
      aiStatus: AiStatus.done,
    );

PickedFile file(String name, [int size = 10]) =>
    (name: name, bytes: Uint8List.fromList(List.filled(size, 7)));

final attachment = Attachment(
  id: 'a1',
  name: 'slide.png',
  kind: AttachmentKind.image,
  mediaType: 'image/png',
  file: 'file0.png',
  bytes: 10,
  addedAt: DateTime(2026, 12, 9, 11),
);

void main() {
  late Fakes fakes;

  setUp(() {
    fakes = Fakes();
    fakes.store.saved = [rec('2', 'Standup'), rec('1', 'Lecture')];
  });

  group('Attachment', () {
    test('survives JSON and stays out of the backup', () {
      expect(Attachment.fromJson(attachment.toJson()), attachment);
      expect(Attachment.fromJson({'id': 'x'}), isNull);
      final r = rec('1', 'Lecture').copyWith(attachments: [attachment]);
      final back = Recording.fromJson(
        jsonDecode(jsonEncode(r.toJson())) as Map<String, Object?>,
      );
      expect(back.attachments, [attachment]);
      expect(r.toCloudJson().containsKey('attachments'), isFalse);
      expect(rec('1', 'x').toJson().containsKey('attachments'), isFalse);
    });

    test('kinds come from the file name', () {
      expect(attachmentType('Board.JPG')?.mediaType, 'image/jpeg');
      expect(attachmentType('notes.pdf')?.kind, AttachmentKind.pdf);
      expect(attachmentType('agenda.md')?.kind, AttachmentKind.text);
      expect(attachmentType('report.docx'), isNull);
      expect(attachmentType('noext'), isNull);
    });

    test('chat messages keep the names of files sent with them', () {
      final m = ChatMessage(
        role: ChatRole.user,
        text: 'What is on the slide?',
        at: DateTime(2026, 12, 9),
        files: const ['slide.png'],
      );
      expect(ChatMessage.fromJson(m.toJson()), m);
    });
  });

  group('Attaching', () {
    late ProviderContainer container;

    Future<RecordingsRepository> repo() async {
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      final repo = container.read(recordingsProvider.notifier);
      await repo.ready;
      return repo;
    }

    test('keeps files it can read and skips the rest', () async {
      final r = await repo();
      final result = await r.attach('1', [
        file('slide.png'),
        file('report.docx'),
        file('huge.pdf', 10 * 1024 * 1024 + 1),
        file('empty.txt', 0),
        file('agenda.txt'),
      ]);
      expect(result.skipped, 3);
      expect(
        [for (final a in result.added) a.name],
        ['slide.png', 'agenda.txt'],
      );
      final kept = r.byId('1')!.attachments;
      expect(
        [for (final a in kept) a.kind],
        [AttachmentKind.image, AttachmentKind.text],
      );
      expect(fakes.files.files.keys, [for (final a in kept) a.file]);
    });

    test('a recording holds at most ten files', () async {
      final r = await repo();
      await r.attach('1', [for (var i = 0; i < 8; i++) file('p$i.jpg')]);
      final result = await r.attach('1', [
        for (var i = 0; i < 4; i++) file('q$i.jpg'),
      ]);
      expect(result.added, hasLength(2));
      expect(r.byId('1')!.attachments, hasLength(maxAttachments));
    });

    test('on Free and Pro a recording holds three files', () async {
      fakes.billing.plan = PlanInfo(
        plan: Plan.pro,
        limits: PlanLimits.of(Plan.pro),
      );
      final r = await repo();
      await container.read(planProvider.future);
      final result = await r.attach('1', [
        for (var i = 0; i < 5; i++) file('p$i.jpg'),
      ]);
      expect(result.added, hasLength(3));
      expect(result.skipped, 2);
    });

    test('removing a file or its recording deletes the file', () async {
      final r = await repo();
      final added = (await r.attach('1', [file('a.png'), file('b.png')])).added;
      r.detach('1', added.first.id);
      await r.flush();
      expect(r.byId('1')!.attachments, [added.last]);
      expect(fakes.files.files.keys, [added.last.file]);

      r.remove('1');
      await r.flush();
      await pumpEventQueue();
      expect(fakes.files.files, isEmpty);
    });

    test('the files go to the AI for notes', () async {
      final r = await repo();
      await r.attach('1', [file('slide.png')]);
      await container
          .read(noteMakerProvider.notifier)
          .make('1', NoteStyle.lecture);
      final sent = fakes.ai.noteRequests.single.files.single;
      expect(sent.name, 'slide.png');
      expect(sent.mediaType, 'image/png');
      expect(sent.bytes, hasLength(10));
    });
  });

  group('Chat input', () {
    Future<void> openChat(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('AI'));
      await tester.pumpAndSettle();
    }

    testWidgets('+ adds a photo to a recording and asks about it', (
      tester,
    ) async {
      fakes.picker.next = [file('whiteboard.jpg')];
      await openChat(tester);
      expect(find.text('Asking about: All recordings'), findsOneWidget);

      await tester.tap(find.byTooltip('Add a voice note, photos or files'));
      await tester.pumpAndSettle();
      // What to add first, then which recording it goes with.
      await tester.tap(find.text('Photos and screenshots'));
      await tester.pumpAndSettle();
      expect(find.text('Add to which recording?'), findsOneWidget);
      await tester.tap(find.text('Lecture'));
      await tester.pumpAndSettle();

      expect(fakes.picker.asked, [PickSource.photos]);
      expect(find.text('Added 1 file to “Lecture”'), findsOneWidget);
      expect(find.text('Asking about: Lecture'), findsOneWidget);
      // The file waits in the pill for the question.
      expect(find.widgetWithText(InputChip, 'whiteboard.jpg'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'What does it say?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      final request = fakes.ai.chatRequests.single;
      expect(request.focused, isTrue);
      expect(request.files.single.name, 'whiteboard.jpg');
      expect(request.messages.last.files, ['whiteboard.jpg']);
      expect(find.byType(InputChip), findsNothing);
      // The question shows the file it was sent with.
      expect(find.text('whiteboard.jpg'), findsOneWidget);
    });

    testWidgets('backing out of the picker adds nothing', (tester) async {
      await openChat(tester);
      await tester.tap(find.text('Asking about: All recordings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Standup'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Add a voice note, photos or files'));
      await tester.pumpAndSettle();
      // Already about one recording, so straight to where from.
      expect(find.text('Add to which recording?'), findsNothing);
      await tester.tap(find.text('Document (PDF or text)'));
      await tester.pumpAndSettle();
      expect(fakes.picker.asked, [PickSource.documents]);
      expect(find.byType(InputChip), findsNothing);
      expect(fakes.files.files, isEmpty);
    });

    testWidgets('a removed chip takes the file off the recording', (
      tester,
    ) async {
      fakes.picker.next = [file('page.pdf')];
      await openChat(tester);
      await tester.tap(find.byTooltip('Add a voice note, photos or files'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Standup'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsOneWidget);

      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      expect(fakes.files.files, isEmpty);
    });
  });

  testWidgets('a recording shows its files and adds more', (tester) async {
    fakes.store.saved = [rec('1', 'Lecture')];
    fakes.picker.next = [file('handout.txt')];
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lecture plan'));
    await tester.pumpAndSettle();

    expect(find.text('Photos and files'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Document (PDF or text)'));
    await tester.pumpAndSettle();
    expect(find.text('handout.txt'), findsOneWidget);

    // A text file opens to read.
    await tester.tap(find.text('handout.txt'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
  });
}
