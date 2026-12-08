import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

@immutable
class Recording {
  const new({
    required this.id,
    required this.name,
    required this.duration,
    required this.createdAt,
    this.filePath,
  });

  factory fromJson(Map<String, Object?> json) => Recording(
    id: json['id']! as String,
    name: json['name']! as String,
    duration: Duration(milliseconds: json['durationMs']! as int),
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      json['createdAtMs']! as int,
      isUtc: true,
    ).toLocal(),
    filePath: json['filePath'] as String?,
  );

  final String id;
  final String name;
  final Duration duration;
  final DateTime createdAt;

  /// Audio file (or blob URL on web); null for entries without audio.
  final String? filePath;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'durationMs': duration.inMilliseconds,
    'createdAtMs': createdAt.toUtc().millisecondsSinceEpoch,
    'filePath': filePath,
  };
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

/// Where the list of recordings is kept between launches.
abstract interface class RecordingsStore {
  Future<List<Recording>> load();
  Future<void> save(List<Recording> recordings);
  Future<void> deleteAudio(String path);
}

/// Keeps nothing between launches: used on web and in tests.
class InMemoryRecordingsStore implements RecordingsStore {
  new([List<Recording> initial = const []]) : saved = [...initial];

  List<Recording> saved;
  final deletedAudio = <String>[];

  @override
  Future<List<Recording>> load() async => [...saved];

  @override
  Future<void> save(List<Recording> recordings) async =>
      saved = [...recordings];

  @override
  Future<void> deleteAudio(String path) async => deletedAudio.add(path);
}

/// `recordings.json` in the app documents folder, next to the audio files.
class FileRecordingsStore implements RecordingsStore {
  Future<File> _index() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/recordings.json');
  }

  @override
  Future<List<Recording>> load() async {
    final file = await _index();
    if (!file.existsSync()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as List<Object?>;
      return [
        for (final item in data.cast<Map<String, Object?>>())
          Recording.fromJson(item),
      ];
    } on FormatException catch (e, st) {
      // A corrupt index must not crash the app; start fresh but say why.
      debugPrint('recordings.json unreadable, ignoring: $e\n$st');
      return [];
    }
  }

  @override
  Future<void> save(List<Recording> recordings) async {
    final file = await _index();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode([for (final r in recordings) r.toJson()]),
    );
    await tmp.rename(file.path); // atomic replace
  }

  @override
  Future<void> deleteAudio(String path) async {
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }
}

final recordingsStoreProvider = Provider<RecordingsStore>(
  (ref) => kIsWeb ? InMemoryRecordingsStore() : FileRecordingsStore(),
);

/// Saved recordings, newest first: the single write path for the list.
class RecordingsRepository extends Notifier<List<Recording>> {
  RecordingsStore get _store => ref.read(recordingsStoreProvider);
  Future<void> _pending = Future.value();

  @override
  List<Recording> build() {
    unawaited(_load());
    return const [];
  }

  Future<void> _load() async {
    final loaded = await _store.load();
    if (!ref.mounted) return;
    // Keep anything added while loading.
    final ids = {for (final r in state) r.id};
    state = [...state, ...loaded.where((r) => !ids.contains(r.id))]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  void add({
    required String name,
    required Duration duration,
    String? filePath,
    DateTime? at,
  }) {
    final createdAt = at ?? DateTime.now();
    state = [
      Recording(
        id: createdAt.microsecondsSinceEpoch.toString(),
        name: name,
        duration: duration,
        createdAt: createdAt,
        filePath: filePath,
      ),
      ...state,
    ];
    _persist();
  }

  void remove(String id) {
    final removed = state.where((r) => r.id == id).toList();
    state = [
      for (final r in state)
        if (r.id != id) r,
    ];
    _persist();
    for (final r in removed) {
      if (r.filePath != null) unawaited(_store.deleteAudio(r.filePath!));
    }
  }

  /// Deletes an audio file that was never added to the list.
  Future<void> deleteOrphanAudio(String path) => _store.deleteAudio(path);

  /// Waits for queued writes; for tests.
  Future<void> flush() => _pending;

  void _persist() {
    final snapshot = state;
    // Serialise writes so an older snapshot never lands after a newer one.
    _pending = _pending
        .then((_) => _store.save(snapshot))
        .catchError(
          (Object e, StackTrace st) =>
              debugPrint('Saving recordings failed: $e\n$st'),
        );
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
