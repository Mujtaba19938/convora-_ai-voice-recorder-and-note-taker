import 'package:convora/features/ai/ai_models.dart';

/// "Music" in the languages the app offers and Whisper's usual tags.
const _soundLabels = {
  'music',
  'musik',
  'musique',
  'música',
  'musica',
  'موسیقی', // Urdu, Persian
  'موسيقى', // Arabic
  'موسیقى',
  'संगीत', // Hindi
  'applause',
  'laughter',
  'silence',
  'noise',
};

/// A run of the same line longer than this is Whisper repeating itself.
const _maxRepeats = 2;

final _marks = RegExp(
  r'''[\[\](){}♪♫♬♩*_.,!?؟،۔:;"'«»“”‘’\-–—…]''',
  unicode: true,
);

/// Lower case, without brackets, music notes, punctuation or spaces.
String _bare(String text) => text
    .toLowerCase()
    .replaceAll(_marks, '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Drops what Whisper makes up in silence and music: sound labels, and the
/// same line over and over. The same rules as the server's
/// `transcript_clean.ts`, for transcripts made on the phone.
Transcription cleanTranscript(List<TranscriptSegment> segments) {
  final kept = <TranscriptSegment>[];
  var last = '';
  var run = 0;
  for (final s in segments) {
    final bare = _bare(s.text);
    if (bare.isEmpty || _soundLabels.contains(bare)) continue;
    run = bare == last ? run + 1 : 1;
    last = bare;
    if (run <= _maxRepeats) kept.add(s);
  }
  return (
    text: [for (final s in kept) s.text].join(' ').trim(),
    segments: kept,
  );
}
