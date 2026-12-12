import 'dart:async';
import 'dart:io';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/features/recording/save_recording_sheet.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// A recording the home-screen widget finished while the app was closed.
@immutable
class WidgetRecordingFile {
  const new(this.path, this.startedAt);

  final String path;
  final DateTime startedAt;
}

/// The recordings the widget's recorder left for the app to pick up.
abstract interface class WidgetRecordingsInbox {
  /// Finished recordings, oldest first. Ones still being written (`.part`)
  /// are left out.
  Future<List<WidgetRecordingFile>> finished();

  /// Deletes [file] once it is in the library.
  Future<void> remove(WidgetRecordingFile file);
}

/// The folder the Android widget records into: `filesDir/widget_recordings`,
/// which is the app support directory. Each file is named after the
/// millisecond its recording started, e.g. `1797034236734.m4a`.
class DirectoryWidgetRecordingsInbox implements WidgetRecordingsInbox {
  const new();

  @override
  Future<List<WidgetRecordingFile>> finished() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/widget_recordings');
    if (!dir.existsSync()) return const [];
    final files = <WidgetRecordingFile>[];
    await for (final entry in dir.list()) {
      if (entry is! File) continue;
      if (parseWidgetRecordingName(entry.path) case final DateTime at) {
        files.add(WidgetRecordingFile(entry.path, at));
      }
    }
    files.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    return files;
  }

  @override
  Future<void> remove(WidgetRecordingFile file) async {
    try {
      await File(file.path).delete();
    } on FileSystemException catch (e) {
      debugPrint('Removing ${file.path} failed: $e');
    }
  }
}

/// When the widget's recording at [path] started, or null when it isn't a
/// finished widget recording (`<epoch ms>.m4a`).
DateTime? parseWidgetRecordingName(String path) {
  final name = path.split('/').last;
  final match = RegExp(r'^(\d{10,16})\.m4a$').firstMatch(name);
  if (match == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(int.parse(match.group(1)!));
}

/// No widget here: web, iOS and desktop.
class NoWidgetRecordingsInbox implements WidgetRecordingsInbox {
  const new();

  @override
  Future<List<WidgetRecordingFile>> finished() async => const [];

  @override
  Future<void> remove(WidgetRecordingFile file) async {}
}

/// Scripted stand-in for tests.
class FakeWidgetRecordingsInbox implements WidgetRecordingsInbox {
  final files = <WidgetRecordingFile>[];
  final removed = <String>[];

  @override
  Future<List<WidgetRecordingFile>> finished() async => [...files];

  @override
  Future<void> remove(WidgetRecordingFile file) async {
    files.removeWhere((f) => f.path == file.path);
    removed.add(file.path);
  }
}

final widgetRecordingsInboxProvider = Provider<WidgetRecordingsInbox>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const DirectoryWidgetRecordingsInbox()
      : const NoWidgetRecordingsInbox(),
);

/// Moves the widget's finished recordings into the library; returns how
/// many were added.
Future<int> importWidgetRecordings(Ref ref) async {
  final inbox = ref.read(widgetRecordingsInboxProvider);
  final importer = ref.read(audioImporterProvider);
  final l = ref.read(l10nProvider);
  final files = await inbox.finished();
  if (files.isEmpty) return 0;
  // Date names are bundled; load them in case nothing has yet.
  await initializeDateFormatting(l.localeName);
  var added = 0;
  for (final f in files) {
    final result = await importer.importAudio(
      source: f.path,
      ext: 'm4a',
      name: defaultRecordingName(l, f.startedAt),
      at: f.startedAt,
    );
    if (result is Imported) {
      added++;
      await inbox.remove(f);
    }
  }
  return added;
}

final widgetRecordingsImportProvider = Provider<Future<int> Function()>(
  (ref) =>
      () => importWidgetRecordings(ref),
);

/// Picks up the widget's recordings when the app starts and each time it
/// comes back to the front.
class WidgetRecordingsListener extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WidgetRecordingsListener> createState() =>
      _WidgetRecordingsListenerState();
}

class _WidgetRecordingsListenerState
    extends ConsumerState<WidgetRecordingsListener>
    with WidgetsBindingObserver {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check() async {
    if (_busy) return;
    _busy = true;
    try {
      final added = await ref.read(widgetRecordingsImportProvider)();
      if (added == 0 || !mounted) return;
      unawaited(
        Toaster.of(context).show(context.l10n.widgetRecordingsSaved(added)),
      );
    } on Object catch (e, st) {
      debugPrint('Picking up widget recordings failed: $e\n$st');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
