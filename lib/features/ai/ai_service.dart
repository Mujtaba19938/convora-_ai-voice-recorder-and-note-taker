import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Turns recordings into transcripts and summaries.
///
/// Implementations throw [AiFailure] for anything the user should see.
abstract interface class AiService {
  /// Transcribes the audio at [audioPath]. [language] is an ISO 639-1 code
  /// for the spoken language, or null to detect it. [duration] lets the
  /// server check the plan's limits before it starts. A [question] spoken in
  /// the chat doesn't use up a transcription.
  Future<Transcription> transcribe(
    String audioPath, {
    String? language,
    Duration? duration,
    bool question = false,
  });

  /// Summarizes [transcript]. [recordedAt] lets the AI turn "Friday" or
  /// "kal" into a due date.
  Future<AiSummary> summarize(
    String transcript, {
    String? name,
    DateTime? recordedAt,
    List<AiFrame> frames = const [],
  });

  /// Writes [transcript] out again as [target]: `roman_urdu`, `urdu` or
  /// `english` (see [TranscriptScript.target]).
  Future<String> rewrite(String transcript, String target);

  /// Turns [transcript] into notes in [style], e.g. meeting minutes, reading
  /// [files] (photos of slides, documents) along with it.
  Future<StyledNote> makeNotes(
    String transcript,
    NoteStyle style, {
    String? name,
    DateTime? recordedAt,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  });

  /// Answers the last user message in [messages] from [recordings], as a
  /// stream of text pieces. [focused] says the chat is about one recording;
  /// [files] are that recording's attachments.
  Stream<String> chat({
    required List<ChatMessage> messages,
    required List<Recording> recordings,
    required bool focused,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  });
}

/// The most recording text sent with one chat question.
const chatContextBudget = 300000;

