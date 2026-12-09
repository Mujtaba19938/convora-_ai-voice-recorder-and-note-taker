import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Turns recordings into transcripts and summaries.
///
/// Implementations throw [AiFailure] for anything the user should see.
abstract interface class AiService {
  Future<String> transcribe(String audioPath);

  Future<AiSummary> summarize(String transcript, {String? name});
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
  Future<String> transcribe(String audioPath) async {
    final bytes = await _readAudio(audioPath);
    final request = http.MultipartRequest('POST', _route('transcribe'))
      ..headers.addAll(await _auth())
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
    final text = (_decode(response)['text'] as String?)?.trim() ?? '';
    return text;
  }

  @override
  Future<AiSummary> summarize(String transcript, {String? name}) async {
    final headers = {...await _auth(), 'Content-Type': 'application/json'};
    final prefs = _preferences?.call();
    final response = await _send(
      () => _client.post(
        _route('summarize'),
        headers: headers,
        body: jsonEncode({
          'transcript': transcript,
          'name': ?name,
          if (prefs != null) ...{
            'style': prefs.style.name,
            'useCases': [for (final u in prefs.useCases) u.name],
          },
        }),
      ),
      const Duration(seconds: 140),
    );
    return AiSummary.fromJson(_decode(response));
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
    final code = error is Map ? error['code'] : null;
    final message = error is Map ? error['message'] : null;
    throw switch (code) {
      'signed_out' => const AiServerFailure('Please sign in again.'),
      'not_configured' || 'unauthorized' => const AiNotConfigured(),
      'too_large' => const AiTooLong(),
      _ => AiServerFailure(
        message is String
            ? message
            : 'AI request failed (${response.statusCode}).',
      ),
    };
  }
}

/// Used when the build has no backend configured.
class UnconfiguredAiService implements AiService {
  const new();

  @override
  Future<String> transcribe(String audioPath) =>
      Future.error(const AiNotConfigured());

  @override
  Future<AiSummary> summarize(String transcript, {String? name}) =>
      Future.error(const AiNotConfigured());
}

/// Scripted stand-in for tests.
class FakeAiService implements AiService {
  String transcript = 'We agreed to ship the beta on Friday.';
  AiSummary summary = const AiSummary(
    title: 'Beta launch plan',
    overview: 'The team agreed to ship the beta on Friday.',
    keyPoints: ['Beta ships Friday'],
    actionItems: ['Prepare release notes'],
  );

  /// Thrown by the next call to the matching method, then cleared.
  AiFailure? transcribeError;
  AiFailure? summarizeError;

  /// When set, calls wait for it to complete before answering.
  Completer<void>? gate;

  final calls = <String>[];

  @override
  Future<String> transcribe(String audioPath) async {
    calls.add('transcribe:$audioPath');
    await gate?.future;
    final error = transcribeError;
    if (error != null) {
      transcribeError = null;
      throw error;
    }
    return transcript;
  }

  @override
  Future<AiSummary> summarize(String transcript, {String? name}) async {
    calls.add('summarize');
    await gate?.future;
    final error = summarizeError;
    if (error != null) {
      summarizeError = null;
      throw error;
    }
    return summary;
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
