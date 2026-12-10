import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/search.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime(2026, 12, 8, 21, 40);

Recording rec(
  String id, {
  String? name,
  String title = '',
  String overview = 'Overview',
  List<String> keyPoints = const [],
  List<String> todos = const [],
  String? transcript,
  int minutesAgo = 0,
}) => Recording(
  id: id,
  name: name ?? 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: now.subtract(Duration(minutes: minutesAgo)),
  transcript: transcript,
  summary: AiSummary(
    title: title,
    overview: overview,
    keyPoints: keyPoints,
    actionItems: [for (final t in todos) ActionItem(text: t)],
  ),
  aiStatus: AiStatus.done,
);

void main() {
  group('matching', () {
    test('ignores case', () {
      expect(findMatches('Budget for the BUDGET', 'budget'), const [
        TextRange(start: 0, end: 6),
        TextRange(start: 15, end: 21),
      ]);
    });

    test('folds Arabic and Urdu letter variants and diacritics', () {
      // Arabic yeh and kaf match the Urdu ones typed on another keyboard.
      expect(findMatches('ملاقات کی تیاری', 'كي'), hasLength(1));
      // Harakat don't stop a match, and the range covers them.
      const marked = 'مَدرسة';
      final r = findMatches(marked, 'مدرسه').single;
      expect(r, const TextRange(start: 0, end: marked.length));
      expect(findMatches('آج', 'اج'), hasLength(1));
    });

    test('one letter is too short to search', () {
      expect(queryWords('a'), isEmpty);
      expect(searchRecordings([rec('r1', transcript: 'a a a')], 'a'), isEmpty);
    });

    test('every word has to be in the recording, in any field', () {
      final both = rec('r1', title: 'Budget', transcript: 'meet on Friday');
      final one = rec('r2', transcript: 'budget talk');
      final hits = searchRecordings([both, one], 'budget friday');
      expect([for (final h in hits) h.recording.id], ['r1']);
    });
  });

  group('results', () {
    test('a snippet is cut around the first match, with ellipses', () {
      final long =
          '${List.filled(20, 'word').join(' ')} the invoice is due '
          '${List.filled(20, 'more').join(' ')}';
      final hit = searchRecordings([
        rec('r1', transcript: long),
      ], 'invoice').single;
      expect(hit.field, SearchField.transcript);
      expect(hit.snippet, startsWith('…'));
      expect(hit.snippet, endsWith('…'));
      expect(hit.snippet.length, lessThan(long.length));
      final r = hit.ranges.single;
      expect(hit.snippet.substring(r.start, r.end), 'invoice');
    });

    test('the field is where the first match is', () {
      expect(
        searchRecordings([
          rec('r1', todos: ['Send the invoice']),
        ], 'invoice').single.field,
        SearchField.todos,
      );
      expect(
        searchRecordings([
          rec('r1', keyPoints: ['Invoice is late']),
        ], 'invoice').single.field,
        SearchField.summary,
      );
    });

    test('name and title hits come first, then more matches', () {
      final hits = searchRecordings([
        rec('few', transcript: 'budget'),
        rec('many', transcript: 'budget budget budget'),
        rec('titled', title: 'Budget review', minutesAgo: 60),
      ], 'budget');
      expect([for (final h in hits) h.recording.id], ['titled', 'many', 'few']);
    });
  });

  group('screens', () {
    late Fakes fakes;

    setUp(() {
      fakes = Fakes();
      fakes.store.saved = [
        rec(
          'r1',
          title: 'Weekly sync',
          overview: 'We agreed the budget.',
          transcript:
              'First the budget.\nThen lunch.\nBudget again at the end.',
        ),
        rec('r2', title: 'Lecture', transcript: 'Photosynthesis basics.'),
      ];
    });

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
    }

    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
    }

    testWidgets('History search lists matches and clears back', (tester) async {
      await pumpApp(tester);
      expect(find.text('Lecture'), findsOneWidget);

      await search(tester, 'photosynthesis');
      expect(find.text('Lecture'), findsOneWidget);
      expect(find.text('Weekly sync'), findsNothing);
      expect(find.text('Found in transcript'), findsOneWidget);
      expect(find.textContaining('Photosynthesis basics.'), findsOneWidget);

      await search(tester, 'zebra');
      expect(find.text('No recordings match "zebra".'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Lecture'), findsOneWidget);
      expect(find.text('Weekly sync'), findsOneWidget);
    });

    testWidgets('a transcript hit opens there and steps through matches', (
      tester,
    ) async {
      fakes.store.saved = [
        rec('r1', title: 'Sync', transcript: 'First the budget.\nBudget end.'),
      ];
      await pumpApp(tester);
      await search(tester, 'budget');
      expect(find.text('Found in transcript'), findsOneWidget);
      await tester.tap(find.text('Sync'));
      await tester.pumpAndSettle();

      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Next match'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Next match'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous match'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
    });

    testWidgets('a summary hit opens on Summary with the words marked', (
      tester,
    ) async {
      await pumpApp(tester);
      await search(tester, 'agreed');
      expect(find.text('Found in summary'), findsOneWidget);
      await tester.tap(find.text('Weekly sync'));
      await tester.pumpAndSettle();

      expect(find.text('1 of 1'), findsNothing); // not the transcript view
      final rich = tester.widget<Text>(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.textSpan?.toPlainText() == 'We agreed the budget.' &&
              w.data == null,
        ),
      );
      final marked = (rich.textSpan! as TextSpan).children!
          .cast<TextSpan>()
          .where((s) => s.style?.fontWeight == FontWeight.w700);
      expect(marked.single.text, 'agreed');
    });
  });
}
