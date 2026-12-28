import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// The largest audio file that can be shared into the app.
const int maxImportBytes = 200 * 1024 * 1024;

@immutable
class Recording {
  const new({
    required this.id,
    required this.name,
    required this.duration,
    required this.createdAt,
    this.filePath,
    this.transcript,
    this.originalTranscript,
    this.translation,
    this.summary,
    this.aiStatus = AiStatus.none,
    this.aiError,
    this.audioInCloud = false,
    this.starred = false,
    this.folder,
    this.segments = const [],
    this.named = false,
    this.marks = const [],
    this.notes = const {},
    this.attachments = const [],
    this.video = false,
    this.frames = const [],
  });

  factory fromJson(Map<String, Object?> json) {
    final summary = json['summary'];
    return Recording(
      id: json['id']! as String,
      name: json['name']! as String,
      duration: Duration(milliseconds: json['durationMs']! as int),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        json['createdAtMs']! as int,
        isUtc: true,
      ).toLocal(),
      filePath: json['filePath'] as String?,
      transcript: json['transcript'] as String?,
      originalTranscript: json['originalTranscript'] as String?,
      translation: json['translation'] as String?,
      summary: summary is Map<String, Object?>
          ? AiSummary.fromJson(summary)
          : null,
      aiStatus: AiStatus.values.asNameMap()[json['aiStatus']] ?? AiStatus.none,
      aiError: json['aiError'] as String?,
      audioInCloud: json['audioInCloud'] == true,
      starred: json['starred'] == true,
      segments: parseSegments(json['segments']),
      named: json['named'] == true,
      marks: parseMarks(json['marks']),
      notes: parseNotes(json['notes']),
      attachments: parseAttachments(json['attachments']),
      video: json['video'] == true,
      frames: parseVideoFrames(json['frames']),
      folder: switch (json['folder']) {
        final String f when f.trim().isNotEmpty => f.trim(),
        _ => null,
      },
    );
  }

  /// A recording restored from the backup: its audio stays in the cloud
  /// until it's played.
  factory fromCloud(CloudRecording cloud) => Recording.fromJson({
    ...cloud.data,
    'id': cloud.id,
    'filePath': null,
    'audioInCloud': cloud.hasAudio,
  });

  final String id;
  final String name;
  final Duration duration;
  final DateTime createdAt;

  /// Audio file (or blob URL on web); null for entries without audio.
  final String? filePath;

  final String? transcript;

  /// The transcriber's own text, when [transcript] was rewritten from it
  /// (e.g. into Roman Urdu).
  final String? originalTranscript;

  /// The transcript in English, when the user had an Urdu one translated.
  final String? translation;
  final AiSummary? summary;
  final AiStatus aiStatus;

  /// Why the last AI attempt failed, when [aiStatus] is failed.
  final String? aiError;

  /// Whether the cloud backup holds this recording's audio.
  final bool audioInCloud;

  /// Whether the user starred this recording as a favourite.
  final bool starred;

  /// The folder the user filed this recording in, or null for none.
  final String? folder;

  /// When each piece of the transcriber's text was said; empty for
  /// recordings transcribed before 1.0.
  final List<TranscriptSegment> segments;

  /// Whether the user gave this recording its name (on the save sheet or by
  /// renaming); then the name beats the AI's title.
  final bool named;

  /// Moments marked while recording, in order, as times into the audio.
  final List<Duration> marks;

  /// Notes made from the transcript in other styles, e.g. meeting minutes.
  final Map<NoteStyle, StyledNote> notes;

  /// Photos, screenshots and documents the user added, oldest first; the
  /// AI reads them with the transcript.
  final List<Attachment> attachments;

  /// Whether this came from a video: its audio is the video's sound.
  final bool video;

  /// Stills from the video, in time order; the AI sees them with the
  /// transcript. Kept on this device only, like [attachments].
  final List<VideoFrame> frames;

  /// What lists show: the user's own name, else the AI's title, else the
  /// default name.
  String get displayTitle {
    final ai = summary?.title.trim() ?? '';
    return named || ai.isEmpty ? name : ai;
  }

  /// The other of the name and the AI's title, when they differ: shown
  /// under [displayTitle].
  String? get secondaryTitle {
    final ai = summary?.title.trim() ?? '';
    final other = displayTitle == name ? ai : name;
    return other.isEmpty || other == displayTitle ? null : other;
  }

  /// Whether there's audio to play, here or in the backup.
  bool get hasAudio => filePath != null || audioInCloud;

  /// Whether transcription or summarizing is running.
  bool get isProcessing =>
      aiStatus == AiStatus.transcribing ||
      aiStatus == AiStatus.rewriting ||
      aiStatus == AiStatus.summarizing;

  /// Whether it goes on by itself once there's internet.
  bool get isWaiting => aiStatus == AiStatus.waiting;

  Recording copyWith({
    String? name,
    String? transcript,
    String? originalTranscript,
    String? translation,
    AiSummary? summary,
    AiStatus? aiStatus,
    String? aiError,
    bool clearError = false,
    String? filePath,
    bool? audioInCloud,
    bool clearAi = false,
    bool? starred,
    String? folder,
    bool clearFolder = false,
    List<TranscriptSegment>? segments,
    bool? named,
    List<Duration>? marks,
    Map<NoteStyle, StyledNote>? notes,
    List<Attachment>? attachments,
    List<VideoFrame>? frames,
  }) => Recording(
    id: id,
    name: name ?? this.name,
    duration: duration,
    createdAt: createdAt,
    filePath: filePath ?? this.filePath,
    audioInCloud: audioInCloud ?? this.audioInCloud,
    // clearAi drops the transcript and summary, to transcribe again.
    transcript: transcript ?? (clearAi ? null : this.transcript),
    originalTranscript:
        originalTranscript ?? (clearAi ? null : this.originalTranscript),
    translation: translation ?? (clearAi ? null : this.translation),
    summary: summary ?? (clearAi ? null : this.summary),
    aiStatus: aiStatus ?? this.aiStatus,
    aiError: clearError ? null : aiError ?? this.aiError,
    starred: starred ?? this.starred,
    folder: clearFolder ? null : folder ?? this.folder,
    segments: segments ?? (clearAi ? const [] : this.segments),
    named: named ?? this.named,
    marks: marks ?? this.marks,
    // Notes come from the transcript, so they go with it.
    notes: notes ?? (clearAi ? const {} : this.notes),
    attachments: attachments ?? this.attachments,
    video: video,
    frames: frames ?? this.frames,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'durationMs': duration.inMilliseconds,
    'createdAtMs': createdAt.toUtc().millisecondsSinceEpoch,
    'filePath': filePath,
    'transcript': transcript,
    'originalTranscript': originalTranscript,
    'translation': ?translation,
    'summary': summary?.toJson(),
    'aiStatus': aiStatus.name,
    'aiError': aiError,
    'audioInCloud': audioInCloud,
    if (starred) 'starred': true,
    if (named) 'named': true,
    'folder': ?folder,
    if (segments.isNotEmpty) 'segments': [for (final s in segments) s.toJson()],
    if (marks.isNotEmpty) 'marks': [for (final m in marks) m.inMilliseconds],
    if (notes.isNotEmpty)
      'notes': {for (final e in notes.entries) e.key.name: e.value.toJson()},
    if (attachments.isNotEmpty)
      'attachments': [for (final a in attachments) a.toJson()],
    if (video) 'video': true,
    if (frames.isNotEmpty) 'frames': [for (final f in frames) f.toJson()],
  };

  /// What the backup keeps: everything but this device's file details.
  /// Attachments and video frames stay on this device.
  Map<String, Object?> toCloudJson() => toJson()
    ..remove('filePath')
    ..remove('attachments')
    ..remove('frames')
    ..remove('audioInCloud')
    ..remove('id');
}

