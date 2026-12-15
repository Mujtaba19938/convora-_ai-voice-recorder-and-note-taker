import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/ai/chat_sync.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _sara = AppUser(id: 'uid-1', email: 'sara@example.com', name: 'Sara');

DateTime _at(int minute) => DateTime.utc(2026, 12, 8, 9, minute);

ChatThread _thread(String id, {int minute = 0, String q = 'Key notes?'}) =>
    ChatThread(
      id: id,
      createdAt: _at(0),
      updatedAt: _at(minute),
      messages: [ChatMessage(role: ChatRole.user, text: q, at: _at(minute))],
    );

CloudChat _cloud(ChatThread t, {bool deleted = false, DateTime? at}) => (
  id: t.id,
  data: deleted ? const {} : t.toJson(),
  updatedAt: at ?? t.changedAt,
  deleted: deleted,
);

void main() {
  group('merging the cloud', () {
    test('the newer edit wins, both ways', () {
      final older = _thread('a', q: 'Old');
      final newer = _thread('a', minute: 5, q: 'New');
      var m = mergeCloudChats([older], [_cloud(newer)]);
      expect(m.threads.single.messages.single.text, 'New');
      expect(m.replaced, {'a'});
      expect(m.push, isEmpty);

      m = mergeCloudChats([newer], [_cloud(older)]);
      expect(m.threads.single.messages.single.text, 'New');
      expect(m.push, {'a'});
      expect(m.replaced, isEmpty);

      m = mergeCloudChats([newer], [_cloud(newer)]);
      expect(m.push, isEmpty);
      expect(m.replaced, isEmpty);
    });

    test('a chat only here goes up, one only there comes down', () {
      final m = mergeCloudChats([_thread('here')], [_cloud(_thread('there'))]);
      expect({for (final t in m.threads) t.id}, {'here', 'there'});
      expect(m.push, {'here'});
      expect(m.replaced, {'there'});
    });

    test('a deletion elsewhere removes it, unless edited here since', () {
      final t = _thread('a', minute: 5);
      var m = mergeCloudChats([t], [_cloud(t, deleted: true, at: _at(6))]);
      expect(m.threads, isEmpty);
      expect(m.removed, {'a'});

      m = mergeCloudChats([t], [_cloud(t, deleted: true, at: _at(4))]);
      expect(m.threads.single.id, 'a');
      expect(m.push, {'a'});
    });

    test('a chat deleted here stays deleted', () {
      final m = mergeCloudChats(
        const [],
        [_cloud(_thread('a'))],
        pendingDeletes: {'a'},
      );
      expect(m.threads, isEmpty);
    });
  });

  group('the chat backup', () {
    late InMemoryChatStore store;
    late FakeCloudSync cloud;
    late FakeAuthService auth;
    late ProviderContainer container;

    void start({AppUser? user = _sara}) {
      cloud = FakeCloudSync();
      auth = FakeAuthService(user: user);
      container = ProviderContainer(
        overrides: [
          chatStoreProvider.overrideWithValue(store),
          cloudSyncProvider.overrideWithValue(cloud),
          authServiceProvider.overrideWithValue(auth),
          recordingsStoreProvider.overrideWithValue(InMemoryRecordingsStore()),
        ],
      );
      addTearDown(container.dispose);
    }

    ChatController chat() => container.read(chatProvider.notifier);
    List<String> ids() => [
      for (final t in container.read(chatHistoryProvider).threads) t.id,
    ];

    Future<void> settle() async {
      container
        ..read(authProvider)
        ..read(chatProvider);
      await pumpEventQueue();
      await chat().syncNow();
    }

    setUp(() => store = InMemoryChatStore());

    test('a new phone fills its history from the cloud', () async {
      start();
      cloud.chats['a'] = _cloud(_thread('a'));
      await settle();
      expect(ids(), ['a']);
      expect(cloud.chatPuts, 0);
    });

    test('chats from before signing in join the account', () async {
      store.history = (threads: [_thread('a')], currentId: null);
      start(user: null);
      await settle();
      expect(cloud.chats, isEmpty);

      await auth.signInWithGoogle();
      await pumpEventQueue();
      await chat().syncNow();
      expect(cloud.chats.keys, ['a']);
      expect(store.sync.dirty, isEmpty);
      expect(store.sync.owner, auth.currentUser!.id);
    });

    test('a rename goes up, and a deletion follows it', () async {
      store
        ..history = (threads: [_thread('a')], currentId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      await settle();
      chat().rename('a', 'Launch');
      await chat().syncNow();
      expect(cloud.chats['a']!.data['title'], 'Launch');

      chat().delete('a');
      await chat().syncNow();
      expect(cloud.chats['a']!.deleted, isTrue);
      expect(store.sync.pendingDeletes, isEmpty);
    });

    test('a deletion made offline survives a restart', () async {
      store
        ..history = (threads: [_thread('a')], currentId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      cloud.chats['a'] = _cloud(_thread('a'));
      await settle();
      cloud.offline = true;
      chat().delete('a');
      await chat().syncNow();
      expect(store.sync.pendingDeletes, {'a'});
      container.dispose();

      // Next launch, online: it isn't pulled back, and the cloud forgets it.
      final waiting = cloud.chats;
      start();
      cloud.chats.addAll(waiting);
      await settle();
      expect(ids(), isEmpty);
      expect(cloud.chats['a']!.deleted, isTrue);
      expect(store.sync.pendingDeletes, isEmpty);
    });

    test('undoing a deletion brings it back everywhere', () async {
      store
        ..history = (threads: [_thread('a')], currentId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      await settle();
      final gone = chat().delete('a')!;
      await chat().syncNow();
      chat().restore(gone);
      await chat().syncNow(pull: true);
      // Back under a new id, as the deletion already reached the cloud.
      expect(ids(), hasLength(1));
      expect(cloud.chats[ids().single]!.deleted, isFalse);
      expect(cloud.chats['a']!.deleted, isTrue);
    });

    test('undoing straight away sends nothing', () async {
      store
        ..history = (threads: [_thread('a')], currentId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      await settle();
      chat().restore(chat().delete('a')!);
      await chat().syncNow();
      expect(ids(), ['a']);
      expect(cloud.chats['a']!.data['id'], 'a');
      expect(store.sync.pendingDeletes, isEmpty);
    });

    test("another account's chats leave the phone", () async {
      store
        ..history = (threads: [_thread('a')], currentId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      await settle();
      await auth.signOut();
      cloud.chats.clear();
      auth.accounts['omar@example.com'] = 'secret12';
      await auth.signIn(email: 'omar@example.com', password: 'secret12');
      await pumpEventQueue();
      await chat().syncNow();
      expect(ids(), isEmpty);
      expect(store.sync.owner, 'uid-omar@example.com');
    });

    test('the open chat follows a change on another phone', () async {
      store
        ..history = (threads: [_thread('a')], currentId: 'a')
        ..saved = (messages: _thread('a').messages, scopeId: null)
        ..sync = const ChatSyncState(owner: 'uid-1');
      start();
      await settle();
      cloud.chats['a'] = _cloud(_thread('a', minute: 9, q: 'Edited'));
      await chat().syncNow(pull: true);
      expect(container.read(chatProvider).messages.single.text, 'Edited');

      cloud.chats['a'] = _cloud(
        _thread('a'),
        deleted: true,
        at: DateTime.now().add(const Duration(minutes: 1)),
      );
      await chat().syncNow(pull: true);
      expect(container.read(chatProvider).messages, isEmpty);
      expect(chat().currentId, isNot('a'));
    });
  });
}
