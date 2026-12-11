import 'dart:convert';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording rec({String? transcript = 'We agreed to ship on Friday.'}) =>
    Recording(
      id: 'r1',
      name: 'Team sync',
      duration: const Duration(minutes: 3),
      createdAt: DateTime(2026, 12, 8, 10),
      transcript: transcript,
      summary: const AiSummary(title: 'Ship plan', overview: 'Ship Friday.'),
      aiStatus: AiStatus.done,
    );

const minutes = StyledNote(
  title: 'Team sync minutes',
  sections: [
    NoteSection(heading: 'Attendees', bullets: ['Ali', 'Sara']),
    NoteSection(heading: 'Decisions', bullets: ['Ship on Friday']),
    NoteSection(heading: 'Action items', bullets: ['Ali: release notes (Thu)']),
  ],
);

const study = StyledNote(
  title: 'Photosynthesis',
  sections: [
    NoteSection(heading: 'Summary', text: 'Plants turn light into sugar.'),
  ],
  flashcards: [
    (question: 'Where does it happen?', answer: 'In the chloroplasts.'),
  ],
);

void main() {
  group('StyledNote', () {
    test('reads the backend reply and survives JSON', () {
      final note = StyledNote.fromJson({
        'title': ' Photosynthesis ',
        'sections': [
          {
            'heading': 'Summary',
            'text': 'Plants turn light into sugar.',
            'bullets': <String>[],
          },
          {'heading': '', 'text': '', 'bullets': <String>[]}, // dropped
          'junk',
        ],
        'flashcards': [
          {
            'question': 'Where does it happen?',
            'answer': 'In the chloroplasts.',
          },
          {'question': ' ', 'answer': 'x'}, // dropped
        ],
      });
      expect(note, study);
      expect(StyledNote.fromJson(study.toJson()), study);
      expect(
        StyledNote.fromJson({'title': 'x', 'sections': <Object>[]}),
        isNull,
      );
    });

    test('plain text for copying', () {
      expect(
        study.toPlainText(),
        'Photosynthesis\n\nSummary\nPlants turn light into sugar.\n\n'
        'Flashcards\nQ: Where does it happen?\nA: In the chloroplasts.',
      );
      expect(minutes.toPlainText(), contains('Decisions\n• Ship on Friday'));
    });

    test('recordings keep their notes, and lose them with the transcript', () {
      final r = rec().copyWith(notes: {NoteStyle.minutes: minutes});
      final back = Recording.fromJson(
        jsonDecode(jsonEncode(r.toJson())) as Map<String, Object?>,
      );
      expect(back.notes, {NoteStyle.minutes: minutes});
      expect(r.toCloudJson()['notes'], isNotNull);
      expect(r.copyWith(clearAi: true).notes, isEmpty);
      expect(rec().toJson().containsKey('notes'), isFalse);
      expect(parseNotes({'haiku': minutes.toJson(), 'study': study.toJson()}), {
        NoteStyle.study: study,
      });
    });
  });

  group('Notes view', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> openNotes(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ship plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
    }

    testWidgets('makes meeting minutes and keeps them', (tester) async {
      fakes.store.saved = [rec()];
      fakes.ai.notes[NoteStyle.minutes] = minutes;
      await openNotes(tester);

      expect(find.text('Meeting minutes'), findsOneWidget);
      expect(find.textContaining('Who was there'), findsOneWidget);
      await tester.tap(find.text('Make notes'));
      await tester.pumpAndSettle();

      expect(fakes.ai.noteRequests.single.style, NoteStyle.minutes);
      expect(
        fakes.ai.noteRequests.single.transcript,
        'We agreed to ship on Friday.',
      );
      expect(find.text('Team sync minutes'), findsOneWidget);
      expect(find.text('Ship on Friday'), findsOneWidget);
      expect(find.text('Ali: release notes (Thu)'), findsOneWidget);

      await ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(recordingsProvider.notifier).flush();
      expect(fakes.store.saved.single.notes[NoteStyle.minutes], minutes);

      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      final shared = fakes.share.shared.single;
      expect(shared.name, 'Meeting minutes - Team sync.txt');
      expect(utf8.decode(shared.bytes!), startsWith('Team sync minutes\n'));
    });

    testWidgets('a study guide has flashcards to reveal', (tester) async {
      fakes.store.saved = [
        rec().copyWith(notes: {NoteStyle.study: study}),
      ];
      await openNotes(tester);
      // Opens on the notes already made.
      expect(find.text('Photosynthesis'), findsOneWidget);
      expect(find.text('Where does it happen?'), findsOneWidget);
      expect(find.text('In the chloroplasts.'), findsNothing);
      await tester.tap(find.text('Tap to see the answer'));
      await tester.pumpAndSettle();
      expect(find.text('In the chloroplasts.'), findsOneWidget);
      expect(fakes.ai.noteRequests, isEmpty);

      // Other styles are a chip away.
      await tester.tap(find.text('Email recap'));
      await tester.pumpAndSettle();
      expect(find.text('Make notes'), findsOneWidget);
    });

    testWidgets('a failure says why and nothing is kept', (tester) async {
      fakes.store.saved = [rec()];
      fakes.ai.notesError = const AiNetworkFailure();
      await openNotes(tester);
      await tester.tap(find.text('Make notes'));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't reach the AI service. Check your connection."),
        findsOneWidget,
      );
      expect(find.text('Make notes'), findsOneWidget);
    });

    testWidgets('no transcript, no notes yet', (tester) async {
      fakes.store.saved = [rec(transcript: null)];
      await openNotes(tester);
      expect(
        find.text('Notes can be made once the recording has a transcript.'),
        findsOneWidget,
      );
      expect(find.text('Make notes'), findsNothing);
    });
  });
}