/// Reads marks saved as milliseconds, skipping bad entries, in order.
List<Duration> parseMarks(Object? json) {
  if (json is! List) return const [];
  final marks = [
    for (final m in json)
      if (m is int && m >= 0) Duration(milliseconds: m),
  ]..sort();
  return marks;
}

/// What still has to reach the backup, and whose recordings these are.
@immutable
class SyncState {
  const new({this.owner, this.dirty = const {}, this.deleted = const {}});

  factory fromJson(Map<String, Object?> json) => SyncState(
    owner: json['owner'] as String?,
    dirty: {...(json['dirty'] as List<Object?>? ?? const []).cast<String>()},
    deleted: {
      ...(json['deleted'] as List<Object?>? ?? const []).cast<String>(),
    },
  );

  /// The account the local recordings belong to; null before any sign-in.
  final String? owner;

  /// Recordings changed since they were last backed up.
  final Set<String> dirty;

  /// Recordings deleted here but maybe not yet from the backup.
  final Set<String> deleted;

  SyncState copyWith({
    String? owner,
    Set<String>? dirty,
    Set<String>? deleted,
  }) => SyncState(
    owner: owner ?? this.owner,
    dirty: dirty ?? this.dirty,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toJson() => {
    'owner': owner,
    'dirty': [...dirty],
    'deleted': [...deleted],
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

  /// Total size in bytes of the audio files that exist among [paths].
  Future<int> audioBytes(Iterable<String> paths);

  Future<SyncState> loadSync();
  Future<void> saveSync(SyncState sync);

  /// Whether the audio file at [path] is still there.
  Future<bool> audioExists(String path);

  /// Where to keep the audio of recording [id] when it comes back from the
  /// backup.
  Future<String> restoredAudioPath(String id);

  /// A new path for an audio file shared into the app, ending in `.[ext]`.
  Future<String> importedAudioPath(String ext);

  /// Copies the audio file at [from] to [to].
  Future<void> copyAudio(String from, String to);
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

  /// Pretend size of each audio file.
  int bytesPerFile = 0;

  @override
  Future<int> audioBytes(Iterable<String> paths) async =>
      paths.length * bytesPerFile;

  SyncState sync = const SyncState();

  @override
  Future<SyncState> loadSync() async => sync;

  @override
  Future<void> saveSync(SyncState sync) async => this.sync = sync;

  /// Audio paths that count as present; null means all of them.
  Set<String>? existingAudio;

  @override
  Future<bool> audioExists(String path) async =>
      existingAudio?.contains(path) ?? true;

  @override
  Future<String> restoredAudioPath(String id) async => '/restored/$id.m4a';

  var _imports = 0;

  @override
  Future<String> importedAudioPath(String ext) async =>
      '/imported/${++_imports}.$ext';

  /// Each copy's source and target.
  final copies = <(String, String)>[];

  @override
  Future<void> copyAudio(String from, String to) async =>
      copies.add((from, to));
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

  @override
  Future<SyncState> loadSync() async {
    final docs = await getApplicationDocumentsDirectory();
    final file = File('${docs.path}/recordings_sync.json');
    if (!file.existsSync()) return const SyncState();
    try {
      return SyncState.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, Object?>,
      );
    } on FormatException catch (e, st) {
      debugPrint('recordings_sync.json unreadable, ignoring: $e\n$st');
      return const SyncState();
    }
  }

  @override
  Future<void> saveSync(SyncState sync) async {
    final docs = await getApplicationDocumentsDirectory();
    final file = File('${docs.path}/recordings_sync.json');
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(sync.toJson()));
    await tmp.rename(file.path);
  }

