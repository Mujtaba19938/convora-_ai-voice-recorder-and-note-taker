import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:convora/core/config.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// The downloaded file isn't the one it should be.
class SpeechModelDamaged implements Exception {
  const new();
}

/// The speech model's file on this phone.
abstract interface class SpeechModelStore {
  /// The whole download, in bytes.
  int get size;

  /// Where the model is kept, and its download meanwhile.
  Future<String> directory();

  /// The finished model's path, or null when it isn't here.
  Future<String?> find();

  /// How much of an unfinished download is here, in bytes.
  Future<int> partial();

  /// Downloads the model, going on from where an earlier try stopped.
  /// [onProgress] gets the bytes here so far. Completing [cancel] stops it
  /// and keeps what's here; it then returns null.
  Future<String?> download({
    required void Function(int bytes) onProgress,
    required Future<void> cancel,
  });

  /// Removes the model and any unfinished download.
  Future<void> delete();
}

/// Keeps the model in the app's own files, which Android never backs up
/// (`allowBackup` is off) and clears only with the app.
class FileSpeechModelStore implements SpeechModelStore {
  new({
    http.Client? client,
    Future<Directory> Function()? base,
    Uri? url,
    this.size = AppConfig.speechModelSize,
    this._sha256 = AppConfig.speechModelSha256,
  }) : _client = client ?? http.Client(),
       _base = base ?? getApplicationSupportDirectory,
       _url = url ?? AppConfig.speechModelUrl;

  final http.Client _client;
  final Future<Directory> Function() _base;
  final Uri _url;
  final String _sha256;

  @override
  final int size;

  /// Nothing arriving for this long counts as a lost connection.
  static const _stall = Duration(seconds: 30);

  @override
  Future<String> directory() async {
    final dir = Directory('${(await _base()).path}/speech');
    await dir.create(recursive: true);
    return dir.path;
  }

  /// Named after its contents, so a new model never passes for an old one.
  Future<File> _file() async =>
      File('${await directory()}/${_sha256.substring(0, 12)}.bin');

  Future<File> _part() async => File('${(await _file()).path}.part');

  @override
  Future<String?> find() async {
    final file = await _file();
    // It's checked in full before it gets this name.
    return file.existsSync() && file.lengthSync() == size ? file.path : null;
  }

  @override
  Future<int> partial() async {
    final part = await _part();
    return part.existsSync() ? part.lengthSync() : 0;
  }

  @override
  Future<String?> download({
    required void Function(int bytes) onProgress,
    required Future<void> cancel,
  }) async {
    if (await find() case final path?) return path;
    var cancelled = false;
    final stop = Completer<void>();
    unawaited(
      cancel.then((_) {
        cancelled = true;
        if (!stop.isCompleted) stop.complete();
      }),
    );
    final part = await _part();
    var have = await partial();
    if (have > size) {
      await part.delete();
      have = 0;
    }
    if (have < size) {
      final request = http.AbortableRequest(
        'GET',
        _url,
        abortTrigger: stop.future,
      );
      if (have > 0) request.headers['Range'] = 'bytes=$have-';
      try {
        final response = await _client.send(request).timeout(_stall);
        if (response.statusCode == 200) {
          have = 0; // the whole file again
        } else if (response.statusCode != 206) {
          throw HttpException('Download answered ${response.statusCode}');
        }
        final file = await part.open(
          mode: have == 0 ? FileMode.write : FileMode.append,
        );
        try {
          // One piece at a time, so nothing piles up in memory.
          await for (final chunk in response.stream.timeout(_stall)) {
            await file.writeFrom(chunk);
            have += chunk.length;
            onProgress(have);
          }
        } finally {
          await file.close();
        }
      } on http.RequestAbortedException {
        if (cancelled) return null;
        rethrow;
      }
      if (cancelled) return null;
      if (have < size) throw const HttpException('The download was cut off');
    }
    if (await _hash(part.path) != _sha256) {
      await part.delete();
      throw const SpeechModelDamaged();
    }
    if (cancelled) return null;
    return (await part.rename((await _file()).path)).path;
  }

  /// Off the UI's isolate: it takes a few seconds for a file this big.
  static Future<String> _hash(String path) => Isolate.run(
    () async => (await sha256.bind(File(path).openRead()).first).toString(),
  );

  @override
  Future<void> delete() async {
    final dir = Directory(await directory());
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}

/// A model that "downloads" as the test says.
class FakeSpeechModelStore implements SpeechModelStore {
  @override
  int get size => 474000000;

  /// Whether the model is on the phone.
  bool present = false;
  int have = 0;

  /// Thrown by the next download, then cleared.
  Exception? error;

  /// When set, a download waits for it (or for its cancel) to finish.
  Completer<void>? gate;

  /// Where the download is while it waits at [gate].
  void Function(int bytes)? report;
  int downloads = 0;

  @override
  Future<String> directory() async => '/speech';

  @override
  Future<String?> find() async => present ? '/speech/model.bin' : null;

  @override
  Future<int> partial() async => have;

  @override
  Future<String?> download({
    required void Function(int bytes) onProgress,
    required Future<void> cancel,
  }) async {
    downloads++;
    report = (bytes) {
      have = bytes;
      onProgress(bytes);
    };
    var cancelled = false;
    if (gate case final gate?) {
      await Future.any([gate.future, cancel.then((_) => cancelled = true)]);
    }
    if (cancelled) return null;
    if (error case final e?) {
      error = null;
      throw e;
    }
    have = 0;
    present = true;
    return '/speech/model.bin';
  }

  @override
  Future<void> delete() async {
    present = false;
    have = 0;
  }
}

final speechModelStoreProvider = Provider<SpeechModelStore>(
  (ref) => FileSpeechModelStore(),
);
