import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// A recording as the cloud backup holds it.
@immutable
class CloudRecording {
  const new({required this.id, required this.data, required this.hasAudio});

  final String id;

  /// The recording's JSON, without local-only fields.
  final Map<String, Object?> data;

  /// Whether the backup also holds the audio.
  final bool hasAudio;
}

/// Why a backup call failed; the next sync tries again.
final class CloudSyncFailure implements Exception {
  const new(this.reason);

  final String reason;

  /// Whether the server said backup isn't part of the user's plan.
  bool get notInPlan => reason.startsWith('HTTP 402');

  @override
  String toString() => 'CloudSyncFailure($reason)';
}

/// A chat as the cloud keeps it. `deleted`: removed on another phone (then
/// `data` is empty).
typedef CloudChat = ({
  String id,
  Map<String, Object?> data,
  DateTime updatedAt,
  bool deleted,
});

/// The signed-in user's recordings backup.
///
/// Every call throws [CloudSyncFailure] when it can't finish.
abstract interface class CloudSync {
  Future<List<CloudRecording>> list();

  /// Saves [data] for recording [id], with the audio at [audioPath] if given.
  Future<void> put(String id, Map<String, Object?> data, {String? audioPath});

  /// Saves the backed-up audio of [id] to [toPath].
  Future<void> downloadAudio(String id, String toPath);

  Future<void> delete(List<String> ids);

  /// Deletes everything the server keeps for the signed-in user: the
  /// backup, usage counts, plan records and AI reports. Called before the
  /// account itself is deleted.
  Future<void> deleteAccount();

  /// Sends a report about AI-made content ([kind]: chat, summary, notes or
  /// transcript) for review.
  Future<void> report({
    required String kind,
    required String text,
    String? recordingId,
  });

  /// Every chat in the cloud, deleted ones as markers. On every plan.
  Future<List<CloudChat>> chatList();

  /// Saves [chats] (at most 50), each as its `data` edited at its
  /// `updatedAt`.
  /// Returns the ids the cloud kept its own, newer version of.
  Future<Set<String>> chatPut(
    List<({String id, Map<String, Object?> data, DateTime updatedAt})> chats,
  );

  /// Deletes chats [ids] everywhere.
  Future<void> chatDelete(List<String> ids);
}

/// Talks to the `sync-*` routes of the `convora-ai` Edge Function.
class HttpCloudSync implements CloudSync {
  new({
    required this.baseUrl,
    required this.apiKey,
    required this._userToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final Future<String?> Function() _userToken;
  final http.Client _client;

  Uri _route(String name) =>
      Uri.parse('$baseUrl/functions/v1/convora-ai/$name');

  Future<Map<String, String>> _auth([String? token]) async {
    final user = token ?? await _userToken();
    if (user == null) throw const CloudSyncFailure('signed out');
    return {
      'apikey': apiKey,
      'Authorization': 'Bearer $apiKey',
      'X-User-Token': user,
    };
  }

  Future<Map<String, Object?>> _post(
    String route,
    Map<String, Object?> body, {
    String? token,
  }) async {
    final headers = {...await _auth(token), 'Content-Type': 'application/json'};
    final response = await _guard(
      () =>
          _client.post(_route(route), headers: headers, body: jsonEncode(body)),
      const Duration(seconds: 30),
    );
    return _decode(response);
  }

  @override
  Future<List<CloudRecording>> list() async {
    final body = await _post('sync-list', const {});
    final items = body['recordings'];
    if (items is! List) throw const CloudSyncFailure('bad reply');
    return [
      for (final item in items)
        if (item case {
          'id': final String id,
          'data': final Map<String, Object?> data,
        })
          CloudRecording(
            id: id,
            data: data,
            hasAudio: item['hasAudio'] == true,
          ),
    ];
  }

  @override
  Future<void> put(
    String id,
    Map<String, Object?> data, {
    String? audioPath,
  }) async {
    final request = http.MultipartRequest('POST', _route('sync-put'))
      ..headers.addAll(await _auth())
      ..fields.addAll({'id': id, 'data': jsonEncode(data)});
    if (audioPath != null) {
      request.files.add(await http.MultipartFile.fromPath('audio', audioPath));
    }
    final response = await _guard(
      () => _client.send(request).then(http.Response.fromStream),
      const Duration(minutes: 5),
    );
    _decode(response);
  }

  @override
  Future<void> downloadAudio(String id, String toPath) async {
    final body = await _post('sync-audio', {'id': id});
    final url = body['url'];
    if (url is! String) throw const CloudSyncFailure('bad reply');
    final response = await _guard(
      () => _client.get(Uri.parse(url)),
      const Duration(minutes: 5),
    );
    if (response.statusCode != 200) {
      throw CloudSyncFailure('download ${response.statusCode}');
    }
    final file = File(toPath);
    final tmp = File('$toPath.part');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsBytes(response.bodyBytes);
    await tmp.rename(file.path);
  }

  @override
  Future<void> delete(List<String> ids) async {
    // The server takes at most 1000 at a time.
    for (var i = 0; i < ids.length; i += 1000) {
      final end = i + 1000 < ids.length ? i + 1000 : ids.length;
      await _post('sync-delete', {'ids': ids.sublist(i, end)});
    }
  }

  @override
  Future<void> deleteAccount() async {
    await _post('account-delete', const {});
  }

  @override
  Future<void> report({
    required String kind,
    required String text,
    String? recordingId,
  }) async {
    await _post('report', {
      'kind': kind,
      'text': text.length > 4000 ? text.substring(0, 4000) : text,
      'recordingId': ?recordingId,
    });
  }

  @override
  Future<List<CloudChat>> chatList() async {
    final body = await _post('chat-list', const {});
    final items = body['chats'];
    if (items is! List) throw const CloudSyncFailure('bad reply');
    return [
      for (final item in items)
        if (item case {'id': final String id, 'updatedAtMs': final int at})
          (
            id: id,
            data: switch (item['data']) {
              final Map<String, Object?> d => d,
              _ => const <String, Object?>{},
            },
            updatedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
            deleted: item['deleted'] == true,
          ),
    ];
  }

  @override
  Future<Set<String>> chatPut(
    List<({String id, Map<String, Object?> data, DateTime updatedAt})> chats,
  ) async {
    final body = await _post('chat-put', {
      'chats': [
        for (final c in chats)
          {
            'id': c.id,
            'data': c.data,
            'updatedAtMs': c.updatedAt.millisecondsSinceEpoch,
          },
      ],
    });
    return {
      if (body['kept'] case final List<Object?> kept)
        for (final id in kept)
          if (id is String) id,
    };
  }

  @override
  Future<void> chatDelete(List<String> ids) async {
    for (var i = 0; i < ids.length; i += 1000) {
      final end = i + 1000 < ids.length ? i + 1000 : ids.length;
      await _post('chat-delete', {'ids': ids.sublist(i, end)});
    }
  }

  Future<http.Response> _guard(
    Future<http.Response> Function() call,
    Duration timeout,
  ) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const CloudSyncFailure('timeout');
    } on http.ClientException catch (e) {
      throw CloudSyncFailure('network: ${e.message}');
    } on SocketException catch (e) {
      throw CloudSyncFailure('network: ${e.message}');
    }
  }

