import 'dart:async';
import 'dart:io';

import 'package:convora/features/offline/speech_model.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// Against a real local server, so no widget tests here: they would block it.
void main() {
  final whole = List<int>.generate(300000, (i) => i * 7 % 251);
  late HttpServer server;
  late Directory dir;
  final ranges = <String?>[];

  /// How much is sent before the line drops; null for all of it.
  int? cutAfter;

  FileSpeechModelStore store({String? sha}) => FileSpeechModelStore(
    base: () async => dir,
    url: Uri.parse('http://localhost:${server.port}/model.bin'),
    size: whole.length,
    sha256: sha ?? sha256.convert(whole).toString(),
  );

  setUp(() async {
    ranges.clear();
    cutAfter = null;
    dir = await Directory.systemTemp.createTemp('speech');
    server = await HttpServer.bind('localhost', 0)
      ..listen((request) async {
        final range = request.headers.value('range');
        ranges.add(range);
        final from = range == null
            ? 0
            : int.parse(RegExp(r'\d+').firstMatch(range)![0]!);
        final body = whole.sublist(from);
        final response = request.response
          ..statusCode = range == null ? 200 : 206
          ..contentLength = body.length;
        if (cutAfter case final n?) {
          final socket = await response.detachSocket();
          socket.add(body.sublist(0, n));
          await socket.flush();
          await socket.close();
        } else {
          response.add(body);
          await response.close();
        }
      });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('goes on from where it was cut off', () async {
    final never = Completer<void>().future;
    cutAfter = 100000;
    final s = store();
    await expectLater(
      s.download(onProgress: (_) {}, cancel: never),
      throwsA(isA<Exception>()),
    );
    expect(await s.find(), isNull);
    final have = await s.partial();
    expect(have, greaterThan(0));

    cutAfter = null;
    final seen = <int>[];
    final path = await s.download(onProgress: seen.add, cancel: never);
    expect(ranges, [null, 'bytes=$have-']);
    expect(seen.last, whole.length);
    expect(File(path!).readAsBytesSync(), whole);
    expect(await s.find(), path);

    await s.delete();
    expect(await s.find(), isNull);
    expect(await s.partial(), 0);
  });

  test('a damaged file is thrown away', () async {
    final s = store(sha: 'f' * 64);
    await expectLater(
      s.download(onProgress: (_) {}, cancel: Completer<void>().future),
      throwsA(isA<SpeechModelDamaged>()),
    );
    expect(await s.partial(), 0);
  });

  test('stopping it keeps what is here', () async {
    final stop = Completer<void>();
    final s = store();
    final path = await s.download(
      onProgress: (_) => stop.isCompleted ? null : stop.complete(),
      cancel: stop.future,
    );
    expect(path, isNull);
    expect(await s.find(), isNull);
  });
}
