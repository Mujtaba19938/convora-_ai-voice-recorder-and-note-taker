import 'dart:convert';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const summaryJson = {
    'title': 'Plan',
    'overview': 'We planned.',
    'keyPoints': ['A'],
    'actionItems': ['B'],
  };

  test('summarize sends the user token and summary preferences', () async {
    late http.Request sent;
    final service = HttpAiService(
      baseUrl: 'https://example.test',
      apiKey: 'pk',
      userToken: () async => 'id-token',
      preferences: () =>
          (style: SummaryStyle.brief, useCases: {UseCase.meetings}),
      client: MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode(summaryJson), 200);
      }),
    );

    final summary = await service.summarize('hello', name: 'Standup');

    expect(summary.title, 'Plan');
    expect(sent.url.path, '/functions/v1/convora-ai/summarize');
    expect(sent.headers['apikey'], 'pk');
    expect(sent.headers['X-User-Token'], 'id-token');
    expect(jsonDecode(sent.body), {
      'transcript': 'hello',
      'name': 'Standup',
      'style': 'brief',
      'useCases': ['meetings'],
    });
  });

  test('no token header when nobody is signed in', () async {
    late http.Request sent;
    final service = HttpAiService(
      baseUrl: 'https://example.test',
      apiKey: 'pk',
      client: MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode(summaryJson), 200);
      }),
    );
    await service.summarize('hello');
    expect(sent.headers.containsKey('X-User-Token'), isFalse);
  });

  test('signed_out from the server asks to sign in again', () async {
    final service = HttpAiService(
      baseUrl: 'https://example.test',
      apiKey: 'pk',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'code': 'signed_out', 'message': 'x'},
          }),
          401,
        ),
      ),
    );
    await expectLater(
      service.summarize('hello'),
      throwsA(
        isA<AiServerFailure>().having(
          (f) => f.message,
          'message',
          'Please sign in again.',
        ),
      ),
    );
  });
}
