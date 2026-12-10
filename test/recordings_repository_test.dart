import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('levelFromDbfs maps dBFS to 0..1', () {
    expect(levelFromDbfs(0), 1);
    expect(levelFromDbfs(-25), 0.5);
    expect(levelFromDbfs(-160), 0);
    expect(levelFromDbfs(double.negativeInfinity), 0);
  });

  group('RecordingsRepository', () {
    late InMemoryRecordingsStore store;
    late ProviderContainer container;

    setUp(() {
      store = InMemoryRecordingsStore([
        Recording(
          id: 'old',
          name: 'Earlier',
          duration: const Duration(minutes: 3),
          createdAt: DateTime.now().subtract(const Duration(days: 1)),
          filePath: '/a.m4a',
        ),
      ]);
      container = ProviderContainer(
        overrides: [recordingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
    });

    RecordingsRepository repo() => container.read(recordingsProvider.notifier);

    test('loads saved recordings', () async {
      container.read(recordingsProvider);
      await pumpEventQueue();
      expect(container.read(recordingsProvider).map((r) => r.id), ['old']);
    });

    test('add persists and updates weekly stats', () async {
      container.read(recordingsProvider);
      await pumpEventQueue();
      repo().add(
        name: 'Standup',
        duration: const Duration(minutes: 2),
        filePath: '/b.m4a',
      );
      await repo().flush();

      expect(store.saved.map((r) => r.name), ['Standup', 'Earlier']);
      final week = container.read(weeklyActivityProvider);
      expect(week.recordings, 2);
      expect(week.recorded, const Duration(minutes: 5));
    });

    test('remove deletes the audio file too', () async {
      container.read(recordingsProvider);
      await pumpEventQueue();
      repo().remove('old');
      await repo().flush();

      expect(store.saved, isEmpty);
      expect(store.deletedAudio, ['/a.m4a']);
    });

    test('json round trip', () {
      final r = Recording(
        id: '1',
        name: 'Note',
        duration: const Duration(seconds: 90),
        createdAt: DateTime(2026, 12, 8, 10),
        filePath: '/x.m4a',
      );
      final back = Recording.fromJson(r.toJson());
      expect(back.name, 'Note');
      expect(back.duration, r.duration);
      expect(back.createdAt, r.createdAt);
      expect(back.filePath, '/x.m4a');
    });
  });

  group('AI fields', () {
    final base = Recording(
      id: '1',
      name: 'Call',
      duration: const Duration(minutes: 1),
      createdAt: DateTime(2026, 12, 8),
      filePath: '/x.m4a',
    );

    test('round-trip transcript, summary and status through JSON', () {
      final r = base.copyWith(
        transcript: 'Hello there',
        summary: const AiSummary(
          title: 'Greeting',
          overview: 'Someone says hello.',
          keyPoints: ['Hello'],
        ),
        aiStatus: AiStatus.done,
      );
      final back = Recording.fromJson(r.toJson());
      expect(back.transcript, 'Hello there');
      expect(back.summary?.title, 'Greeting');
      expect(back.summary?.keyPoints, ['Hello']);
      expect(back.summary?.actionItems, isEmpty);
      expect(back.aiStatus, AiStatus.done);
    });

    test('JSON saved before AI existed still loads', () {
      final json = base.toJson()
        ..remove('transcript')
        ..remove('summary')
        ..remove('aiStatus')
        ..remove('aiError');
      final back = Recording.fromJson(json);
      expect(back.aiStatus, AiStatus.none);
      expect(back.summary, isNull);
    });

    test('work interrupted by an app kill loads as failed', () async {
      final store = InMemoryRecordingsStore([
        base.copyWith(aiStatus: AiStatus.summarizing, transcript: 'Hi'),
      ]);
      final container = ProviderContainer(
        overrides: [recordingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      await pumpEventQueue();

      final r = container.read(recordingsProvider).single;
      expect(r.aiStatus, AiStatus.failed);
      expect(r.aiError, 'Interrupted.');
      expect(r.transcript, 'Hi');
    });

    test("weekly activity counts this week's summaries", () async {
      final now = DateTime.now();
      final store = InMemoryRecordingsStore([
        Recording(
          id: 'a',
          name: 'A',
          duration: const Duration(minutes: 1),
          createdAt: now,
          summary: const AiSummary(title: 'A', overview: 'a'),
          aiStatus: AiStatus.done,
        ),
        Recording(
          id: 'b',
          name: 'B',
          duration: const Duration(minutes: 1),
          createdAt: now,
        ),
        Recording(
          id: 'c',
          name: 'C',
          duration: const Duration(minutes: 1),
          createdAt: now.subtract(const Duration(days: 9)),
          summary: const AiSummary(title: 'C', overview: 'c'),
        ),
      ]);
      final container = ProviderContainer(
        overrides: [recordingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      await pumpEventQueue();
      expect(container.read(weeklyActivityProvider).summaries, 1);
    });

    test('summary text for copying lists both sections', () {
      const s = AiSummary(
        title: 'T',
        overview: 'O',
        keyPoints: ['k'],
        actionItems: [ActionItem(text: 'a')],
      );
      expect(s.toPlainText(), 'T\n\nO\n\nKey points\n• k\n\nAction items\n• a');
    });
  });
}
