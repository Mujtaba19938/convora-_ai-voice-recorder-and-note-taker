import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:offline_speech/src/types.dart';

final class _Job extends Opaque;

typedef _JobPtr = Pointer<_Job>;
typedef _RunNative = Int32 Function(
  _JobPtr,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _RunDart = int Function(
  _JobPtr,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);

/// The C functions of `src/offline_speech.h`. Each isolate opens its own.
class _Library {
  new(String path) : this._(DynamicLibrary.open(path));

  new _(DynamicLibrary lib)
    : create = lib.lookupFunction<_JobPtr Function(), _JobPtr Function()>(
        'os_new',
      ),
      free = lib.lookupFunction<Void Function(_JobPtr), void Function(_JobPtr)>(
        'os_free',
      ),
      cancel = lib
          .lookupFunction<Void Function(_JobPtr), void Function(_JobPtr)>(
            'os_cancel',
          ),
      progress = lib
          .lookupFunction<Int32 Function(_JobPtr), int Function(_JobPtr)>(
            'os_progress',
          ),
      run = lib.lookupFunction<_RunNative, _RunDart>('os_run'),
      result = lib
          .lookupFunction<
            Pointer<Utf8> Function(_JobPtr),
            Pointer<Utf8> Function(_JobPtr)
          >('os_result');

  final _JobPtr Function() create;
  final void Function(_JobPtr) free;
  final void Function(_JobPtr) cancel;
  final int Function(_JobPtr) progress;
  final _RunDart run;
  final Pointer<Utf8> Function(_JobPtr) result;
}

abstract final class OfflineSpeech {
  static const _channel = MethodChannel('com.convora.offline_speech');

  static bool get isSupported => Platform.isAndroid;

  /// What this phone has; [dir] is where the model would be kept.
  static Future<PhoneFacts> phone(String dir) async {
    final facts = (await _channel.invokeMapMethod<String, Object?>('phone', {
      'dir': dir,
    }))!;
    return PhoneFacts(
      arm64: facts['arm64']! as bool,
      totalMemory: facts['totalMemory']! as int,
      freeMemory: facts['freeMemory']! as int,
      freeSpace: facts['freeSpace']! as int,
      metered: facts['metered']! as bool,
    );
  }

  /// Writes the sound of the audio or video [source] to [out], the way
  /// [start] reads it. Throws [SpeechException] when Android can't.
  static Future<void> decode(String source, String out) async {
    try {
      await _channel.invokeMethod<void>('decode', {
        'source': source,
        'out': out,
      });
    } on PlatformException {
      throw const SpeechException(SpeechError.sound);
    }
  }

  /// Transcribes [pcm] (from [decode]) with the ggml model file [model].
  /// [language] is an ISO 639-1 code, or null to detect it.
  ///
  /// [library] and [cpuDir] are only for running it off a phone.
  static SpeechRun start({
    required String model,
    required String pcm,
    String? language,
    String library = 'liboffline_speech.so',
    String cpuDir = '',
  }) => SpeechRun._(library, model, pcm, language ?? '', cpuDir);
}

/// One transcription under way, on its own isolate.
class SpeechRun {
  new _(
    String library,
    String model,
    String pcm,
    String language,
    String cpuDir,
  ) : _lib = _Library(library) {
    _job = _lib.create();
    result = _finish(
      _work(library, _job.address, model, pcm, language, cpuDir),
    );
  }

  final _Library _lib;
  late final _JobPtr _job;
  bool _done = false;
  int _last = 0;

  /// The pieces heard, or a [SpeechException].
  late final Future<List<SpeechPiece>> result;

  /// 0 to 100.
  int get progress => _done ? _last : _last = _lib.progress(_job);

  /// Stops within a second or so; [result] then fails as cancelled.
  void cancel() {
    if (!_done) _lib.cancel(_job);
  }

  Future<List<SpeechPiece>> _finish(Future<(int, String)> work) async {
    try {
      final (code, json) = await work;
      if (code != 0) {
        throw SpeechException(
          SpeechError.values[(code - 1).clamp(
            0,
            SpeechError.values.length - 1,
          )],
        );
      }
      final pieces =
          (jsonDecode(json) as Map<String, Object?>)['segments']!
              as List<Object?>;
      return [
        for (final p in pieces.cast<Map<String, Object?>>())
          (
            start: p['s']! as int,
            end: p['e']! as int,
            text: (p['t']! as String).trim(),
          ),
      ];
    } finally {
      _last = _lib.progress(_job);
      _done = true;
      _lib.free(_job);
    }
  }

  /// Static, so the isolate takes only these values along.
  static Future<(int, String)> _work(
    String library,
    int job,
    String model,
    String pcm,
    String language,
    String cpuDir,
  ) => Isolate.run(() {
    final lib = _Library(library);
    final pointer = _JobPtr.fromAddress(job);
    return using((arena) {
      final code = lib.run(
        pointer,
        model.toNativeUtf8(allocator: arena),
        pcm.toNativeUtf8(allocator: arena),
        language.toNativeUtf8(allocator: arena),
        cpuDir.toNativeUtf8(allocator: arena),
      );
      if (code != 0) return (code, '');
      // Whisper can cut a letter in two between pieces.
      final text = lib.result(pointer);
      return (
        0,
        utf8.decode(
          text.cast<Uint8>().asTypedList(text.length),
          allowMalformed: true,
        ),
      );
    });
  });
}