  @override
  Future<bool> audioExists(String path) async => File(path).existsSync();

  @override
  Future<String> restoredAudioPath(String id) async {
    final docs = await getApplicationDocumentsDirectory();
    return '${docs.path}/recordings/restored_$id.m4a';
  }

  @override
  Future<String> importedAudioPath(String ext) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/recordings');
    await dir.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return '${dir.path}/imported_$stamp.$ext';
  }

  @override
  Future<void> copyAudio(String from, String to) async {
    final source = File(from);
    // A shared file could be anything; don't let one fill the phone.
    if (await source.length() > maxImportBytes) {
      throw FileSystemException('Shared file is too large', from);
    }
    await source.copy(to);
  }

  @override
  Future<int> audioBytes(Iterable<String> paths) async {
    var total = 0;
    for (final path in paths) {
      final file = File(path);
      if (file.existsSync()) total += await file.length();
    }
    return total;
  }
}

final recordingsStoreProvider = Provider<RecordingsStore>(
  (ref) => kIsWeb ? InMemoryRecordingsStore() : FileRecordingsStore(),
);

/// Saved recordings, newest first: the single write path for the list.
///
/// Every change is also queued for the signed-in user's cloud backup, and
/// signing in pulls the backup back in, so recordings survive a reinstall.
class RecordingsRepository extends Notifier<List<Recording>> {
  RecordingsStore get _store => ref.read(recordingsStoreProvider);
  Future<void> _pending = Future.value();

