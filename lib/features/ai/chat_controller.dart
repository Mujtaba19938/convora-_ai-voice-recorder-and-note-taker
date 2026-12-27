import 'dart:async';
import 'dart:convert';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/ai/chat_sync.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The saved chats, and which one is open.
typedef ChatHistory = ({List<ChatThread> threads, String? currentId});

/// Where the current chat, and the history of chats, are kept between
/// launches.
abstract interface class ChatStore {
  Future<ChatSnapshot> load();
  Future<void> save(ChatSnapshot chat);
  Future<ChatHistory> loadHistory();
  Future<void> saveHistory(ChatHistory history);
  Future<ChatSyncState> loadSync();
  Future<void> saveSync(ChatSyncState sync);
}

class SharedPrefsChatStore implements ChatStore {
  static const _key = 'chat.current';
  static const _historyKey = 'chat.history';
  static const _syncKey = 'chat.sync';

  @override
  Future<ChatSyncState> loadSync() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_syncKey);
    if (raw == null) return const ChatSyncState();
    try {
      return ChatSyncState.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on FormatException catch (e, st) {
      debugPrint('Chat backup state unreadable, starting fresh: $e\n$st');
      return const ChatSyncState();
    }
  }

  @override
  Future<void> saveSync(ChatSyncState sync) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_syncKey, jsonEncode(sync.toJson()));
  }

  @override
  Future<ChatHistory> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return (threads: const <ChatThread>[], currentId: null);
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return (
        threads: [
          for (final t in json['threads'] as List<Object?>? ?? const [])
            ?ChatThread.fromJson(t),
        ],
        currentId: json['currentId'] as String?,
      );
    } on FormatException catch (e, st) {
      debugPrint('Chat history unreadable, starting fresh: $e\n$st');
      return (threads: const <ChatThread>[], currentId: null);
    }
  }

  @override
  Future<void> saveHistory(ChatHistory history) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode({
        'currentId': history.currentId,
        'threads': [for (final t in history.threads) t.toJson()],
      }),
    );
  }

  @override
  Future<ChatSnapshot> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return (messages: const <ChatMessage>[], scopeId: null);
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return (
        messages: [
          for (final m
              in (json['messages'] as List<Object?>? ?? const [])
                  .cast<Map<String, Object?>>())
            ChatMessage.fromJson(m),
        ],
        scopeId: json['scopeId'] as String?,
      );
    } on FormatException catch (e, st) {
      debugPrint('Saved chat unreadable, starting fresh: $e\n$st');
      return (messages: const <ChatMessage>[], scopeId: null);
    }
  }

  @override
  Future<void> save(ChatSnapshot chat) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'messages': [for (final m in chat.messages) m.toJson()],
        'scopeId': chat.scopeId,
      }),
    );
  }
}

/// Keeps the chat in memory only: for tests.
class InMemoryChatStore implements ChatStore {
  new([this.saved = (messages: const <ChatMessage>[], scopeId: null)]);

  ChatSnapshot saved;
  ChatHistory history = (threads: const <ChatThread>[], currentId: null);
  ChatSyncState sync = const ChatSyncState();

  @override
  Future<ChatSyncState> loadSync() async => sync;

  @override
  Future<void> saveSync(ChatSyncState sync) async => this.sync = sync;

  @override
  Future<ChatHistory> loadHistory() async => history;

  @override
  Future<void> saveHistory(ChatHistory history) async => this.history = history;

  @override
  Future<ChatSnapshot> load() async => saved;

  @override
  Future<void> save(ChatSnapshot chat) async => saved = chat;
}

final chatStoreProvider = Provider<ChatStore>((ref) => SharedPrefsChatStore());

@immutable
class ChatState {
  const new({
    this.messages = const [],
    this.scopeId,
    this.streaming = false,
    this.error,
    this.planLimited = false,
  });

  final List<ChatMessage> messages;

  /// The recording the chat is about, or null for all of them.
  final String? scopeId;

