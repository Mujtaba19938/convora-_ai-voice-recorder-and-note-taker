import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/urdu_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording _rec(String transcript, {String? original, String? translation}) =>
    Recording(
      id: 'r1',
      name: 'Team call',
      duration: const Duration(seconds: 20),
      createdAt: DateTime(2026, 12, 8, 21),
      transcript: transcript,
      originalTranscript: original,
      translation: translation,
      aiStatus: AiStatus.done,
    );

const _roman =
    'Kal meeting 3 baje hai, report bhej dena aur Ali ko bhi bata do.';
const _urdu = 'کل میٹنگ تین بجے ہے، رپورٹ بھیج دینا۔';

void main() {
  group('an Urdu transcript is recognised', () {
    test('in Urdu script, Hindi script and Roman Urdu', () {
      expect(looksUrdu(_urdu), isTrue);
      expect(looksUrdu('कल मीटिंग तीन बजे है, रिपोर्ट भेज देना।'), isTrue);
      expect(looksUrdu(_roman), isTrue);
      expect(
        looksUrdu('Yaar ye kaam abhi tak nahi hua, kya karna hai?'),
        isTrue,
      );
      // Mixed, as people speak: mostly Urdu with English words.
      expect(
        looksUrdu('Client ka feedback aa gaya hai, design change karna hoga'),
        isTrue,
      );
    });

    test('but not English, even with words Urdu shares', () {
      expect(looksUrdu('We agreed to ship the beta on Friday.'), isFalse);
      expect(
        looksUrdu('The main office is in Karachi, see the plan.'),
        isFalse,
      );
      expect(
        looksUrdu('Ho ho ho, Merry Christmas to all of the team!'),
        isFalse,
      );
      expect(looksUrdu(''), isFalse);
      expect(looksUrdu('123 456'), isFalse);
    });
  });

  group('the transcript card', () {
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

    testWidgets('translates Roman Urdu into English and keeps it', (
      tester,
    ) async {
      fakes.store.saved = [_rec(_roman)];
      await openTranscript(tester);
      await tester.tap(find.text('Translate to English'));
      await tester.pumpAndSettle();

      expect(fakes.ai.rewrites.single.target, 'english');
      expect(fakes.ai.rewrites.single.transcript, _roman);
      // It switches to the English, and the original is a tap away.
      expect(find.text('[english] $_roman'), findsOneWidget);
      expect(find.text('Translate to English'), findsNothing);
      await tester.tap(find.text('Original'));
      await tester.pumpAndSettle();
      expect(find.text(_roman), findsOneWidget);
      // Saved with the recording.
      expect(fakes.store.saved.single.translation, '[english] $_roman');
    });

    testWidgets('offers it for Urdu script, beside a Roman Urdu rewrite', (
      tester,
    ) async {
      fakes.store.saved = [_rec(_roman, original: _urdu)];
      await openTranscript(tester);
      expect(find.text('Translate to English'), findsOneWidget);
      await tester.tap(find.text('Translate to English'));
      await tester.pumpAndSettle();
      expect(find.text('Converted'), findsOneWidget);
      expect(find.text('Original'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
    });

    testWidgets('not for an English transcript', (tester) async {
      fakes.store.saved = [_rec('We agreed to ship the beta on Friday.')];
      await openTranscript(tester);
      expect(find.text('Translate to English'), findsNothing);
    });

    testWidgets('a failure says so and the button stays', (tester) async {
      fakes.store.saved = [_rec(_roman)];
      fakes.ai.rewriteError = const AiServerFailure('down');
      await openTranscript(tester);
      await tester.tap(find.text('Translate to English'));
      await tester.pumpAndSettle();
      expect(fakes.store.saved.single.translation, isNull);
      expect(find.text('Translate to English'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('transcribing again drops the old translation', (tester) async {
      final r = _rec(_roman, translation: 'Meeting at 3 tomorrow.');
      expect(r.copyWith(clearAi: true).translation, isNull);
      expect(Recording.fromJson(r.toJson()).translation, r.translation);
      expect(r.toCloudJson()['translation'], r.translation);
    });
  });
}