  SyncState _sync = const SyncState();
  bool _loaded = false;
  final _ready = Completer<void>();

  /// Completes once the saved recordings have loaded.
  Future<void> get ready => _ready.future;
  bool _syncing = false;
  bool _again = false;
  bool _pullWanted = false;

  @override
  List<Recording> build() {
    ref.listen(authProvider, (_, user) => unawaited(_onUser(user)));
    unawaited(_load());
    return const [];
  }

  Future<void> _load() async {
    final (stored, sync) = await (_store.load(), _store.loadSync()).wait;
    final loaded = [
      for (final r in stored)
        // Work that was running when the app was killed won't resume.
        if (r.isProcessing)
          r.copyWith(aiStatus: AiStatus.failed, aiError: 'Interrupted.')
        else
          r,
    ];
    if (!ref.mounted) return;
    // Keep anything added (and queued) while loading.
    final ids = {for (final r in state) r.id};
    state = [...state, ...loaded.where((r) => !ids.contains(r.id))]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _sync = sync.copyWith(
      dirty: {...sync.dirty, ..._sync.dirty},
      deleted: {...sync.deleted, ..._sync.deleted},
    );
    _loaded = true;
    if (!_ready.isCompleted) _ready.complete();
    await _onUser(ref.read(authProvider));
  }

  /// Adopts the signed-in [user]'s backup: another account's recordings
  /// leave this device first, and recordings from before any sign-in join
  /// this account.
  Future<void> _onUser(AppUser? user) async {
    if (!_loaded || user == null || !ref.mounted) return;
    if (_sync.owner != user.id) {
      if (_sync.owner != null) {
        _wipeLocal();
        _sync = SyncState(owner: user.id);
      } else {
        _sync = _sync.copyWith(
          owner: user.id,
          dirty: {..._sync.dirty, for (final r in state) r.id},
        );
      }
      _saveSync();
    }
    await _syncNow(pull: true);
  }

  /// Backs up what changed, and with [pull] fetches the backup first.
  /// Failures are left for the next change, sign-in or launch to retry.
  Future<void> syncNow({bool pull = false}) => _syncNow(pull: pull);

  Future<void> _syncNow({bool pull = false}) async {
    _pullWanted |= pull;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && ref.mounted);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce() async {
    if (!_loaded || !ref.mounted) return;
    final cloud = ref.read(cloudSyncProvider);
    final user = ref.read(authProvider);
    final status = ref.read(syncStatusProvider.notifier);
    if (cloud == null || user == null || user.id != _sync.owner) {
      status.set(SyncStatus.off);
      return;
    }
    status.set(SyncStatus.syncing);
    try {
      if (_pullWanted) {
        await _pull(cloud);
        _pullWanted = false;
      }
      if (!ref.mounted) return;
      // Restoring and deleting work on every plan; backing up needs one
      // that includes it. While the plan isn't known, the server decides.
      final backup =
          ref.read(knownPlanProvider)?.limits.backup ?? BackupLevel.all;
      if (_sync.deleted.isNotEmpty) {
        final ids = [..._sync.deleted];
        await cloud.delete(ids);
        _sync = _sync.copyWith(deleted: _sync.deleted.difference(ids.toSet()));
        _saveSync();
      }
      if (backup == BackupLevel.none) {
        if (ref.mounted) status.set(SyncStatus.notInPlan);
        return;
      }
      for (final id in [..._sync.dirty]) {
        if (!ref.mounted || user.id != _sync.owner) return;
        final r = byId(id);
        if (r == null) {
          _sync = _sync.copyWith(dirty: {..._sync.dirty}..remove(id));
          _saveSync();
          continue;
        }
        // Back it up once the AI work has finished.
        if (r.isProcessing) continue;
        final path = r.filePath;
        final withAudio =
            backup == BackupLevel.all &&
            !kIsWeb &&
            !r.audioInCloud &&
            path != null &&
            await _store.audioExists(path);
        await cloud.put(
          id,
          r.toCloudJson(),
          audioPath: withAudio ? path : null,
        );
        if (!ref.mounted) return;
        if (withAudio) _replace(id, (r) => r.copyWith(audioInCloud: true));
        // A change made during the upload goes up next round.
        final now = byId(id);
        if (now == null ||
            jsonEncode(now.toCloudJson()) == jsonEncode(r.toCloudJson())) {
          _sync = _sync.copyWith(dirty: {..._sync.dirty}..remove(id));
          _saveSync();
        }
      }
      if (ref.mounted) {
        status.set(
          _sync.dirty.any((id) => byId(id)?.isProcessing == false)
              ? SyncStatus.syncing
              : SyncStatus.synced,
        );
      }
    } on CloudSyncFailure catch (e) {
      debugPrint('Backup failed: ${e.reason}');
      if (!ref.mounted) return;
      if (e.notInPlan) {
        status.set(SyncStatus.notInPlan);
        unawaited(ref.read(planProvider.notifier).refresh());
      } else {
        status.set(SyncStatus.failed);
      }
    }
  }