  /// Whether an answer is arriving.
  final bool streaming;

  /// Why the last answer failed, shown with a Retry.
  final String? error;

  /// Whether [error] is the plan's monthly limit, which a retry won't fix.
  final bool planLimited;

  ChatState copyWith({
    List<ChatMessage>? messages,
    String? scopeId,
    bool clearScope = false,
    bool? streaming,
    String? error,
    bool clearError = false,
  }) => ChatState(
    messages: messages ?? this.messages,
    scopeId: clearScope ? null : scopeId ?? this.scopeId,
    streaming: streaming ?? this.streaming,
    error: clearError ? null : error ?? this.error,
    planLimited: !clearError && planLimited,
  );
}

/// Recordings the chat can read: those with a transcript or summary.
List<Recording> chatReadyRecordings(List<Recording> all) => [
  for (final r in all)
    if (!r.isProcessing &&
        ((r.transcript?.trim().isNotEmpty ?? false) || r.summary != null))
      r,
];

/// The saved chats and which one is open; written only by [ChatController].
class ChatHistoryNotifier extends Notifier<ChatHistory> {
  @override
  ChatHistory build() => (threads: const <ChatThread>[], currentId: null);

  ChatStore get _store => ref.read(chatStoreProvider);

  void _set(List<ChatThread> threads, String? currentId) {
    state = (threads: threads, currentId: currentId);
    unawaited(_store.saveHistory(state));
  }

  ChatThread? byId(String id) {
    for (final t in state.threads) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Adds what was saved, keeping anything newer already here.
  void merge(ChatHistory saved, String currentId) {
    final here = {for (final t in state.threads) t.id};
    _set([
      ...state.threads,
      for (final t in saved.threads)
        if (!here.contains(t.id)) t,
    ], currentId);
  }

  void upsert(ChatThread thread, {required String currentId}) {
    final i = state.threads.indexWhere((t) => t.id == thread.id);
    final threads = [...state.threads];
    if (i < 0) {
      threads.add(thread);
    } else {
      threads[i] = thread;
    }
    _set(threads, currentId);
  }

  void setCurrent(String id) => _set(state.threads, id);

  /// Replaces every chat, keeping which one is open.
  void replaceAll(List<ChatThread> threads) => _set(threads, state.currentId);

  void update(String id, ChatThread Function(ChatThread) change) => _set([
    for (final t in state.threads)
      if (t.id == id) change(t) else t,
  ], state.currentId);

  void remove(String id) => _set([
    for (final t in state.threads)
      if (t.id != id) t,
  ], state.currentId);
}

final chatHistoryProvider = NotifierProvider<ChatHistoryNotifier, ChatHistory>(
  ChatHistoryNotifier.new,
);

String _newChatId() => 'c${DateTime.now().microsecondsSinceEpoch}';

/// The chat about the user's recordings: the single write path for it.
class ChatController extends Notifier<ChatState> {
  ChatStore get _store => ref.read(chatStoreProvider);
  StreamSubscription<String>? _answer;
  bool _touched = false;

  /// The open chat's id in the history.
  String _currentId = _newChatId();
  ChatHistoryNotifier get _history => ref.read(chatHistoryProvider.notifier);

  /// What the chat backup still has to do.
  ChatSyncState _sync = const ChatSyncState();
  bool _loaded = false;
  bool _syncing = false;
  bool _again = false;
  bool _pullWanted = false;
  Timer? _pushTimer;

  /// How long after a change the chats are backed up, so a streaming
  /// answer goes up once.
  static const pushDelay = Duration(seconds: 2);

  /// The most chats one backup call sends.
  static const _batch = 50;

  /// A chat longer than this isn't backed up: the server refuses it.
  static const _maxChatChars = 390000;

  @override
  ChatState build() {
    ref
      ..onDispose(() {
        unawaited(_answer?.cancel());
        _pushTimer?.cancel();
      })
      ..listen(authProvider, (_, user) => unawaited(_onUser(user)));
    unawaited(_load());
    return const ChatState();
  }

