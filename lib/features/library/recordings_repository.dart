import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class Recording {
  const new({
    required this.id,
    required this.name,
    required this.duration,
    required this.createdAt,
  });

  final String id;
  final String name;
  final Duration duration;
  final DateTime createdAt;
}

@immutable
class WeeklyActivity {
  const new({
    required this.recordings,
    required this.recorded,
    required this.summaries,
  });

  final int recordings;
  final Duration recorded;
  final int summaries;
}

/// In-memory store of saved recordings: the single write path for the UI
/// prototype. Replace with a persistent repository later.
class RecordingsRepository extends Notifier<List<Recording>> {
  @override
  List<Recording> build() => const [];

  void add({required String name, required Duration duration, DateTime? at}) {
    final createdAt = at ?? DateTime.now();
    state = [
      Recording(
        id: createdAt.microsecondsSinceEpoch.toString(),
        name: name,
        duration: duration,
        createdAt: createdAt,
      ),
      ...state,
    ];
  }

  void remove(String id) {
    state = [
      for (final r in state)
        if (r.id != id) r,
    ];
  }
}

final recordingsProvider =
    NotifierProvider<RecordingsRepository, List<Recording>>(
      RecordingsRepository.new,
    );

final weeklyActivityProvider = Provider<WeeklyActivity>((ref) {
  final all = ref.watch(recordingsProvider);
  final weekAgo = DateTime.now().subtract(const Duration(days: 7));
  final recent = all.where((r) => r.createdAt.isAfter(weekAgo));
  return WeeklyActivity(
    recordings: recent.length,
    recorded: recent.fold(Duration.zero, (sum, r) => sum + r.duration),
    summaries: 0,
  );
});