/// [recordings] (newest first) as the chat route expects them.
///
/// Transcripts go in while they fit in [budget] characters; after that,
/// older recordings carry their summary only.
List<Map<String, Object?>> chatRecordingsJson(
  List<Recording> recordings, {
  int budget = chatContextBudget,
}) {
  var used = 0;
  final out = <Map<String, Object?>>[];
  for (final r in recordings) {
    final summary = r.summary?.toPlainText();
    final transcript = r.transcript?.trim();
    used += (summary?.length ?? 0) + r.name.length;
    final withTranscript =
        transcript != null &&
        transcript.isNotEmpty &&
        used + transcript.length <= budget;
    if (withTranscript) used += transcript.length;
    if (used > budget) break;
    out.add({
      'name': r.name,
      'date': chatDate(r.createdAt),
      'durationMin': (r.duration.inSeconds / 60 * 10).round() / 10,
      'summary': ?summary,
      if (withTranscript) 'transcript': transcript,
    });
  }
  return out;
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A local date and time the model reads easily, e.g. `Tue 2026-12-09 18:40`.
String chatDate(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${_weekdays[at.weekday - 1]} ${at.year}-${two(at.month)}-'
      '${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
}

/// What the user told onboarding, sent along to tune summaries.
typedef SummaryPreferences = ({SummaryStyle style, Set<UseCase> useCases});

/// Talks to the `convora-ai` Supabase Edge Function.
class HttpAiService implements AiService {
  new({
    required this.baseUrl,
    required this.apiKey,
    http.Client? client,
    Future<String?> Function()? userToken,
    this._preferences,
  }) : _client = client ?? http.Client(),
       _userToken = userToken ?? _noToken;

  final String baseUrl;
  final String apiKey;
  final http.Client _client;
  final Future<String?> Function() _userToken;
  final SummaryPreferences Function()? _preferences;

  static Future<String?> _noToken() async => null;

  Uri _route(String name) =>
      Uri.parse('$baseUrl/functions/v1/convora-ai/$name');

  /// The app key, plus the signed-in user's token when there is one.
  Future<Map<String, String>> _auth() async {
    final token = await _userToken();
    return {
      'apikey': apiKey,
      'Authorization': 'Bearer $apiKey',
      'X-User-Token': ?token,
    };
  }

  @override
  Future<Transcription> transcribe(
    String audioPath, {
    String? language,
    Duration? duration,
    bool question = false,
  }) async {
    final bytes = await _readAudio(audioPath);
    final request = http.MultipartRequest('POST', _route('transcribe'))
      ..headers.addAll(await _auth())
      ..fields.addAll({
        'language': ?language,
        if (duration != null) 'durationSec': '${duration.inSeconds}',
        if (question) 'purpose': 'chat',
      })
      ..files.add(
        http.MultipartFile.fromBytes(
          'audio',
          bytes,
          filename: kIsWeb ? 'recording.webm' : audioPath.split('/').last,
        ),
      );
    final response = await _send(
      () => _client.send(request).then(http.Response.fromStream),
      const Duration(seconds: 140),
    );
    final body = _decode(response);
    final text = (body['text'] as String?)?.trim() ?? '';
    return (text: text, segments: parseSegments(body['segments']));
  }

  @override
  Future<AiSummary> summarize(
    String transcript, {
    String? name,
    DateTime? recordedAt,
    List<AiFrame> frames = const [],
  }) async {
    final headers = {...await _auth(), 'Content-Type': 'application/json'};
    final prefs = _preferences?.call();
    final response = await _send(
      () => _client.post(
        _route('summarize'),
        headers: headers,
        body: jsonEncode({
          'transcript': transcript,
          'name': ?name,
          if (recordedAt != null) 'recordedAt': chatDate(recordedAt),
          if (prefs != null) ...{
            'style': prefs.style.name,
            'useCases': [for (final u in prefs.useCases) u.name],
          },
          if (frames.isNotEmpty) 'frames': aiFramesJson(frames),
        }),
      ),
      const Duration(seconds: 140),
    );
    return AiSummary.fromJson(_decode(response));
  }

  @override
  Future<StyledNote> makeNotes(
    String transcript,
    NoteStyle style, {
    String? name,
    DateTime? recordedAt,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) async {
    final headers = {...await _auth(), 'Content-Type': 'application/json'};
    final response = await _send(
      () => _client.post(
        _route('notes'),
        headers: headers,
        body: jsonEncode({
          'transcript': transcript,
          'style': style.name,
          'name': ?name,
          if (recordedAt != null) 'recordedAt': chatDate(recordedAt),
          if (files.isNotEmpty) 'files': aiFilesJson(files),
          if (frames.isNotEmpty) 'frames': aiFramesJson(frames),
        }),
      ),
      const Duration(seconds: 140),
    );
    final note = StyledNote.fromJson(_decode(response));
    if (note == null) throw const AiServerFailure('Unexpected reply.');
    return note;
  }

  @override
  Future<String> rewrite(String transcript, String target) async {
    final headers = {...await _auth(), 'Content-Type': 'application/json'};
    final response = await _send(
      () => _client.post(
        _route('rewrite'),
        headers: headers,
        body: jsonEncode({'transcript': transcript, 'target': target}),
      ),
      const Duration(seconds: 150),
    );
    final text = (_decode(response)['text'] as String?)?.trim() ?? '';
    if (text.isEmpty) throw const AiServerFailure('Unexpected reply.');
    return text;
  }

  @override
  Stream<String> chat({
    required List<ChatMessage> messages,
    required List<Recording> recordings,
    required bool focused,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) async* {
    final request = http.Request('POST', _route('chat'))
      ..headers.addAll({...await _auth(), 'Content-Type': 'application/json'})
      ..body = jsonEncode({
        // Date only, so the cached context stays the same all day.
        'today': chatDate(DateTime.now()).substring(0, 14),
        'scope': focused ? 'one' : 'all',
        'messages': [
          for (final m in messages) {'role': m.role.name, 'content': m.text},
        ],
        'recordings': chatRecordingsJson(recordings),
        if (focused && files.isNotEmpty) 'files': aiFilesJson(files),
        if (focused && frames.isNotEmpty) 'frames': aiFramesJson(frames),
      });
    try {
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        _decode(await http.Response.fromStream(response));
        throw AiServerFailure('Chat failed (${response.statusCode}).');
      }
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 90));
      await for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final Object? event;
        try {
          event = jsonDecode(line);
        } on FormatException {
          throw const AiServerFailure('Unexpected reply.');
        }
        if (event is! Map<String, Object?>) continue;
        if (event['t'] case final String piece) yield piece;
        if (event['error'] case final Map<String, Object?> error) {
          throw _failure(error['code'], error['message'], 200, error);
        }
        if (event['done'] == true) return;
      }
      // The connection closed before the answer finished.
      throw const AiNetworkFailure();
    } on TimeoutException {
      throw const AiNetworkFailure();
    } on http.ClientException {
      throw const AiNetworkFailure();
    } on SocketException {
      throw const AiNetworkFailure();
    }
  }

  Future<Uint8List> _readAudio(String path) async {
    if (kIsWeb) {
      final r = await _send(
        () => _client.get(Uri.parse(path)),
        const Duration(seconds: 30),
      );
      return r.bodyBytes;
    }
    return await File(path).readAsBytes();
  }

  Future<http.Response> _send(
    Future<http.Response> Function() call,
    Duration timeout,
  ) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const AiNetworkFailure();
    } on http.ClientException {
      throw const AiNetworkFailure();
    } on SocketException {
      throw const AiNetworkFailure();
    }
  }

  Map<String, Object?> _decode(http.Response response) {
    Map<String, Object?>? body;
    try {
      body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
    } on FormatException {
      body = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body == null) throw const AiServerFailure('Unexpected reply.');
      return body;
    }
    final error = body?['error'];
    throw _failure(
      error is Map ? error['code'] : null,
      error is Map ? error['message'] : null,
      response.statusCode,
      error is Map ? error : null,
    );
  }

  AiFailure _failure(
    Object? code,
    Object? message,
    int status, [
    Map<Object?, Object?>? error,
  ]) => switch (code) {
    'plan_limit' => AiPlanLimit(
      PlanLimitKind.parse(error?['limit']),
      plan: Plan.parse(error?['plan']),
    ),
    'signed_out' => const AiServerFailure(
      'Please sign in again.',
      code: 'signed_out',
    ),
    'not_configured' || 'unauthorized' => const AiNotConfigured(),
    'too_large' when message is String => AiServerFailure(
      message,
      code: 'too_large',
    ),
    'too_large' => const AiTooLong(),
    _ => AiServerFailure(
      message is String ? message : 'AI request failed ($status).',
      code: status == 429 ? 'rate_limited' : (code is String ? code : null),
    ),
  };
}

