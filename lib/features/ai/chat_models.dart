import 'package:flutter/foundation.dart';

/// Who wrote a chat message.
enum ChatRole { user, assistant }

/// One message in the chat about the user's recordings.
@immutable
class ChatMessage {
  const new({
    required this.role,
    required this.text,
    required this.at,
    this.files = const [],
  });

  factory fromJson(Map<String, Object?> json) => ChatMessage(
    role: ChatRole.values.asNameMap()[json['role']] ?? ChatRole.user,
    text: json['text'] as String? ?? '',
    at: DateTime.fromMillisecondsSinceEpoch(
      json['atMs'] as int? ?? 0,
      isUtc: true,
    ).toLocal(),
    files: [
      if (json['files'] case final List<Object?> names)
        for (final n in names)
          if (n is String) n,
    ],
  );

  final ChatRole role;
  final String text;
  final DateTime at;

  /// Names of the files the user attached with this message.
  final List<String> files;

  bool get isUser => role == ChatRole.user;

  ChatMessage withText(String text) =>
      ChatMessage(role: role, text: text, at: at, files: files);

  Map<String, Object?> toJson() => {
    'role': role.name,
    'text': text,
    'atMs': at.toUtc().millisecondsSinceEpoch,
    if (files.isNotEmpty) 'files': files,
  };

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.role == role &&
      other.text == text &&
      other.at == at &&
      listEquals(other.files, files);

  @override
  int get hashCode => Object.hash(role, text, at, Object.hashAll(files));
}

/// The saved part of the chat: what was said and which recording it is
/// about (null for all of them).
typedef ChatSnapshot = ({List<ChatMessage> messages, String? scopeId});

/// One saved conversation, for the chat history.
@immutable
class ChatThread {
  const new({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.messages = const [],
    this.scopeId,
    this.customTitle,
    this.pinned = false,
    this.editedAt,
  });

  /// Null when [json] isn't a usable chat.
  static ChatThread? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    DateTime time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(
      ms is int ? ms : 0,
      isUtc: true,
    ).toLocal();
    return ChatThread(
      id: id,
      createdAt: time(json['createdAtMs']),
      updatedAt: time(json['updatedAtMs']),
      messages: [
        if (json['messages'] case final List<Object?> list)
          for (final m in list)
            if (m is Map<String, Object?>) ChatMessage.fromJson(m),
      ],
      scopeId: json['scopeId'] as String?,
      customTitle: switch (json['title']) {
        final String t when t.trim().isNotEmpty => t.trim(),
        _ => null,
      },
      pinned: json['pinned'] == true,
      editedAt: json['editedAtMs'] is int ? time(json['editedAtMs']) : null,
    );
  }

  final String id;
  final DateTime createdAt;

  /// When something was last said, for sorting and grouping.
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  /// The recording it's about, or null for all of them.
  final String? scopeId;

  /// The name the user gave it, if they renamed it.
  final String? customTitle;

  /// Pinned chats stay at the top of the history.
  final bool pinned;

  /// When it last changed in any way (a message, a rename, a pin): the
  /// cloud keeps the version changed last.
  final DateTime? editedAt;

  /// The time the cloud compares.
  DateTime get changedAt => editedAt ?? updatedAt;

  /// The name shown in the history: the user's, else their first
  /// question (or the first file they sent), cut to fit; null when there
  /// is nothing to go by.
  String? get title {
    if (customTitle case final t?) return t;
    for (final m in messages) {
      if (!m.isUser) continue;
      final text = m.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (text.isNotEmpty) {
        return text.length > 60
            ? '${text.substring(0, 59).trimRight()}…'
            : text;
      }
      if (m.files.isNotEmpty) return m.files.first;
    }
    return null;
  }

  /// Whether every word of [query] is in its title or messages.
  bool matches(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return true;
    final haystack = [
      customTitle ?? '',
      for (final m in messages) ...[m.text, ...m.files],
    ].join(' ').toLowerCase();
    return words.every(haystack.contains);
  }

  ChatThread copyWith({
    List<ChatMessage>? messages,
    String? scopeId,
    bool clearScope = false,
    DateTime? updatedAt,
    String? customTitle,
    bool clearTitle = false,
    bool? pinned,
    DateTime? editedAt,
  }) => ChatThread(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    messages: messages ?? this.messages,
    scopeId: clearScope ? null : scopeId ?? this.scopeId,
    customTitle: clearTitle ? null : customTitle ?? this.customTitle,
    pinned: pinned ?? this.pinned,
    editedAt: editedAt ?? this.editedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAtMs': createdAt.toUtc().millisecondsSinceEpoch,
    'updatedAtMs': updatedAt.toUtc().millisecondsSinceEpoch,
    'messages': [for (final m in messages) m.toJson()],
    'scopeId': ?scopeId,
    'title': ?customTitle,
    if (pinned) 'pinned': true,
    if (editedAt != null)
      'editedAtMs': editedAt!.toUtc().millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is ChatThread &&
      other.id == id &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      listEquals(other.messages, messages) &&
      other.scopeId == scopeId &&
      other.customTitle == customTitle &&
      other.pinned == pinned &&
      other.editedAt == editedAt;

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    Object.hashAll(messages),
    scopeId,
    customTitle,
    pinned,
    editedAt,
  );
}

/// Where in the history a chat goes.
enum ChatGroup { pinned, today, yesterday, week, older }

/// [threads] grouped for the history, each group newest first; empty
/// groups left out. [now] is today.
List<(ChatGroup, List<ChatThread>)> groupThreads(
  List<ChatThread> threads,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  ChatGroup groupOf(ChatThread t) {
    if (t.pinned) return ChatGroup.pinned;
    final d = t.updatedAt;
    final day = DateTime(d.year, d.month, d.day);
    final days = today.difference(day).inDays;
    if (days <= 0) return ChatGroup.today;
    if (days == 1) return ChatGroup.yesterday;
    if (days < 7) return ChatGroup.week;
    return ChatGroup.older;
  }

  final sorted = [...threads]
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return [
    for (final g in ChatGroup.values)
      if (sorted.where((t) => groupOf(t) == g).toList() case final list
          when list.isNotEmpty)
        (g, list),
  ];
}