  /// Adds recordings only the backup has; keeps local ones as they are.
  Future<void> _pull(CloudSync cloud) async {
    final remote = await cloud.list();
    if (!ref.mounted) return;
    final local = {for (final r in state) r.id: r};
    final remoteIds = <String>{};
    final added = <Recording>[];
    for (final c in remote) {
      remoteIds.add(c.id);
      if (_sync.deleted.contains(c.id)) continue;
      final mine = local[c.id];
      if (mine == null) {
        try {
          final r = Recording.fromCloud(c);
          added.add(
            // Another phone's unfinished work.
            r.isProcessing || r.isWaiting
                ? r.copyWith(aiStatus: AiStatus.failed, aiError: 'Interrupted.')
                : r,
          );
        } on Object catch (e) {
          // One malformed entry must not stop the rest from coming back.
          debugPrint('Skipping backup entry ${c.id}: $e');
        }
      } else if (mine.audioInCloud != c.hasAudio) {
        _replace(c.id, (r) => r.copyWith(audioInCloud: c.hasAudio));
      }
    }
    // Anything here that the backup lacks goes (back) up.
    final missing = {
      for (final r in state)
        if (!remoteIds.contains(r.id)) r.id,
    };
    for (final id in missing) {
      _replace(id, (r) => r.copyWith(audioInCloud: false));
    }
    if (missing.isNotEmpty) {
      _sync = _sync.copyWith(dirty: {..._sync.dirty, ...missing});
      _saveSync();
    }
    if (added.isNotEmpty) {
      state = [...state, ...added]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _persist();
    }
  }

  /// The playable audio of [id], downloading it from the backup when it
  /// isn't on this device; null when there's none.
  ///
  /// Throws [CloudSyncFailure] when the download fails.
  Future<String?> ensureAudio(String id) async {
    final r = byId(id);
    if (r == null) return null;
    final path = r.filePath;
    if (path != null && (kIsWeb || await _store.audioExists(path))) {
      return path;
    }
    final cloud = ref.read(cloudSyncProvider);
    if (!r.audioInCloud || cloud == null) return null;
    final target = await _store.restoredAudioPath(id);
    await cloud.downloadAudio(id, target);
    if (ref.mounted) _replace(id, (r) => r.copyWith(filePath: target));
    return target;
  }

  /// Adds a recording and returns its id.
  String add({
    required String name,
    required Duration duration,
    String? filePath,
    DateTime? at,
    String? folder,
    bool named = false,
    List<Duration> marks = const [],
    bool video = false,
    List<VideoFrame> frames = const [],
    String? transcript,
  }) {
    final createdAt = at ?? DateTime.now();
    final inFolder = folder?.trim() ?? '';
    ref
        .read(usageDataProvider)
        .count(UsageEvent.recordingSaved(duration, video: video));
    final id = createdAt.microsecondsSinceEpoch.toString();
    state = [
      Recording(
        id: id,
        name: name,
        duration: duration,
        createdAt: createdAt,
        filePath: filePath,
        folder: inFolder.isEmpty ? null : inFolder,
        named: named,
        marks: marks,
        video: video,
        frames: frames,
        transcript: transcript,
      ),
      ...state,
    ];
    _persist();
    _changed(id);
    return id;
  }

