/// What the phone has to offer the speech model, in bytes.
class PhoneFacts {
  const new({
    required this.arm64,
    required this.totalMemory,
    required this.freeMemory,
    required this.freeSpace,
    required this.metered,
  });

  final bool arm64;
  final int totalMemory;
  final int freeMemory;

  /// Room for files where the model goes.
  final int freeSpace;

  /// Whether the connection now is one people pay for by use, such as
  /// mobile data.
  final bool metered;
}

/// One timed piece of speech, in milliseconds from the start.
typedef SpeechPiece = ({int start, int end, String text});

/// Why the phone couldn't transcribe.
enum SpeechError {
  cancelled,
  model,
  sound,
  failed,

  /// Neither Urdu nor English, as far as the model can tell.
  language,
}

class SpeechException implements Exception {
  const new(this.error);

  final SpeechError error;

  @override
  String toString() => 'SpeechException(${error.name})';
}
