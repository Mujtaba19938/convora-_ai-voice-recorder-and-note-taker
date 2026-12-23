import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/catch_up.dart';
import 'package:convora/features/ai/connection.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  AiProcessor processor() => container.read(aiProcessorProvider.notifier);
  Recording byId(String id) => repo().byId(id)!;

  void start() {
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
  }

  String add(String name, {int hour = 9}) => repo().add(
    name: name,
    duration: const Duration(minutes: 3),
    filePath: '/$name.m4a',
    at: DateTime(2026, 12, 8, hour),
  );

  Future<void> loseConnection(String id, {SpokenLanguage? language}) async {
    fakes.connection.isOnline = false;
    fakes.ai.transcribeError = const AiNetworkFailure();
    await processor().process(id, language: language);
  }

  setUp(() => fakes = Fakes());

  test('a recording made offline waits instead of failing', () async {
    start();
    final id = add('a');
    await loseConnection(id);
    expect(byId(id).aiStatus, AiStatus.waiting);
    expect(byId(id).aiError, isNull);
    expect(byId(id).isProcessing, isFalse);
  });

  test('it finishes by itself, oldest first, once online', () async {
    start();
    container.read(catchUpProvider);
    final late = add('late', hour: 11);
    final early = add('early', hour: 8);
    await loseConnection(late);
    await loseConnection(early);
    fakes.ai.calls.clear();

    // Still offline: nothing is sent.
    await container.read(catchUpProvider.notifier).run();
    expect(fakes.ai.calls, isEmpty);

    fakes.connection.isOnline = true;
    await container.read(catchUpProvider.notifier).run();
    expect(fakes.ai.calls, [
      'transcribe:/early.m4a',
      'summarize',
      'transcribe:/late.m4a',
      'summarize',
    ]);
    expect(byId(late).aiStatus, AiStatus.done);
    expect(byId(early).aiStatus, AiStatus.done);
  });

  testWidgets('checks again on a timer, only while one waits', (tester) async {
    start();
    container.read(catchUpProvider);
    final id = add('a');
    await loseConnection(id);
    await tester.pump(CatchUp.every);
    expect(byId(id).aiStatus, AiStatus.waiting);

    fakes.connection.isOnline = true;
    await tester.pump(CatchUp.every);
    await tester.pump();
    expect(byId(id).aiStatus, AiStatus.done);

    final asked = fakes.connection.asked;
    await tester.pump(CatchUp.every * 4);
    expect(fakes.connection.asked, asked);
    container.dispose();
  });

  test('goes on after the app was closed while waiting', () async {
    fakes.store.saved = [
      Recording(
        id: 'r1',
        name: 'Lecture',
        duration: const Duration(minutes: 3),
        createdAt: DateTime(2026, 12, 8),
        filePath: '/r1.m4a',
        aiStatus: AiStatus.waiting,
      ),
    ];
    start();
    container.read(catchUpProvider);
    await repo().ready;
    await pumpEventQueue();
    expect(byId('r1').aiStatus, AiStatus.done);
  });

  test('keeps the language picked for that recording', () async {
    start();
    final id = add('a');
    await loseConnection(id, language: SpokenLanguage.urdu);
    fakes.connection.isOnline = true;
    await container.read(catchUpProvider.notifier).run();
    expect(fakes.ai.transcribeLanguages, ['ur', 'ur']);
  });

  test('gives up when it is online but the request keeps dropping', () async {
    start();
    final id = add('a');
    for (var i = 1; i <= AiProcessor.maxDrops; i++) {
      fakes.ai.transcribeError = const AiNetworkFailure();
      await processor().process(id);
      expect(
        byId(id).aiStatus,
        i < AiProcessor.maxDrops ? AiStatus.waiting : AiStatus.failed,
      );
    }
  });

  test('transcribing again offline keeps what is there', () async {
    start();
    final id = add('a');
    await processor().process(id);
    fakes.connection.isOnline = false;
    await expectLater(processor().redo(id), throwsA(isA<AiNetworkFailure>()));
    expect(byId(id).transcript, isNotNull);
    expect(byId(id).summary, isNotNull);
    expect(byId(id).aiStatus, AiStatus.done);
  });

  test("another phone's waiting recording doesn't wait here", () async {
    fakes.cloud.records['r9'] = CloudRecording(
      id: 'r9',
      data: Recording(
        id: 'r9',
        name: 'Elsewhere',
        duration: const Duration(minutes: 1),
        createdAt: DateTime(2026, 12, 8),
        aiStatus: AiStatus.waiting,
      ).toJson(),
      hasAudio: false,
    );
    start();
    await repo().ready;
    await pumpEventQueue();
    expect(byId('r9').isWaiting, isFalse);
  });

  test('nothing is sent while signed out', () async {
    fakes = Fakes(signedIn: false);
    start();
    final id = add('a');
    await loseConnection(id);
    fakes.connection.isOnline = true;
    fakes.ai.calls.clear();
    await container.read(catchUpProvider.notifier).run();
    expect(fakes.ai.calls, isEmpty);
  });

  testWidgets('says it waits, and finishes in front of you', (tester) async {
    fakes.connection.isOnline = false;
    fakes.store.saved = [
      Recording(
        id: 'r1',
        name: 'Lecture',
        duration: const Duration(minutes: 3),
        createdAt: DateTime(2026, 12, 8),
        filePath: '/r1.m4a',
        aiStatus: AiStatus.waiting,
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('History').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Waiting for internet'), findsOneWidget);

    fakes.connection.isOnline = true;
    await tester.pump(CatchUp.every);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Waiting for internet'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  group('HttpConnection', () {
    test('only our own server answering counts as online', () async {
      Future<bool> check(MockClientHandler h) =>
          HttpConnection(client: MockClient(h)).online();
      expect(
        await check((r) async {
          expect(r.method, 'OPTIONS');
          return http.Response('ok', 200);
        }),
        isTrue,
      );
      expect(await check((_) async => http.Response('', 503)), isFalse);
      expect(
        await check((_) async => throw http.ClientException('no route')),
        isFalse,
      );
    });
  });
}
