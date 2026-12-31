import 'dart:async';
import 'dart:convert';

import 'package:convora/app.dart';
import 'package:convora/core/widgets/border_beam.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/answer_glow.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/ai/chat_view.dart';
import 'package:convora/features/ai/voice_message.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording rec(
  String id,
  String name, {
  String? transcript = 'We ship the beta on Friday.',
  AiSummary? summary,
  DateTime? at,
}) => Recording(
  id: id,
  name: name,
  duration: const Duration(minutes: 3),
  createdAt: at ?? DateTime(2026, 12, 9, 10),
  transcript: transcript,
  summary: summary,
  aiStatus: AiStatus.done,
);

void main() {
  late Fakes fakes;

  setUp(() {
    fakes = Fakes();
    fakes.store.saved = [
      rec('2', 'Standup', at: DateTime(2026, 12, 9, 10)),
      rec(
        '1',
        'Lecture',
        transcript: 'Photosynthesis needs light.',
        at: DateTime(2026, 12, 8, 9),
      ),
      rec('0', 'Empty', transcript: null),
    ];
  });

  group('ChatController', () {
    late ProviderContainer container;

    Future<ChatController> start() async {
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container
        ..read(recordingsProvider)
        ..read(chatProvider);
      await pumpEventQueue();
      final chat = container.read(chatProvider.notifier);
      await pumpEventQueue();
      return chat;
    }

    ChatState state() => container.read(chatProvider);

    test('streams the answer into one message and saves it', () async {
      final chat = await start();
      chat.send('  Key notes please ');
      expect(state().streaming, isTrue);
      await pumpEventQueue();

      expect(state().streaming, isFalse);
      expect(
        [for (final m in state().messages) m.role],
        [ChatRole.user, ChatRole.assistant],
      );
      expect(state().messages.first.text, 'Key notes please');
      expect(state().messages.last.text, 'Key notes:\n• Beta ships Friday');
      expect(fakes.chat.saved.messages, state().messages);

      final asked = fakes.ai.chatRequests.single;
      expect(asked.focused, isFalse);
      // Only recordings with something to read, newest first.
      expect(
        [for (final r in asked.recordings) r.name],
        ['Standup', 'Lecture'],
      );
    });

    test('a chat about one recording sends only that one', () async {
      final chat = await start();
      chat
        ..focusOn('1')
        ..send('What was it about?');
      await pumpEventQueue();
      final asked = fakes.ai.chatRequests.single;
      expect(asked.focused, isTrue);
      expect([for (final r in asked.recordings) r.id], ['1']);
      expect(fakes.chat.saved.scopeId, '1');
    });

    test('the saved chat comes back, and New chat clears it', () async {
      fakes.chat.saved = (
        messages: [
          ChatMessage(role: ChatRole.user, text: 'Hi', at: DateTime(2026)),
          ChatMessage(
            role: ChatRole.assistant,
            text: 'Hello',
            at: DateTime(2026),
          ),
        ],
        scopeId: '2',
      );
      final chat = await start();
      expect(state().messages, hasLength(2));
      expect(state().scopeId, '2');

      chat.newChat();
      expect(state().messages, isEmpty);
      expect(state().scopeId, '2');
      expect(fakes.chat.saved.messages, isEmpty);
    });

    test('a failed answer keeps what came and Retry asks again', () async {
      fakes.ai
        ..chatReply = ['Half an ans']
        ..chatError = const AiNetworkFailure();
      final chat = await start();
      chat.send('Key notes');
      await pumpEventQueue();
      expect(state().error, const AiNetworkFailure().message);
      expect(state().messages.last.text, 'Half an ans');

      fakes.ai.chatReply = ['Full answer'];
      chat.retry();
      await pumpEventQueue();
      expect(state().error, isNull);
      expect(
        [for (final m in state().messages) m.text],
        ['Key notes', 'Full answer'],
      );
      // The second request didn't carry the failed half answer.
      expect(fakes.ai.chatRequests.last.messages, hasLength(1));
    });

    test('Stop keeps the part that arrived', () async {
      fakes.ai.gate = Completer<void>();
      final chat = await start();
      chat.send('Key notes');
      await pumpEventQueue();
      expect(state().streaming, isTrue);
      chat.stop();
      expect(state().streaming, isFalse);
      // Nothing had arrived, so there's no empty answer left behind.
      expect(state().messages, hasLength(1));
    });
  });

  group('HttpAiService.chat', () {
    test('sends the conversation and reads the streamed answer', () async {
      late http.Request sent;
      final service = HttpAiService(
        baseUrl: 'https://example.test',
        apiKey: 'pk',
        userToken: () async => 'id-token',
        client: MockClient.streaming((request, body) async {
          sent = request as http.Request;
          return http.StreamedResponse(
            Stream.fromIterable([
              utf8.encode('{"t":"Key "}\n{"t":"no'),
              utf8.encode('tes"}\n\n{"done":true}\n'),
            ]),
            200,
          );
        }),
      );

      final answer = await service
          .chat(
            messages: [
              ChatMessage(
                role: ChatRole.user,
                text: 'Key notes?',
                at: DateTime(2026),
              ),
            ],
            recordings: [rec('1', 'Standup')],
            focused: true,
          )
          .join();

      expect(answer, 'Key notes');
      expect(sent.url.path, '/functions/v1/convora-ai/chat');
      expect(sent.headers['X-User-Token'], 'id-token');
      final body = jsonDecode(sent.body) as Map<String, Object?>;
      expect(body['scope'], 'one');
      expect(body['messages'], [
        {'role': 'user', 'content': 'Key notes?'},
      ]);
      expect(body['recordings'], [
        {
          'name': 'Standup',
          'date': 'Wed 2026-12-09 10:00',
          'durationMin': 3.0,
          'transcript': 'We ship the beta on Friday.',
        },
      ]);
      expect(body['today'], matches(RegExp(r'^\w{3} \d{4}-\d{2}-\d{2}$')));
    });

    test('an error line mid-answer becomes a failure', () async {
      final service = HttpAiService(
        baseUrl: 'https://example.test',
        apiKey: 'pk',
        client: MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.value(
              utf8.encode(
                '{"t":"Part"}\n'
                '{"error":{"code":"ai_failed",'
                '"message":"The answer failed."}}\n',
              ),
            ),
            200,
          ),
        ),
      );
      final pieces = <String>[];
      await expectLater(
        service
            .chat(messages: const [], recordings: const [], focused: false)
            .map((p) {
              pieces.add(p);
              return p;
            })
            .drain<void>(),
        throwsA(
          isA<AiServerFailure>().having(
            (f) => f.message,
            'message',
            'The answer failed.',
          ),
        ),
      );
      expect(pieces, ['Part']);
    });

    test('an answer cut off without done is a network failure', () async {
      final service = HttpAiService(
        baseUrl: 'https://example.test',
        apiKey: 'pk',
        client: MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.value(utf8.encode('{"t":"Part"}\n')),
            200,
          ),
        ),
      );
      await expectLater(
        service
            .chat(messages: const [], recordings: const [], focused: false)
            .drain<void>(),
        throwsA(isA<AiNetworkFailure>()),
      );
    });

    test('too much context keeps older recordings to their summary', () {
      const summary = AiSummary(title: 'T', overview: 'O');
      final json = chatRecordingsJson([
        rec('2', 'New', transcript: 'a' * 60, summary: summary),
        rec('1', 'Old', transcript: 'b' * 60, summary: summary),
      ], budget: 100);
      expect(json.first['transcript'], 'a' * 60);
      expect(json.last.containsKey('transcript'), isFalse);
      expect(json.last['summary'], 'T\n\nO');
    });
  });

  group('Chat screen', () {
    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('AI'));
      await tester.pumpAndSettle();
    }

    testWidgets('a suggestion asks it and the answer shows', (tester) async {
      await pumpApp(tester);
      expect(find.text('Ask about your recordings'), findsWidgets);
      expect(find.text('Asking about: All recordings'), findsOneWidget);

      await tester.tap(find.text('Key notes from my last recording'));
      await tester.pumpAndSettle();
      expect(find.text('Key notes from my last recording'), findsOneWidget);
      expect(find.text('Key notes:\n• Beta ships Friday'), findsOneWidget);
      expect(find.byTooltip('Copy answer'), findsOneWidget);
    });

    group('a voice message', () {
      ProviderContainer of(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(ChatView)));

      bool hidden(WidgetTester tester) => of(tester).read(navBarHiddenProvider);

      VoicePhase phase(WidgetTester tester) =>
          of(tester).read(voiceMessageProvider).phase;

      double inputBottom(WidgetTester tester) =>
          tester.getRect(find.byType(TextField)).bottom;

      bool glowing(WidgetTester tester) =>
          tester.widget<AnswerGlow>(find.byType(AnswerGlow)).active;

      // The clock ticks and the glow moves while listening, so nothing
      // settles.
      Future<void> speak(WidgetTester tester, {int seconds = 2}) async {
        await tester.tap(find.byTooltip('Voice message'));
        await tester.pump();
        for (var i = 0; i < seconds * 4; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
      }

      Future<void> ask(WidgetTester tester) async {
        await speak(tester);
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
      }

      setUp(() => fakes.ai.transcript = 'What did we decide?');

      testWidgets('takes the place of the text box, with the glow', (
        tester,
      ) async {
        await pumpApp(tester);
        expect(glowing(tester), isFalse);
        await speak(tester);
        expect(fakes.recorder.calls, ['start']);
        expect(find.text('Listening…'), findsOneWidget);
        expect(find.text('00:02'), findsOneWidget);
        expect(glowing(tester), isTrue);
        expect(hidden(tester), isTrue);
        expect(find.semantics.byLabel('History'), findsNothing);
        expect(find.byType(TextField).hitTestable(), findsNothing);

        fakes.recorder.emit(0.7);
        final glow = tester.widget<AnswerGlow>(find.byType(AnswerGlow));
        expect(glow.voice!(), greaterThan(0.3));

        await tester.tap(find.byTooltip('Cancel'));
        await tester.pumpAndSettle();
        expect(fakes.recorder.calls, ['start', 'cancel']);
        expect(fakes.ai.calls, isEmpty);
        expect(glowing(tester), isFalse);
        expect(hidden(tester), isFalse);
        expect(find.byType(TextField).hitTestable(), findsOneWidget);
      });

      testWidgets('is understood, asked and answered', (tester) async {
        await pumpApp(tester);
        final before = inputBottom(tester);
        final gate = fakes.ai.gate = Completer<void>();
        await speak(tester);
        await tester.tap(find.byTooltip('Send'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Understanding your message…'), findsOneWidget);
        expect(glowing(tester), isTrue);

        gate.complete();
        await tester.pumpAndSettle();
        expect(
          fakes.ai.chatRequests.single.messages.last.text,
          'What did we decide?',
        );
        expect(fakes.ai.transcribeDurations.single!.inSeconds, 2);
        expect(fakes.ai.transcribeQuestions, [true]);
        expect(phase(tester), VoicePhase.idle);
        expect(glowing(tester), isFalse);

        // The text box is back, the tab bar only after a touch.
        expect(hidden(tester), isTrue);
        expect(inputBottom(tester), greaterThan(before + 50));
        await tester.tap(find.text('Key notes:\n• Beta ships Friday'));
        await tester.pumpAndSettle();
        expect(hidden(tester), isFalse);
        expect(find.semantics.byLabel('History'), findsOne);
        expect(inputBottom(tester), before);
      });

      testWidgets('typed questions leave the bars and the glow alone', (
        tester,
      ) async {
        await pumpApp(tester);
        await tester.tap(find.text('Key notes from my last recording'));
        await tester.pump();
        expect(glowing(tester), isFalse);
        await tester.pumpAndSettle();
        expect(hidden(tester), isFalse);
      });

      testWidgets('a slip of the finger is not sent', (tester) async {
        await pumpApp(tester);
        await speak(tester, seconds: 0);
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
        expect(fakes.ai.calls, isEmpty);
        expect(find.textContaining("Didn't catch that"), findsOneWidget);
        await tester.tap(find.byTooltip('Try again'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(phase(tester), VoicePhase.listening);
        await tester.tap(find.byTooltip('Cancel'));
        await tester.pumpAndSettle();
      });

      testWidgets('can be tried again without speaking again', (tester) async {
        fakes.ai.transcribeError = const AiNetworkFailure();
        await pumpApp(tester);
        await ask(tester);
        expect(phase(tester), VoicePhase.failed);
        expect(glowing(tester), isFalse);
        await tester.tap(find.byTooltip('Try again'));
        await tester.pumpAndSettle();
        expect(fakes.recorder.calls, ['start', 'stop']);
        expect(fakes.ai.chatRequests, hasLength(1));
      });

      testWidgets('needs the microphone', (tester) async {
        fakes.recorder.permission = MicPermission.permanentlyDenied;
        await pumpApp(tester);
        await tester.tap(find.byTooltip('Voice message'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(fakes.recorder.calls, isEmpty);
        expect(phase(tester), VoicePhase.idle);
        expect(find.text('Open settings'), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 1));
      });

      testWidgets('is sent by itself at the longest', (tester) async {
        await pumpApp(tester);
        await speak(tester, seconds: 121);
        await tester.pumpAndSettle();
        expect(fakes.ai.chatRequests, hasLength(1));
      });

      testWidgets('ends with the back button, not leaving the app', (
        tester,
      ) async {
        await pumpApp(tester);
        await speak(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(fakes.recorder.calls, ['start', 'cancel']);
        expect(hidden(tester), isFalse);

        // After an answer, Back brings the bar back first.
        await ask(tester);
        expect(hidden(tester), isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(hidden(tester), isFalse);
      });

      testWidgets('ends when leaving for the summaries', (tester) async {
        await pumpApp(tester);
        await speak(tester);
        await tester.tap(find.text('Summaries'));
        await tester.pumpAndSettle();
        expect(fakes.recorder.calls, ['start', 'cancel']);
        expect(find.semantics.byLabel('History'), findsOne);
      });

      testWidgets('is sent when the app goes to the background', (
        tester,
      ) async {
        await pumpApp(tester);
        await speak(tester);
        [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        await tester.pump();
        expect(fakes.recorder.calls, ['start', 'stop']);
        [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        await tester.pumpAndSettle();
        expect(fakes.ai.chatRequests, hasLength(1));
      });

      testWidgets('brings the tab bar back after a failed answer', (
        tester,
      ) async {
        fakes.ai
          ..chatReply = []
          ..chatError = const AiNetworkFailure();
        await pumpApp(tester);
        await ask(tester);
        expect(phase(tester), VoicePhase.idle);
        expect(hidden(tester), isFalse);
      });

      testWidgets('leaves the tab bar for a screen reader', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await pumpApp(tester);
        await ask(tester);
        expect(hidden(tester), isFalse);
      });
    });

    testWidgets('typing a question and sending it', (tester) async {
      await pumpApp(tester);
      await tester.enterText(find.byType(TextField), 'What about Friday?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('What about Friday?'), findsOneWidget);
      expect(
        fakes.ai.chatRequests.single.messages.single.text,
        'What about Friday?',
      );

      await tester.tap(find.byTooltip('New chat'));
      await tester.pumpAndSettle();
      expect(find.text('What about Friday?'), findsNothing);
    });

    testWidgets('a light runs around the text box until the answer is there', (
      tester,
    ) async {
      bool lit() => tester.widget<BorderBeam>(find.byType(BorderBeam)).active;
      await pumpApp(tester);
      expect(lit(), isFalse);
      final gate = fakes.ai.gate = Completer<void>();
      await tester.enterText(find.byType(TextField), 'What about Friday?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(lit(), isTrue);
      gate.complete();
      await tester.pumpAndSettle();
      expect(lit(), isFalse);
    });

    testWidgets('the scope sheet points the chat at one recording', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('Asking about: All recordings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lecture'));
      await tester.pumpAndSettle();
      expect(find.text('Asking about: Lecture'), findsOneWidget);
      expect(find.text('Key notes from this recording'), findsOneWidget);
    });

    testWidgets('a failed answer shows Retry', (tester) async {
      fakes.ai
        ..chatReply = []
        ..chatError = const AiServerFailure('The answer failed. Try again.');
      await pumpApp(tester);
      await tester.tap(find.text('List my action items'));
      await tester.pumpAndSettle();
      expect(find.text('The answer failed. Try again.'), findsOneWidget);

      fakes.ai.chatReply = ['• Prepare release notes'];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('• Prepare release notes'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('Ask about this recording opens the chat on it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lecture'));
      await tester.pumpAndSettle();

      final ask = find.text('Ask about this recording');
      await tester.ensureVisible(ask);
      await tester.pumpAndSettle();
      await tester.tap(ask);
      await tester.pumpAndSettle();
      expect(find.text('Asking about: Lecture'), findsOneWidget);
      expect(find.text('Key notes from this recording'), findsOneWidget);
    });

    Rect inputBar(WidgetTester tester) => tester.getRect(
      find
          .ancestor(
            of: find.byType(TextField),
            matching: find.byType(GlassSurface),
          )
          .first,
    );

    testWidgets('the input sits above the nav pill with no keyboard', (
      tester,
    ) async {
      await pumpApp(tester);
      final pill = tester.getRect(find.bySemanticsLabel('Record').last);
      expect(inputBar(tester).bottom, lessThan(pill.top));
    });

    testWidgets('the input floats just above the keyboard', (tester) async {
      await pumpApp(tester);
      final pillBefore = tester.getRect(find.bySemanticsLabel('Record').last);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      expect(inputBar(tester).bottom, 844 - 300 - Space.sm);
      // The pill stays where it was, under the keyboard, instead of
      // jumping out of the layout.
      expect(tester.getRect(find.bySemanticsLabel('Record').last), pillBefore);
    });

    testWidgets('with nothing transcribed, asking is off', (tester) async {
      fakes.store.saved = [rec('0', 'Empty', transcript: null)];
      await pumpApp(tester);
      expect(find.text('Record something first'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.enabled, isFalse);
    });
  });
}