  Recording? byId(String id) {
    for (final r in state) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Replaces action item [index] of recording [id] with `change(item)`;
  /// no-op if either is gone.
  void updateTask(
    String id,
    int index,
    ActionItem Function(ActionItem a) change,
  ) {
    final summary = byId(id)?.summary;
    if (summary == null || index < 0 || index >= summary.actionItems.length) {
      return;
    }
    final items = [...summary.actionItems];
    items[index] = change(items[index]);
    update(
      id,
      (r) => r.copyWith(summary: summary.copyWith(actionItems: items)),
    );
  }

  /// Replaces the recording [id] with `change(recording)`; no-op if it's gone.
  void update(String id, Recording Function(Recording r) change) {
    if (byId(id) == null) return;
    _replace(id, change);
    _changed(id);
  }

  void setStarred(String id, {required bool starred}) =>
      update(id, (r) => r.copyWith(starred: starred));

  /// Files [id] in [folder]; null or blank takes it out of any folder.
  void moveToFolder(String id, String? folder) {
    final name = folder?.trim() ?? '';
    update(
      id,
      (r) => name.isEmpty
          ? r.copyWith(clearFolder: true)
          : r.copyWith(folder: name),
    );
  }

  /// Gives every recording in folder [from] the folder [to] instead.
  void renameFolder(String from, String to) {
    final name = to.trim();
    if (name.isEmpty || name == from) return;
    for (final r in [...state]) {
      if (r.folder == from) update(r.id, (r) => r.copyWith(folder: name));
    }
  }

  /// Takes every recording out of [folder]; the recordings stay.
  void removeFolder(String folder) {
    for (final r in [...state]) {
      if (r.folder == folder) {
        update(r.id, (r) => r.copyWith(clearFolder: true));
      }
    }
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
      _deleteAttachmentFiles(r.attachments);
      _deleteFrameFiles(r.frames);
    }
    _deletedHere([id]);
  }

  /// Deletes every recording and its audio, here and in the backup.
  void removeAll() {
    final ids = [for (final r in state) r.id];
    _wipeLocal();
    _deletedHere(ids);
  }

  /// After the account was deleted (its backup went first, through
  /// [CloudSync.deleteAccount]): forgets its recordings on this device.
  void forgetAccount() {
    _wipeLocal();
    _sync = const SyncState();
    _saveSync();
    ref.read(syncStatusProvider.notifier).set(SyncStatus.off);
  }

  /// Keeps [picked] with recording [id], up to the plan's number of files
  /// in all ([attachmentLimitProvider]).
  /// Files of a kind that can't be read, too big, or past the limit are
  /// skipped.
  Future<({List<Attachment> added, int skipped})> attach(
    String id,
    List<PickedFile> picked,
  ) async {
    final files = ref.read(attachmentFilesProvider);
    final room =
        ref.read(attachmentLimitProvider) -
        (state.where((r) => r.id == id).firstOrNull?.attachments.length ?? 0);
    final added = <Attachment>[];
    for (final p in picked) {
      final type = attachmentType(p.name);
      if (added.length >= room ||
          type == null ||
          p.bytes.isEmpty ||
          p.bytes.length > maxAttachmentBytes(type.kind)) {
        continue;
      }
      final ext = p.name.substring(p.name.lastIndexOf('.') + 1).toLowerCase();
      final now = DateTime.now();
      added.add(
        Attachment(
          id: '${now.microsecondsSinceEpoch}_${added.length}',
          name: p.name,
          kind: type.kind,
          mediaType: type.mediaType,
          file: await files.save(p.bytes, ext),
          bytes: p.bytes.length,
          addedAt: now,
        ),
      );
    }
    if (added.isNotEmpty) {
      if (!state.any((r) => r.id == id)) {
        // The recording went away while the files were being saved.
        _deleteAttachmentFiles(added);
        return (added: const <Attachment>[], skipped: picked.length);
      }
      update(id, (r) => r.copyWith(attachments: [...r.attachments, ...added]));
    }
    return (added: added, skipped: picked.length - added.length);
  }

