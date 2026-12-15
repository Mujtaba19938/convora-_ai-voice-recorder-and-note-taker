import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Recording rec(String id, String name) => Recording(
  id: id,
  name: name,
  duration: const Duration(minutes: 3),
  createdAt: DateTime(2026, 12, 8, 9),
  transcript: 'We ship the beta on Friday.',
  aiStatus: AiStatus.done,
);

ChatMessage you(String text, {DateTime? at, List<String> files = const []}) =>
    ChatMessage(
      role: ChatRole.user,
      text: text,
      at: at ?? DateTime(2026, 12, 8, 21),
      files: files,
    );

void main() {
  late Fakes fakes;

  setUp(() {
    fakes = Fakes();
    fakes.store.saved = [rec('1', 'Standup'), rec('2', 'Lecture')];
  });

  group('a saved chat', () {
    ChatThread thread(List<ChatMessage> messages, {String? title}) =>
        ChatThread(
          id: 't',
          createdAt: DateTime(2026, 12, 8),
          updatedAt: DateTime(2026, 12, 8),
          messages: messages,
          customTitle: title,
        );

    test('is named after the first question, cut to fit', () {
      expect(thread([you('  Key   notes please ')]).title, 'Key notes please');
      final long = 'What did we decide ' * 6;
      final title = thread([you(long)]).title!;
      expect(title.length, 60);
      expect(title, endsWith('…'));
      // A video sent first names it until a question comes.
      expect(
        thread([
          you('', files: ['Video · Dec 8']),
        ]).title,
        'Video · Dec 8',
      );
      expect(
        thread([
          you('Q', files: ['x']),
        ], title: 'Launch').title,
        'Launch',
      );
      expect(thread(const []).title, isNull);
    });

    test('is found by any word in what was said', () {
      final t = thread([
        you('Key notes'),
        ChatMessage(
          role: ChatRole.assistant,
          text: 'The beta ships Friday.',
          at: DateTime(2026, 12, 8),
        ),
      ]);
      expect(t.matches('friday beta'), isTrue);
      expect(t.matches('KEY'), isTrue);
      expect(t.matches('monday'), isFalse);
      expect(t.matches('  '), isTrue);
    });

    test('reads back what it saved', () {
      final t = thread([you('Q')], title: 'Named').copyWith(pinned: true);
      expect(ChatThread.fromJson(t.toJson()), t);
      expect(ChatThread.fromJson({'id': ''}), isNull);
    });

    test('groups by when it was last used, pinned first', () {
      final now = DateTime(2026, 12, 15, 9);
      ChatThread at(String id, DateTime d, {bool pinned = false}) =>
          ChatThread(id: id, createdAt: d, updatedAt: d, pinned: pinned);
      final groups = groupThreads([
        at('old', DateTime(2026, 11)),
        at('today', DateTime(2026, 12, 15, 8)),
        at('pinned', DateTime(2026, 10), pinned: true),
        at('yesterday', DateTime(2026, 12, 14, 23)),
        at('week', DateTime(2026, 12, 10)),
        at('today2', DateTime(2026, 12, 15, 8, 30)),
      ], now);
      expect(
        [
          for (final (g, list) in groups)
            '${g.name}: ${list.map((t) => t.id).join(', ')}',
        ],
        [
          'pinned: pinned',
          'today: today2, today',
          'yesterday: yesterday',
          'week: week',
          'older: old',
        ],
      );
    });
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
      // The controller isn't a Future; the lint misreads the notifier.
      // ignore: async_return_with_no_await
      return container.read(chatProvider.notifier);
    }

    ChatHistory history() => container.read(chatHistoryProvider);
    ChatState state() => container.read(chatProvider);

    test('New chat keeps the last one in the history', () async {
      final chat = await start();
      chat.send('Key notes from the standup?');
      await pumpEventQueue();
      final first = chat.currentId;
      chat.newChat();
      expect(state().messages, isEmpty);
      chat.send('And the lecture?');
      await pumpEventQueue();

      expect(history().threads.map((t) => t.title), [
        'Key notes from the standup?',
        'And the lecture?',
      ]);
      expect(history().currentId, chat.currentId);
      expect(fakes.chat.history.threads, hasLength(2));

      // Opening the first brings its conversation back.
      chat.open(first);
      expect(state().messages.first.text, 'Key notes from the standup?');
      expect(state().messages, hasLength(2));
      expect(history().currentId, first);
    });

    test("an empty new chat isn't kept", () async {
      final chat = await start()
        ..newChat()
        ..newChat();
      expect(history().threads, isEmpty);
      chat.focusOn('1');
      expect(history().threads, isEmpty);
    });

    test('a chat about one recording opens about it again', () async {
      final chat = await start()
        ..focusOn('1')
        ..send('What was decided?');
      await pumpEventQueue();
      final id = chat.currentId;
      chat
        ..newChat()
        ..focusOn(null)
        ..open(id);
      expect(state().scopeId, '1');
    });

    test('rename, pin, delete and undo', () async {
      final chat = await start();
      chat.send('Key notes?');
      await pumpEventQueue();
      final id = chat.currentId;
      chat
        ..newChat()
        ..rename(id, '  Standup notes ');
      expect(history().threads.single.title, 'Standup notes');
      chat.rename(id, '');
      expect(history().threads.single.title, 'Key notes?');

      chat.togglePin(id);
      expect(history().threads.single.pinned, isTrue);

      final gone = chat.delete(id)!;
      expect(history().threads, isEmpty);
      chat.restore(gone);
      expect(history().threads.single.id, id);
    });

    test('deleting the open chat starts a new one', () async {
      final chat = await start();
      chat.send('Key notes?');
      await pumpEventQueue();
      final id = chat.currentId;
      chat.delete(id);
      expect(chat.currentId, isNot(id));
      expect(state().messages, isEmpty);
      expect(fakes.chat.saved.messages, isEmpty);
    });

    test('the history and the open chat come back after a restart', () async {
      var chat = await start();
      chat.send('First?');
      await pumpEventQueue();
      chat
        ..newChat()
        ..send('Second?');
      await pumpEventQueue();
      final open = chat.currentId;
      container.dispose();

      chat = await start();
      expect(chat.currentId, open);
      expect(state().messages.first.text, 'Second?');
      expect(history().threads, hasLength(2));
    });

    test('the chat from before the history becomes its first chat', () async {
      fakes.chat.saved = (
        messages: [
          you('From an older version'),
          ChatMessage(
            role: ChatRole.assistant,
            text: 'Hello',
            at: DateTime(2026, 12, 8, 21, 1),
          ),
        ],
        scopeId: null,
      );
      final chat = await start();
      expect(history().threads.single.title, 'From an older version');
      expect(history().currentId, chat.currentId);
    });
  });

  group('the history sheet', () {
    late ProviderContainer container;

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      container = ProviderScope.containerOf(
        tester.element(find.byType(ConvoraApp)),
      );
      await tester.tap(find.bySemanticsLabel('AI').first);
      await tester.pumpAndSettle();
    }

    Future<void> ask(WidgetTester tester, String question) async {
      await tester.enterText(find.byType(TextField), question);
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists the chats, opens one, and searches them', (
      tester,
    ) async {
      await pumpApp(tester);
      // Nothing to look back on yet.
      expect(find.byTooltip('Chat history'), findsNothing);

      await ask(tester, 'Key notes from the standup?');
      await tester.tap(find.byTooltip('New chat'));
      await tester.pumpAndSettle();
      await ask(tester, 'Quiz me on the lecture');

      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Key notes from the standup?'), findsOneWidget);
      expect(find.text('Quiz me on the lecture'), findsWidgets);
      expect(find.textContaining('Open now'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'standup');
      await tester.pumpAndSettle();
      expect(find.text('Quiz me on the lecture'), findsOneWidget);

      await tester.tap(find.text('Key notes from the standup?'));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsNothing);
      expect(
        container.read(chatProvider).messages.first.text,
        'Key notes from the standup?',
      );
    });

    testWidgets('hold a chat to rename, pin or delete it', (tester) async {
      await pumpApp(tester);
      await ask(tester, 'Key notes?');
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Key notes?').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin'));
      await tester.pumpAndSettle();
      expect(find.text('Pinned'), findsOneWidget);

      await tester.longPress(find.text('Key notes?').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete chat'));
      await tester.pumpAndSettle();
      expect(find.text('Chat deleted'), findsOneWidget);
      expect(container.read(chatHistoryProvider).threads, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(chatHistoryProvider).threads, hasLength(1));
    });
  });
}