  Map<String, Object?> _decode(http.Response response) {
    Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      body = null;
    }
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        body is Map<String, Object?>) {
      return body;
    }
    final code = body is Map && body['error'] is Map
        ? (body['error'] as Map)['code']
        : null;
    throw CloudSyncFailure('HTTP ${response.statusCode} ${code ?? ''}'.trim());
  }
}

/// In-memory backup for tests.
class FakeCloudSync implements CloudSync {
  /// What the backup holds, by recording id.
  final records = <String, CloudRecording>{};

  /// Audio paths uploaded, in order.
  final uploadedAudio = <String>[];

  /// Paths audio was downloaded to, in order.
  final downloads = <String>[];

  /// How many times [deleteAccount] ran.
  int accountDeletes = 0;

  /// Reports sent, as (kind, text, recordingId).
  final reports = <(String, String, String?)>[];

  /// The chats in the cloud, by id.
  final chats = <String, CloudChat>{};

  /// How many chat-put calls were made.
  int chatPuts = 0;

  /// While true, every call fails.
  bool offline = false;

  void _check() {
    if (offline) throw const CloudSyncFailure('offline');
  }

  @override
  Future<List<CloudRecording>> list() async {
    _check();
    return records.values.toList();
  }

  @override
  Future<void> put(
    String id,
    Map<String, Object?> data, {
    String? audioPath,
  }) async {
    _check();
    if (audioPath != null) uploadedAudio.add(audioPath);
    records[id] = CloudRecording(
      id: id,
      data: data,
      hasAudio: audioPath != null || (records[id]?.hasAudio ?? false),
    );
  }

  @override
  Future<void> downloadAudio(String id, String toPath) async {
    _check();
    if (records[id]?.hasAudio != true) {
      throw const CloudSyncFailure('no audio');
    }
    downloads.add(toPath);
  }

  @override
  Future<void> delete(List<String> ids) async {
    _check();
    ids.forEach(records.remove);
  }

  @override
  Future<void> deleteAccount() async {
    _check();
    accountDeletes++;
    records.clear();
  }

  @override
  Future<void> report({
    required String kind,
    required String text,
    String? recordingId,
  }) async {
    _check();
    reports.add((kind, text, recordingId));
  }

  @override
  Future<List<CloudChat>> chatList() async {
    _check();
    return chats.values.toList();
  }

  @override
  Future<Set<String>> chatPut(
    List<({String id, Map<String, Object?> data, DateTime updatedAt})> list,
  ) async {
    _check();
    chatPuts++;
    final kept = <String>{};
    for (final c in list) {
      final there = chats[c.id];
      if (there != null && !there.updatedAt.isBefore(c.updatedAt)) {
        kept.add(c.id);
        continue;
      }
      chats[c.id] = (
        id: c.id,
        data: c.data,
        updatedAt: c.updatedAt,
        deleted: false,
      );
    }
    return kept;
  }

  @override
  Future<void> chatDelete(List<String> ids) async {
    _check();
    for (final id in ids) {
      chats[id] = (
        id: id,
        data: const {},
        updatedAt: DateTime.now(),
        deleted: true,
      );
    }
  }
}

/// The backup, or null when this build has no backend.
final cloudSyncProvider = Provider<CloudSync?>(
  (ref) => AppConfig.hasBackend
      ? HttpCloudSync(
          baseUrl: AppConfig.supabaseUrl,
          apiKey: AppConfig.supabaseKey,
          userToken: () => ref.read(authServiceProvider).idToken(),
        )
      : null,
);

/// How the backup is doing, for Settings.
/// Where the backup stands. [notInPlan]: the user's plan has no backup.
enum SyncStatus { off, syncing, synced, failed, notInPlan }

class SyncStatusNotifier extends Notifier<SyncStatus> {
  @override
  SyncStatus build() => SyncStatus.off;

  // A plain setter would read as a field; this is a state change.
  // ignore: use_setters_to_change_properties
  void set(SyncStatus status) => state = status;
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);
