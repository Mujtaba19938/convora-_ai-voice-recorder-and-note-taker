import 'package:offline_speech/src/types.dart';

/// Stands in where there is no native library, such as on the web.
abstract final class OfflineSpeech {
  static const bool isSupported = false;

  static Future<PhoneFacts> phone(String dir) => throw UnsupportedError('');

  static Future<void> decode(String source, String out) =>
      throw UnsupportedError('');

  static SpeechRun start({
    required String model,
    required String pcm,
    String? language,
  }) => throw UnsupportedError('');
}

abstract final class SpeechRun {
  Future<List<SpeechPiece>> get result;
  int get progress;
  void cancel();
}