  /// Takes attachment [attachmentId] off recording [id] and deletes its file.
  void detach(String id, String attachmentId) {
    final r = state.where((r) => r.id == id).firstOrNull;
    final gone = r?.attachments.where((a) => a.id == attachmentId).toList();
    if (r == null || gone == null || gone.isEmpty) return;
    update(
      id,
      (r) => r.copyWith(
        attachments: [
          for (final a in r.attachments)
            if (a.id != attachmentId) a,
        ],
      ),
    );
    _deleteAttachmentFiles(gone);
  }

  /// Deletes an audio file that was never added to the list.
  Future<void> deleteOrphanAudio(String path) => _store.deleteAudio(path);

  /// Waits for queued writes; for tests.
  Future<void> flush() async {
    while (_syncing) {
      await Future<void>.delayed(Duration.zero);
    }
    await _pending;
  }

  void _replace(String id, Recording Function(Recording r) change) {
    state = [
      for (final r in state)
        if (r.id == id) change(r) else r,
    ];
    _persist();
  }

  void _changed(String id) {
    _sync = _sync.copyWith(dirty: {..._sync.dirty, id});
    _saveSync();
    unawaited(_syncNow());
  }

  void _deletedHere(List<String> ids) {
    if (ids.isEmpty) return;
    _sync = _sync.copyWith(
      dirty: _sync.dirty.difference(ids.toSet()),
      deleted: {..._sync.deleted, ...ids},
    );
    _saveSync();
    unawaited(_syncNow());
  }

  /// Removes every recording and its audio from this device only.
  void _wipeLocal() {
    final removed = state;
    state = const [];
    _persist();
    for (final r in removed) {
      if (r.filePath != null) unawaited(_store.deleteAudio(r.filePath!));
      _deleteAttachmentFiles(r.attachments);
      _deleteFrameFiles(r.frames);
    }
  }

  void _deleteFrameFiles(List<VideoFrame> frames) {
    final files = ref.read(attachmentFilesProvider);
    for (final f in frames) {
      unawaited(files.delete(f.file));
    }
  }

  void _deleteAttachmentFiles(List<Attachment> attachments) {
    final files = ref.read(attachmentFilesProvider);
    for (final a in attachments) {
      unawaited(files.delete(a.file));
    }
  }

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

  void _saveSync() {
    final snapshot = _sync;
    _pending = _pending
        .then((_) => _store.saveSync(snapshot))
        .catchError(
          (Object e, StackTrace st) =>
              debugPrint('Saving backup state failed: $e\n$st'),
        );
  }
}

final recordingsProvider =
    NotifierProvider<RecordingsRepository, List<Recording>>(
      RecordingsRepository.new,
    );

/// Space the saved audio takes on this device, in bytes.
final FutureProvider<int> storageUsageProvider =
    FutureProvider.autoDispose<int>((ref) {
      final paths = [
        for (final r in ref.watch(recordingsProvider))
          if (r.filePath != null) r.filePath!,
      ];
      return ref.read(recordingsStoreProvider).audioBytes(paths);
    });

final weeklyActivityProvider = Provider<WeeklyActivity>((ref) {
  final all = ref.watch(recordingsProvider);
  final weekAgo = DateTime.now().subtract(const Duration(days: 7));
  final recent = all.where((r) => r.createdAt.isAfter(weekAgo));
  return WeeklyActivity(
    recordings: recent.length,
    recorded: recent.fold(Duration.zero, (sum, r) => sum + r.duration),
    summaries: recent.where((r) => r.summary != null).length,
  );
});

/// The folders in use, sorted by name.
/// Every folder: those recordings are in, and those the user made that
/// may still be empty.
final foldersProvider = Provider<List<String>>((ref) {
  final names = {
    for (final r in ref.watch(recordingsProvider)) ?r.folder,
    ...ref.watch(settingsProvider.select((s) => s.folders)),
  }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return names;
});
