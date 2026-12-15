import 'dart:async';
import 'dart:convert';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the current chat is kept between launches.
abstract interface class ChatStore {
  Future<ChatSnapshot> load();
  Future<void> save(ChatSnapshot chat);
}

class SharedPrefsChatStore implements ChatStore {
  static const _key = 'chat.current';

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

/// The chat about the user's recordings: the single write path for it.
class ChatController extends Notifier<ChatState> {
  ChatStore get _store => ref.read(chatStoreProvider);
  StreamSubscription<String>? _answer;
  bool _touched = false;

  @override
  ChatState build() {
    ref.onDispose(() => unawaited(_answer?.cancel()));
    unawaited(_load());
    return const ChatState();
  }

  Future<void> _load() async {
    final saved = await _store.load();
    // Don't overwrite anything the user did while it loaded.
    if (!ref.mounted || _touched) return;
    final messages = [...saved.messages];
    // An answer cut off by the app closing has nothing to show.
    if (messages.isNotEmpty &&
        !messages.last.isUser &&
        messages.last.text.isEmpty) {
      messages.removeLast();
    }
    state = ChatState(messages: messages, scopeId: saved.scopeId);
  }

  void _save() => unawaited(
    _store.save((messages: state.messages, scopeId: state.scopeId)),
  );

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

  /// Clears the conversation; the scope stays.
  void newChat() {
    _touched = true;
    unawaited(_answer?.cancel());
    _answer = null;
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
