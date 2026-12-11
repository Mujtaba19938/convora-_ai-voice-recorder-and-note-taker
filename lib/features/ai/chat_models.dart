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
