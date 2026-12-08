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
}