  Future<void> _load() async {
    final (saved, history, sync) = await (
      _store.load(),
      _store.loadHistory(),
      _store.loadSync(),
    ).wait;
    if (!ref.mounted) return;
    // Keep anything marked while it loaded.
    _sync = sync.copyWith(
      dirty: {...sync.dirty, ..._sync.dirty},
      pendingDeletes: {...sync.pendingDeletes, ..._sync.pendingDeletes},
    );
    // Don't overwrite anything the user did while it loaded.
    if (_touched) {
      _history.merge(history, _currentId);
      await _loadedNow();
      return;
    }
    // Before chat history, the one chat was kept on its own: it becomes
    // the first saved chat.
    if (history.currentId case final id?) _currentId = id;
    _history.merge(history, _currentId);
    final messages = [...saved.messages];
    // An answer cut off by the app closing has nothing to show.
    if (messages.isNotEmpty &&
        !messages.last.isUser &&
        messages.last.text.isEmpty) {
      messages.removeLast();
    }
    state = ChatState(messages: messages, scopeId: saved.scopeId);
    _save();
    await _loadedNow();
  }

  Future<void> _loadedNow() async {
    _loaded = true;
    await _onUser(ref.read(authProvider));
  }

  /// Adopts the signed-in [user]'s chats: another account's chats leave
  /// this phone first, and chats from before any sign-in join this
  /// account.
  Future<void> _onUser(AppUser? user) async {
    if (!_loaded || user == null || !ref.mounted) return;
    if (_sync.owner != user.id) {
      if (_sync.owner != null) {
        _wipeLocal();
        _sync = ChatSyncState(owner: user.id);
      } else {
        _sync = _sync.copyWith(
          owner: user.id,
          dirty: {
            ..._sync.dirty,
            for (final t in ref.read(chatHistoryProvider).threads) t.id,
          },
        );
      }
      _saveSync();
    }
    await _syncNow(pull: true);
  }

  /// Takes every chat off this phone, for another account signing in.
  void _wipeLocal() {
    _pushTimer?.cancel();
    stop();
    _currentId = _newChatId();
    state = const ChatState();
    unawaited(_store.save((messages: const <ChatMessage>[], scopeId: null)));
    _history
      ..replaceAll(const [])
      ..setCurrent(_currentId);
  }

  void _saveSync() => unawaited(_store.saveSync(_sync));

  /// Marks chat [id] for backing up, shortly.
  void _changed(String id) {
    // Already waiting to go up, as while an answer streams in.
    if (_sync.dirty.contains(id)) return _schedulePush();
    _sync = _sync.copyWith(
      dirty: {..._sync.dirty, id},
      pendingDeletes: {..._sync.pendingDeletes}..remove(id),
    );
    _saveSync();
    _schedulePush();
  }

  void _schedulePush() {
    _pushTimer?.cancel();
    _pushTimer = Timer(pushDelay, () => unawaited(_syncNow()));
  }

  /// Backs up what changed now, and with [pull] fetches the cloud's chats
  /// first. Failures wait for the next change, sign-in or launch.
  Future<void> syncNow({bool pull = false}) => _syncNow(pull: pull);

