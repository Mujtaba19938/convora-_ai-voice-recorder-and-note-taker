import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// A to-do the user typed in, not one from a recording.
@immutable
class ManualTodo {
  const new({required this.id, required this.item, required this.createdAt});

  static ManualTodo? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final item = ActionItem.fromJson(json['item']);
    final created = json['createdAtMs'];
    if (id is! String || id.isEmpty || item == null) return null;
    return ManualTodo(
      id: id,
      item: item,
      createdAt: created is int
          ? DateTime.fromMillisecondsSinceEpoch(created, isUtc: true).toLocal()
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  final String id;
  final ActionItem item;
  final DateTime createdAt;

  ManualTodo copyWith({ActionItem? item}) =>
      ManualTodo(id: id, item: item ?? this.item, createdAt: createdAt);

  Map<String, Object?> toJson() => {
    'id': id,
    'item': item.toJson(),
    'createdAtMs': createdAt.toUtc().millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is ManualTodo &&
      other.id == id &&
      other.item == item &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, item, createdAt);
}

/// Where hand-added to-dos are kept between launches.
abstract interface class ManualTodosStore {
  Future<List<ManualTodo>> load();
  Future<void> save(List<ManualTodo> todos);
}

/// `todos.json` in the app's documents folder.
class FileManualTodosStore implements ManualTodosStore {
  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/todos.json');
  }

  @override
  Future<List<ManualTodo>> load() async {
    final file = await _file();
    if (!file.existsSync()) return [];
    try {
      final data = jsonDecode(await file.readAsString());
      return [
        if (data is List)
          for (final item in data) ?ManualTodo.fromJson(item),
      ];
    } on FormatException catch (e, st) {
      debugPrint('todos.json unreadable, ignoring: $e\n$st');
      return [];
    }
  }

  @override
  Future<void> save(List<ManualTodo> todos) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final t in todos) t.toJson()]));
    await tmp.rename(file.path); // atomic replace
  }
}

/// Keeps to-dos in memory only: for tests.
class InMemoryManualTodosStore implements ManualTodosStore {
  List<ManualTodo> saved = [];

  @override
  Future<List<ManualTodo>> load() async => [...saved];

  @override
  Future<void> save(List<ManualTodo> todos) async => saved = [...todos];
}

final manualTodosStoreProvider = Provider<ManualTodosStore>(
  (ref) => FileManualTodosStore(),
);

/// The hand-added to-dos, newest first; the single write path for them.
class ManualTodosRepository extends Notifier<List<ManualTodo>> {
  ManualTodosStore get _store => ref.read(manualTodosStoreProvider);
  final _ready = Completer<void>();
  Future<void> _pending = Future.value();
  bool _changed = false;
  int _seq = 0;

  /// Completes once the saved to-dos have loaded.
  Future<void> get ready => _ready.future;

  @override
  List<ManualTodo> build() {
    unawaited(_load());
    return const [];
  }

  Future<void> _load() async {
    try {
      final loaded = await _store.load();
      if (!ref.mounted) return;
      // Anything added while loading stays.
      if (!_changed) {
        state = loaded;
      } else {
        final ids = {for (final t in state) t.id};
        state = [...state, ...loaded.where((t) => !ids.contains(t.id))];
      }
    } on Object catch (e, st) {
      debugPrint('Loading to-dos failed: $e\n$st');
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  /// Adds [item] and returns its id.
  String add(ActionItem item) {
    final now = ref.read(clockProvider)();
    final id = 'm${now.microsecondsSinceEpoch}-${_seq++}';
    _set([ManualTodo(id: id, item: item, createdAt: now), ...state]);
    return id;
  }

  void update(String id, ActionItem Function(ActionItem item) change) => _set([
    for (final t in state)
      if (t.id == id) t.copyWith(item: change(t.item)) else t,
  ]);

  void remove(String id) => _set([
    for (final t in state)
      if (t.id != id) t,
  ]);

  /// Puts back a deleted to-do, in its place by when it was added.
  void restore(ManualTodo todo) => _set(
    [...state.where((t) => t.id != todo.id), todo]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  /// Forgets every hand-added to-do, after the account was deleted.
  void removeAll() => _set(const []);

  /// Waits for queued writes; for tests.
  Future<void> flush() => _pending;

  void _set(List<ManualTodo> next) {
    _changed = true;
    state = List.unmodifiable(next);
    _pending = _pending
        .then((_) => _store.save(next))
        .catchError(
          (Object e, StackTrace st) =>
              debugPrint('Saving to-dos failed: $e\n$st'),
        );
  }
}

final NotifierProvider<ManualTodosRepository, List<ManualTodo>>
manualTodosProvider = NotifierProvider<ManualTodosRepository, List<ManualTodo>>(
  ManualTodosRepository.new,
);