/// Used when the build has no backend configured.
class UnconfiguredAiService implements AiService {
  const new();

  @override
  Future<Transcription> transcribe(
    String audioPath, {
    String? language,
    Duration? duration,
    bool question = false,
  }) => Future.error(const AiNotConfigured());

  @override
  Future<AiSummary> summarize(
    String transcript, {
    String? name,
    DateTime? recordedAt,
    List<AiFrame> frames = const [],
  }) => Future.error(const AiNotConfigured());

  @override
  Future<String> rewrite(String transcript, String target) =>
      Future.error(const AiNotConfigured());

  @override
  Future<StyledNote> makeNotes(
    String transcript,
    NoteStyle style, {
    String? name,
    DateTime? recordedAt,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) => Future.error(const AiNotConfigured());

  @override
  Stream<String> chat({
    required List<ChatMessage> messages,
    required List<Recording> recordings,
    required bool focused,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) => Stream.error(const AiNotConfigured());
}

/// Scripted stand-in for tests.
class FakeAiService implements AiService {
  String transcript = 'We agreed to ship the beta on Friday.';

  /// The timed pieces the next transcribe call returns.
  List<TranscriptSegment> segments = const [];
  AiSummary summary = const AiSummary(
    title: 'Beta launch plan',
    overview: 'The team agreed to ship the beta on Friday.',
    keyPoints: ['Beta ships Friday'],
    actionItems: [ActionItem(text: 'Prepare release notes')],
  );

  /// Thrown by the next call to the matching method, then cleared.
  AiFailure? transcribeError;
  AiFailure? summarizeError;
  AiFailure? rewriteError;

  /// Each rewrite call's transcript and target.
  final rewrites = <({String transcript, String target})>[];

  /// What summarize was given, in order.
  final summarized = <String>[];

  /// The recordedAt each summarize call was given.
  final summarizedAt = <DateTime?>[];

  /// The video stills each summarize call was given.
  final summarizedFrames = <List<AiFrame>>[];

  /// When set, calls wait for it to complete before answering.
  Completer<void>? gate;

  final calls = <String>[];

  /// The language each transcribe call was given.
  final transcribeLanguages = <String?>[];

  /// The length each transcribe call was given.
  final transcribeDurations = <Duration?>[];

  /// Whether each transcribe call was for a question spoken in the chat.
  final transcribeQuestions = <bool>[];

  @override
  Future<Transcription> transcribe(
    String audioPath, {
    String? language,
    Duration? duration,
    bool question = false,
  }) async {
    calls.add('transcribe:$audioPath');
    transcribeLanguages.add(language);
    transcribeDurations.add(duration);
    transcribeQuestions.add(question);
    await gate?.future;
    final error = transcribeError;
    if (error != null) {
      transcribeError = null;
      throw error;
    }
    return (text: transcript, segments: segments);
  }

  @override
  Future<AiSummary> summarize(
    String transcript, {
    String? name,
    DateTime? recordedAt,
    List<AiFrame> frames = const [],
  }) async {
    calls.add('summarize');
    summarized.add(transcript);
    summarizedAt.add(recordedAt);
    summarizedFrames.add(frames);
    await gate?.future;
    final error = summarizeError;
    if (error != null) {
      summarizeError = null;
      throw error;
    }
    return summary;
  }

  @override
  Future<String> rewrite(String transcript, String target) async {
    calls.add('rewrite:$target');
    rewrites.add((transcript: transcript, target: target));
    await gate?.future;
    final error = rewriteError;
    if (error != null) {
      rewriteError = null;
      throw error;
    }
    return '[$target] $transcript';
  }

  /// What each makeNotes call was asked for.
  final noteRequests =
      <
        ({
          String transcript,
          NoteStyle style,
          List<AiFile> files,
          List<AiFrame> frames,
        })
      >[];

  /// Thrown by the next makeNotes call, then cleared.
  AiFailure? notesError;

  /// The notes makeNotes returns, by style; a stock note when unset.
  final notes = <NoteStyle, StyledNote>{};

  @override
  Future<StyledNote> makeNotes(
    String transcript,
    NoteStyle style, {
    String? name,
    DateTime? recordedAt,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) async {
    calls.add('notes:${style.name}');
    noteRequests.add((
      transcript: transcript,
      style: style,
      files: files,
      frames: frames,
    ));
    await gate?.future;
    final error = notesError;
    if (error != null) {
      notesError = null;
      throw error;
    }
    return notes[style] ??
        StyledNote(
          title: 'Notes (${style.name})',
          sections: const [
            NoteSection(heading: 'Decisions', bullets: ['Beta ships Friday']),
          ],
        );
  }

  /// The answer's pieces, sent in order.
  List<String> chatReply = ['Key notes:\n', '• Beta ships Friday'];

  /// Thrown after [chatReply], then cleared.
  AiFailure? chatError;

  /// What each chat call was asked.
  final chatRequests =
      <
        ({
          List<ChatMessage> messages,
          List<Recording> recordings,
          bool focused,
          List<AiFile> files,
          List<AiFrame> frames,
        })
      >[];

  @override
  Stream<String> chat({
    required List<ChatMessage> messages,
    required List<Recording> recordings,
    required bool focused,
    List<AiFile> files = const [],
    List<AiFrame> frames = const [],
  }) async* {
    calls.add('chat');
    chatRequests.add((
      messages: messages,
      recordings: recordings,
      focused: focused,
      files: files,
      frames: frames,
    ));
    await gate?.future;
    for (final piece in chatReply) {
      yield piece;
    }
    final error = chatError;
    if (error != null) {
      chatError = null;
      throw error;
    }
  }
}

final aiServiceProvider = Provider<AiService>(
  (ref) => AppConfig.hasBackend
      ? HttpAiService(
          baseUrl: AppConfig.supabaseUrl,
          apiKey: AppConfig.supabaseKey,
          userToken: () => ref.read(authServiceProvider).idToken(),
          preferences: () {
            final s = ref.read(settingsProvider);
            return (style: s.summaryStyle, useCases: s.useCases);
          },
        )
      : const UnconfiguredAiService(),
);