  Future<void> _syncNow({bool pull = false}) async {
    _pullWanted |= pull;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && ref.mounted);
    } on CloudSyncFailure catch (e) {
      debugPrint('Chat backup failed, will retry: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce() async {
    if (!_loaded || !ref.mounted) return;
    final cloud = ref.read(cloudSyncProvider);
    final user = ref.read(authProvider);
    if (cloud == null || user == null || user.id != _sync.owner) return;
    bool stillHere() => ref.mounted && ref.read(authProvider)?.id == user.id;
    if (_pullWanted) {
      final remote = await cloud.chatList();
      if (!stillHere()) return;
      _applyCloud(remote);
      _pullWanted = false;
    }
    if (_sync.pendingDeletes.isNotEmpty) {
      final ids = [..._sync.pendingDeletes];
      await cloud.chatDelete(ids);
      if (!stillHere()) return;
      _sync = _sync.copyWith(
        pendingDeletes: _sync.pendingDeletes.difference(ids.toSet()),
      );
      _saveSync();
    }
    final dirty = [..._sync.dirty];
    for (var i = 0; i < dirty.length; i += _batch) {
      final sent = <String, DateTime>{};
      final batch =
          <({String id, Map<String, Object?> data, DateTime updatedAt})>[];
      for (final id in dirty.skip(i).take(_batch)) {
        final t = _history.byId(id);
        final data = t?.toJson();
        if (t == null ||
            data == null ||
            jsonEncode(data).length > _maxChatChars) {
          _sync = _sync.copyWith(dirty: {..._sync.dirty}..remove(id));
          continue;
        }
        sent[id] = t.changedAt;
        batch.add((id: id, data: data, updatedAt: t.changedAt));
      }
      if (batch.isEmpty) {
        _saveSync();
        continue;
      }
      final kept = await cloud.chatPut(batch);
      if (!stillHere()) return;
      // Done, unless it changed again while it went up.
      _sync = _sync.copyWith(
        dirty: {
          for (final id in _sync.dirty)
            if (!sent.containsKey(id) ||
                _history.byId(id)?.changedAt != sent[id])
              id,
        },
      );
      _saveSync();
      // The cloud has newer: fetch it.
      if (kept.isNotEmpty) {
        _pullWanted = true;
        _again = true;
      }
    }
  }

  /// Merges the cloud's chats into this phone's, and the open chat with
  /// them.
  void _applyCloud(List<CloudChat> remote) {
    final merge = mergeCloudChats(
      ref.read(chatHistoryProvider).threads,
      remote,
      pendingDeletes: _sync.pendingDeletes,
    );
    _history.replaceAll(merge.threads);
    _sync = _sync.copyWith(dirty: {..._sync.dirty, ...merge.push});
    _saveSync();
    if (merge.removed.contains(_currentId)) {
      // Deleted on another phone: start a new chat.
      stop();
      _currentId = _newChatId();
      state = ChatState(scopeId: state.scopeId);
      unawaited(
        _store.save((messages: const <ChatMessage>[], scopeId: state.scopeId)),
      );
      _history.setCurrent(_currentId);
    } else if (merge.replaced.contains(_currentId) && !state.streaming) {
      final t = _history.byId(_currentId);
      if (t != null) {
        state = state.copyWith(messages: t.messages, clearError: true);
        unawaited(_store.save((messages: t.messages, scopeId: state.scopeId)));
      }
    }
  }

  void _save() {
    unawaited(_store.save((messages: state.messages, scopeId: state.scopeId)));
    // Kept in the history once something has been said.
    final messages = [
      for (final m in state.messages)
        if (m.isUser || m.text.trim().isNotEmpty) m,
    ];
    if (!messages.any((m) => m.isUser)) {
      _history.setCurrent(_currentId);
      return;
    }
    final existing = _history.byId(_currentId);
    // Nothing new: leave it, so opening the app doesn't count as an edit
    // and overwrite a newer one from another phone.
    if (existing != null &&
        listEquals(existing.messages, messages) &&
        existing.scopeId == state.scopeId) {
      _history.setCurrent(_currentId);
      return;
    }
    final last = messages.last.at;
    final now = DateTime.now();
    _history.upsert(
      existing?.copyWith(
            messages: messages,
            scopeId: state.scopeId,
            clearScope: state.scopeId == null,
            updatedAt: last,
            editedAt: now,
          ) ??
          ChatThread(
            id: _currentId,
            createdAt: messages.first.at,
            updatedAt: last,
            messages: messages,
            scopeId: state.scopeId,
            editedAt: now,
          ),
      currentId: _currentId,
    );
    _changed(_currentId);
  }

  /// The open chat's id in the history.
  String get currentId => _currentId;

  /// Opens a saved chat; the one open now stays in the history.
  void open(String id) {
    if (id == _currentId) return;
    final thread = _history.byId(id);
    if (thread == null) return;
    _touched = true;
    stop();
    _currentId = id;
    final known = ref
        .read(recordingsProvider)
        .any((r) => r.id == thread.scopeId);
    state = ChatState(
      messages: thread.messages,
      // A recording deleted since: the chat goes back to all of them.
      scopeId: known ? thread.scopeId : null,
    );
    _save();
  }

  /// Renames saved chat [id]; an empty [title] goes back to its first
  /// question.
  void rename(String id, String title) {
    final t = title.trim();
    final now = DateTime.now();
    _history.update(
      id,
      (c) => t.isEmpty
          ? c.copyWith(clearTitle: true, editedAt: now)
          : c.copyWith(customTitle: t, editedAt: now),
    );
    if (_history.byId(id) != null) _changed(id);
  }

  void togglePin(String id) {
    _history.update(
      id,
      (c) => c.copyWith(pinned: !c.pinned, editedAt: DateTime.now()),
    );
    if (_history.byId(id) != null) _changed(id);
  }

  /// Deletes saved chat [id] and returns it, for Undo. Deleting the open
  /// chat starts a new one.
  ChatThread? delete(String id) {
    final thread = _history.byId(id);
    if (thread == null) return null;
    _history.remove(id);
    _sync = _sync.copyWith(
      dirty: {..._sync.dirty}..remove(id),
      pendingDeletes: {..._sync.pendingDeletes, id},
    );
    _saveSync();
    _schedulePush();
    if (id == _currentId) {
      _touched = true;
      stop();
      _currentId = _newChatId();
      state = ChatState(scopeId: state.scopeId);
      unawaited(
        _store.save((messages: const <ChatMessage>[], scopeId: state.scopeId)),
      );
      _history.setCurrent(_currentId);
    }
    return thread;
  }

  /// Puts back a chat [delete] took out.
  void restore(ChatThread thread) {
    // Once the deletion has reached the cloud, the chat comes back as a
    // new one there: the deleted one stays deleted on every phone.
    final sent = !_sync.pendingDeletes.contains(thread.id);
    final back = sent
        ? ChatThread(
            id: _newChatId(),
            createdAt: thread.createdAt,
            updatedAt: thread.updatedAt,
            messages: thread.messages,
            scopeId: thread.scopeId,
            customTitle: thread.customTitle,
            pinned: thread.pinned,
            editedAt: DateTime.now(),
          )
        : thread;
    _history.upsert(back, currentId: _currentId);
    _changed(back.id);
  }

  /// Points the chat at one recording, or all of them with null.
  void focusOn(String? recordingId) {
    _touched = true;
    state = recordingId == null
        ? state.copyWith(clearScope: true)
        : state.copyWith(scopeId: recordingId);
    _save();
  }

  /// Shows a voice note or video the user just sent with "+" in the
  /// conversation, as a message of theirs naming it. It has no text, so
  /// the server leaves it out of what the AI reads.
  void addUpload(String name) {
    _touched = true;
    final upload = ChatMessage(
      role: ChatRole.user,
      text: '',
      at: DateTime.now(),
      files: [name],
    );
    final messages = [...state.messages];
    // An answer streaming in writes into the last message: keep it last.
    messages.insert(
      state.streaming && messages.isNotEmpty
          ? messages.length - 1
          : messages.length,
      upload,
    );
    state = state.copyWith(messages: messages);
    _save();
  }

  /// Starts a new conversation; the last one stays in the history, and
  /// the scope stays.
  void newChat() {
    _touched = true;
    stop();
    _currentId = _newChatId();
    state = ChatState(scopeId: state.scopeId);
    _save();
  }

  /// The answer, with the focused recording's attachments sent along.
  Stream<String> _ask(
    List<ChatMessage> history,
    List<Recording> recordings,
    String? scopeId,
  ) async* {
    final focused = scopeId != null;
    final files = focused && recordings.isNotEmpty
        ? await aiFiles(
            recordings.first.attachments,
            ref.read(attachmentFilesProvider),
            limit: ref.read(attachmentLimitProvider),
          )
        : const <AiFile>[];
    final frames = focused && recordings.isNotEmpty
        ? await aiFrames(
            recordings.first.frames,
            ref.read(attachmentFilesProvider),
          )
        : const <AiFrame>[];
    yield* ref
        .read(aiServiceProvider)
        .chat(
          messages: history,
          recordings: recordings,
          focused: focused,
          files: files,
          frames: frames,
        );
  }

  /// Asks [text] and streams the answer into a new assistant message.
  /// [files] names what the user attached with it, to show.
  void send(String text, {List<String> files = const []}) {
    final question = text.trim();
    if (question.isEmpty || state.streaming) return;
    _touched = true;
    ref
        .read(usageDataProvider)
        .count(UsageEvent.questionAsked(withFiles: files.isNotEmpty));

    final all = chatReadyRecordings(ref.read(recordingsProvider));
    var scopeId = state.scopeId;
    if (scopeId != null && !all.any((r) => r.id == scopeId)) scopeId = null;
    final recordings = scopeId == null
        ? all
        : all.where((r) => r.id == scopeId).toList();

    final now = DateTime.now();
    final history = [
      ...state.messages,
      ChatMessage(role: ChatRole.user, text: question, at: now, files: files),
    ];
    state = ChatState(
      messages: [
        ...history,
        ChatMessage(role: ChatRole.assistant, text: '', at: now),
      ],
      scopeId: scopeId,
      streaming: true,
    );
    _save();

    final buffer = StringBuffer();
    _answer = _ask(history, recordings, scopeId).listen(
      (chunk) {
        buffer.write(chunk);
        _setAnswer(buffer.toString());
      },
      onError: (Object e, StackTrace st) {
        if (e is! AiFailure) {
          debugPrint('chat failed: $e\n$st');
        }
        final l = ref.read(l10nProvider);
        if (e is AiPlanLimit) {
          unawaited(ref.read(planProvider.notifier).refresh());
        }
        _finish(
          error: e is AiFailure ? e.localized(l) : l.somethingWentWrong,
          planLimited: e is AiPlanLimit,
        );
      },
      onDone: _finish,
      cancelOnError: true,
    );
  }

  void _setAnswer(String text) {
    final messages = [...state.messages];
    messages[messages.length - 1] = messages.last.withText(text);
    state = state.copyWith(messages: messages);
  }

  void _finish({String? error, bool planLimited = false}) {
    _answer = null;
    final messages = [...state.messages];
    if (messages.isNotEmpty &&
        !messages.last.isUser &&
        messages.last.text.trim().isEmpty) {
      messages.removeLast();
    }
    state = ChatState(
      messages: messages,
      scopeId: state.scopeId,
      error: error,
      planLimited: planLimited,
    );
    _save();
  }

  /// Stops the answer that is arriving, keeping what came so far.
  void stop() {
    if (!state.streaming) return;
    unawaited(_answer?.cancel());
    _finish();
  }

  /// Asks the last question again after a failed answer.
  void retry() {
    if (state.streaming) return;
    final messages = [...state.messages];
    if (messages.isNotEmpty && !messages.last.isUser) messages.removeLast();
    // The last question, past any voice note or video sent since.
    final i = messages.lastIndexWhere(
      (m) => m.isUser && m.text.trim().isNotEmpty,
    );
    if (i < 0) return;
    final question = messages.removeAt(i).text;
    state = state.copyWith(messages: messages, clearError: true);
    send(question);
  }
}

final chatProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
