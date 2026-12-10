import 'dart:convert';
import 'dart:io';

import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const segments = [
  TranscriptSegment(
    start: Duration.zero,
    end: Duration(seconds: 4),
    text: 'Welcome everyone.',
  ),
  TranscriptSegment(
    start: Duration(milliseconds: 12300),
    end: Duration(seconds: 18),
    text: 'The budget is approved.',
  ),
];

Recording rec({
  List<TranscriptSegment> segs = segments,
  String? original,
  String? filePath = '/audio/r1.m4a',
}) => Recording(
  id: 'r1',
  name: 'Team call',
  duration: const Duration(seconds: 20),
  createdAt: DateTime(2026, 12, 8, 21),
  filePath: filePath,
  transcript: 'Welcome everyone. The budget is approved.',
  originalTranscript: original,
  summary: const AiSummary(title: 'Team call', overview: 'Budget.'),
  aiStatus: AiStatus.done,
  segments: segs,
);

void main() {
  group('segments', () {
    test('read the backend form in seconds and skip bad entries', () {
      final parsed = parseSegments([
        {'start': 1.25, 'end': 3, 'text': ' Hi there '},
        {'start': 4, 'end': 5, 'text': '  '},
        {'start': 9, 'end': 2, 'text': 'backwards'},
        'nonsense',
      ]);
      expect(parsed, const [
        TranscriptSegment(
          start: Duration(milliseconds: 1250),
          end: Duration(seconds: 3),
          text: 'Hi there',
        ),
      ]);
    });

    test('round-trip on the recording, and older ones have none', () {
      final back = Recording.fromJson(rec().toJson());
      expect(back.segments, segments);
      final old = Recording.fromJson(rec(segs: const []).toJson());
      expect(old.segments, isEmpty);
      expect(rec(segs: const []).toJson().containsKey('segments'), isFalse);
    });

    test('transcribing again drops the old timings', () {
      expect(rec().copyWith(clearAi: true).segments, isEmpty);
    });

    test('the service returns the timed pieces', () async {
      final dir = Directory.systemTemp.createTempSync('convora');
      addTearDown(() => dir.deleteSync(recursive: true));
      final audio = File('${dir.path}/a.m4a')..writeAsBytesSync([1, 2, 3]);
      final service = HttpAiService(
        baseUrl: 'https://example.test/functions/v1/convora-ai',
        apiKey: 'pk',
        client: MockClient(
          (request) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'text': 'Hi',
                'segments': [
                  {'start': 0, 'end': 1.5, 'text': 'Hi'},
                ],
              }),
            ),
            200,
          ),
        ),
      );
      final heard = await service.transcribe(audio.path);
      expect(heard.text, 'Hi');
      expect(heard.segments.single.end, const Duration(milliseconds: 1500));
    });

    test('processing stores the timings with the transcript', () async {
      final fakes = Fakes();
      fakes.ai.segments = segments;
      fakes.store.saved = [
        Recording(
          id: 'r1',
          name: 'New',
          duration: const Duration(seconds: 20),
          createdAt: DateTime(2026, 12, 8),
          filePath: '/audio/r1.m4a',
        ),
      ];
      final container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      await container.read(recordingsProvider.notifier).ready;
      await container.read(aiProcessorProvider.notifier).process('r1');
      final r = container.read(recordingsProvider.notifier).byId('r1')!;
      expect(r.segments, segments);
      expect(r.transcript, fakes.ai.transcript);
    });
  });

  group('transcript view', () {
    late Fakes fakes;

    setUp(() => fakes = Fakes());

    Future<void> openTranscript(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Team call'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transcript'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a line plays from where it was said', (tester) async {
      fakes.store.saved = [rec()];
      await openTranscript(tester);
      expect(find.text('0:12'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Play from 0:12')), findsOneWidget);

      await tester.tap(find.text('The budget is approved.'));
      await tester.pumpAndSettle();
      expect(fakes.playback.played, ['/audio/r1.m4a']);
      expect(fakes.playback.startedAt, [const Duration(milliseconds: 12300)]);
    });

    testWidgets('the line being heard is marked', (tester) async {
      fakes.store.saved = [rec()];
      await openTranscript(tester);
      await tester.tap(find.text('Welcome everyone.'));
      await tester.pumpAndSettle();

      bool selected(String label) => tester
          .getSemantics(find.bySemanticsLabel(RegExp('^$label')))
          .flagsCollection
          .isSelected
          .toBoolOrNull()!;
      expect(selected('Play from 0:00'), isTrue);
      expect(selected('Play from 0:12'), isFalse);

      fakes.playback.positionNotifier.value = const Duration(seconds: 14);
      await tester.pumpAndSettle();
      expect(selected('Play from 0:00'), isFalse);
      expect(selected('Play from 0:12'), isTrue);
    });

    testWidgets('a rewritten transcript has no timed lines until Original', (
      tester,
    ) async {
      fakes.store.saved = [rec(original: 'Welcome everyone. The budget.')];
      await openTranscript(tester);
      expect(find.text('0:12'), findsNothing);
      expect(
        find.text('Welcome everyone. The budget is approved.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Original'));
      await tester.pumpAndSettle();
      expect(find.text('0:12'), findsOneWidget);
    });

    testWidgets('older recordings show the plain transcript', (tester) async {
      fakes.store.saved = [rec(segs: const [])];
      await openTranscript(tester);
      expect(find.text('0:00'), findsNothing);
      expect(find.text('Tap a line to play it.'), findsNothing);
      expect(
        find.text('Welcome everyone. The budget is approved.'),
        findsOneWidget,
      );
    });
  });
}
