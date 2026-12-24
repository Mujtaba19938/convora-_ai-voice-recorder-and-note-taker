/// Speech to text on the phone itself: whisper.cpp behind a small Dart API.
/// Android (64-bit ARM) only; elsewhere `OfflineSpeech.isSupported` is false.
library;

export 'src/types.dart';
export 'src/unsupported.dart' if (dart.library.ffi) 'src/native.dart';
