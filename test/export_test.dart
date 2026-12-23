import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/export.dart';
import 'package:convora/features/library/export_sheet.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/generated/app_localizations_en.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording rec({
  String transcript = 'First line.\nSecond line.',
  AiSummary? summary = const AiSummary(
    title: 'Budget review',
    overview: 'We agreed the budget.',
    keyPoints: ['Costs are down'],
    actionItems: [
      ActionItem(text: 'Send the report'),
      ActionItem(text: 'Book the room', done: true),
    ],
  ),
  String? filePath = '/audio/r1.m4a',
}) => Recording(
  id: 'r1',
  name: 'Team call',
  duration: const Duration(minutes: 2),
  createdAt: DateTime(2026, 12, 8, 21),
  filePath: filePath,
  transcript: transcript,
  summary: summary,
  aiStatus: AiStatus.done,
);

ExportDocument doc(ExportContent content, [Recording? r]) =>
    buildExportDocument(
      r ?? rec(),
      content,
      AppLocalizationsEn(),
      subtitle: 'Dec 8, 2026 · 00:02:00',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('document', () {
    test('the summary has the overview, key points and to-dos', () {
      final d = doc(ExportContent.summary);
      expect(d.title, 'Budget review');
      expect(
        [for (final b in d.blocks) b.text],
        [
          'We agreed the budget.',
          'Key points',
          'Costs are down',
          'To-dos',
          'Send the report',
          'Book the room',
        ],
      );
      expect((d.blocks.last as ExportTodo).done, isTrue);
    });

    test('the transcript is one paragraph per line', () {
      final d = doc(ExportContent.transcript);
      expect(
        [for (final b in d.blocks) b.text],
        ['Transcript', 'First line.', 'Second line.'],
      );
    });

    test('both get a Summary heading first', () {
      final d = doc(ExportContent.both);
      expect(d.blocks.first, isA<ExportHeading>());
      expect(d.blocks.first.text, 'Summary');
      expect(d.blocks.any((b) => b.text == 'Transcript'), isTrue);
    });

    test('without a summary the name is the title', () {
      expect(doc(ExportContent.both, rec(summary: null)).title, 'Team call');
    });
  });

  group('files', () {
    test('text lists to-dos with boxes', () {
      final t = exportText(doc(ExportContent.summary));
      expect(t, startsWith('Budget review\nDec 8, 2026'));
      expect(t, contains('• Costs are down'));
      expect(t, contains('☐ Send the report'));
      expect(t, contains('☑ Book the room'));
    });

    test('Word has the parts it needs and right-to-left paragraphs', () {
      final urdu = rec(transcript: 'کل میٹنگ ہے\nNext week');
      final bytes = exportDocx(doc(ExportContent.transcript, urdu));
      final zip = ZipDecoder().decodeBytes(bytes);
      expect(
        [for (final f in zip.files) f.name],
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'word/document.xml',
        ]),
      );
      final xml = utf8.decode(zip.findFile('word/document.xml')!.content);
      expect(xml, contains('<w:bidi/>'));
      expect(xml, contains('کل میٹنگ ہے'));
      // One bidi paragraph: the Urdu line, not the English one.
      expect('<w:bidi/>'.allMatches(xml), hasLength(1));
    });

    test('Word escapes XML', () {
      final r = rec(transcript: 'Profit & loss <draft>');
      final zip = ZipDecoder().decodeBytes(
        exportDocx(doc(ExportContent.transcript, r)),
      );
      final xml = utf8.decode(zip.findFile('word/document.xml')!.content);
      expect(xml, contains('Profit &amp; loss &lt;draft&gt;'));
    });

    test('PDF renders, Urdu included', () async {
      final urdu = rec(transcript: 'کل میٹنگ ہے\nAnd English too.');
      final bytes = await exportBytes(
        doc(ExportContent.both, urdu),
        ExportFormat.pdf,
      );
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('direction follows the first letter', () {
      expect(isRtlText('کل میٹنگ'), isTrue);
      expect(isRtlText('12 کل'), isTrue);
      expect(isRtlText('Meeting کل'), isFalse);
      expect(isRtlText('123'), isFalse);
    });

    test('file names are safe', () {
      expect(
        exportFileName('Q3: plan/v2?', ExportFormat.pdf),
        'Q3 plan v2.pdf',
      );
      expect(exportFileName('  ', ExportFormat.text), 'Convora.txt');
      expect(audioMimeType('/a/b.opus'), 'audio/ogg');
      expect(audioMimeType('/a/b.m4a'), 'audio/mp4');
    });
  });

  group('sheet', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> openSheet(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budget review'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Export or share'));
      await tester.pumpAndSettle();
    }

    testWidgets('shares a Word file of the transcript', (tester) async {
      fakes.store.saved = [rec()];
      await openSheet(tester);
      await tester.tap(find.text('Transcript').last);
      await tester.tap(find.text('Word'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      final shared = fakes.share.shared.single;
      expect(shared.name, 'Budget review.docx');
      expect(shared.mimeType, contains('wordprocessingml'));
      expect(find.text('Export or share'), findsNothing);
    });

    testWidgets('shares a text file and the audio', (tester) async {
      fakes.store.saved = [rec()];
      await openSheet(tester);
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      final text = utf8.decode(fakes.share.shared.single.bytes!);
      expect(text, contains('We agreed the budget.'));
      expect(text, contains('Second line.'));

      await tester.tap(find.byTooltip('Export or share'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share the audio'));
      await tester.pumpAndSettle();
      expect(fakes.share.shared.last.name, '/audio/r1.m4a');
      expect(fakes.share.shared.last.mimeType, 'audio/mp4');
    });

    testWidgets('saves the audio to Files under its title', (tester) async {
      fakes.store.saved = [rec()];
      await openSheet(tester);

      // Backing out of the save screen leaves the sheet open.
      fakes.share.saves = false;
      await tester.tap(find.text('Save audio to Files'));
      await tester.pumpAndSettle();
      expect(find.text('Export or share'), findsOneWidget);
      expect(find.text('Audio saved to your files.'), findsNothing);

      fakes.share.saves = true;
      await tester.tap(find.text('Save audio to Files'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(fakes.share.saved.single, (
        path: '/audio/r1.m4a',
        name: 'Budget review.m4a',
        mimeType: 'audio/mp4',
      ));
      expect(find.text('Audio saved to your files.'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('Export or share'), findsNothing);
    });

    testWidgets('transcribing again asks which language was spoken', (
      tester,
    ) async {
      fakes.store.saved = [rec()];
      await openSheet(tester);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transcript'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transcribe again'));
      await tester.pumpAndSettle();
      expect(find.text('Which language was spoken?'), findsOneWidget);
      expect(fakes.ai.transcribeLanguages, isEmpty);

      await tester.tap(find.text('اردو'));
      await tester.pumpAndSettle();
      expect(fakes.ai.transcribeLanguages, ['ur']);
      // The setting itself is left alone.
      expect(fakes.settings.saved.spokenLanguage.code, isNull);
    });

    testWidgets('no content choice when there is only a transcript', (
      tester,
    ) async {
      fakes.store.saved = [
        rec(
          summary: const AiSummary(title: 'Budget review', overview: ''),
          transcript: '',
        ),
      ];
      await openSheet(tester);
      expect(find.text('Include'), findsNothing);
      expect(find.text('Format'), findsOneWidget);
    });
  });
}
