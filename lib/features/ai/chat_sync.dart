import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:flutter/foundation.dart';

/// What the chat backup still has to do, kept between launches.
@immutable
class ChatSyncState {
  const new({
    this.owner,
    this.dirty = const {},
    this.pendingDeletes = const {},
  });

  factory fromJson(Map<String, Object?> json) => ChatSyncState(
    owner: json['owner'] as String?,
    dirty: {...?(json['dirty'] as List<Object?>?)?.whereType<String>()},
    pendingDeletes: {
      ...?(json['pendingDeletes'] as List<Object?>?)?.whereType<String>(),
    },
  );

  /// The account these chats belong to, or null before any sign-in.
  final String? owner;

  /// Chats changed here that the cloud doesn't have yet.
  final Set<String> dirty;

  /// Chats deleted here that the cloud still has.
  final Set<String> pendingDeletes;

  ChatSyncState copyWith({
    String? owner,
    Set<String>? dirty,
    Set<String>? pendingDeletes,
  }) => ChatSyncState(
    owner: owner ?? this.owner,
    dirty: dirty ?? this.dirty,
    pendingDeletes: pendingDeletes ?? this.pendingDeletes,
  );

  Map<String, Object?> toJson() => {
    'owner': owner,
    'dirty': [...dirty],
    'pendingDeletes': [...pendingDeletes],
  };
}

/// The result of [mergeCloudChats].
typedef ChatMerge = ({
  List<ChatThread> threads,

  /// Chats this phone has newer, or the cloud lacks: to back up.
  Set<String> push,

  /// Chats here that were deleted on another phone.
  Set<String> removed,

  /// Chats another phone added or changed.
  Set<String> replaced,
});

int _ms(DateTime t) => t.millisecondsSinceEpoch;

/// Merges what the cloud holds into the chats here. The newer edit wins;
/// a deleted marker removes a chat unless it was edited here after the
/// deletion; a chat deleted here and not yet deleted in the cloud stays
/// deleted.
ChatMerge mergeCloudChats(
  List<ChatThread> local,
  List<CloudChat> remote, {
  Set<String> pendingDeletes = const {},
}) {
  final byId = {for (final t in local) t.id: t};
  final push = <String>{};
  final removed = <String>{};
  final replaced = <String>{};
  final seen = <String>{};
  for (final c in remote) {
    seen.add(c.id);
    if (pendingDeletes.contains(c.id)) continue;
    final here = byId[c.id];
    if (c.deleted) {
      if (here == null) continue;
      if (_ms(here.changedAt) > _ms(c.updatedAt)) {
        push.add(c.id);
      } else {
        byId.remove(c.id);
        removed.add(c.id);
      }
      continue;
    }
    final there = ChatThread.fromJson({...c.data, 'id': c.id});
    if (there == null) continue;
    if (here == null) {
      byId[c.id] = there;
      replaced.add(c.id);
    } else if (_ms(here.changedAt) < _ms(c.updatedAt)) {
      if (here != there) {
        byId[c.id] = there;
        replaced.add(c.id);
      }
    } else if (_ms(here.changedAt) > _ms(c.updatedAt)) {
      push.add(c.id);
    }
  }
  for (final id in byId.keys) {
    if (!seen.contains(id)) push.add(id);
  }
  return (
    threads: [
      for (final t in local) ?byId[t.id],
      for (final t in byId.values)
        if (!local.any((l) => l.id == t.id)) t,
    ],
    push: push,
    removed: removed,
    replaced: replaced,
  );
}
