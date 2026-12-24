import 'dart:async';

import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/chat_models.dart';
import 'package:convora/features/library/organize.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The saved chats in a sheet from the bottom, like "Ask about": search,
/// grouped by when they were last used, tap to open, hold for rename, pin
/// and delete.
Future<void> showChatHistory(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppTokens.of(context).surfaceCard,
      builder: (_) => const _ChatHistorySheet(),
    );

class _ChatHistorySheet extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_ChatHistorySheet> createState() => _ChatHistorySheetState();
}

class _ChatHistorySheetState extends ConsumerState<_ChatHistorySheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _newChat() {
    ref.read(chatProvider.notifier).newChat();
    Navigator.of(context).pop();
  }

  void _open(ChatThread t) {
    ref.read(chatProvider.notifier).open(t.id);
    Navigator.of(context).pop();
  }

  Future<void> _actions(ChatThread t) async {
    final l = context.l10n;
    final chat = ref.read(chatProvider.notifier);
    final toast = Toaster.of(context);
    final pick = await showChoiceSheet<_Action>(
      context,
      title: t.title ?? l.untitledChat,
      iconColor: AppTokens.of(context).brand,
      choices: [
        SheetChoice(l.renameChat, _Action.rename, icon: Icons.edit_outlined),
        SheetChoice(
          t.pinned ? l.unpinChat : l.pinChat,
          _Action.pin,
          icon: t.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
        ),
        SheetChoice(
          l.deleteChat,
          _Action.delete,
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case _Action.rename:
        final name = await askName(
          context,
          title: l.renameChat,
          action: l.rename,
          label: l.chatName,
          initial: t.title ?? '',
          maxLength: 80,
        );
        if (name != null) chat.rename(t.id, name);
      case _Action.pin:
        chat.togglePin(t.id);
      case _Action.delete:
        final gone = chat.delete(t.id);
        if (gone == null) return;
        unawaited(
          toast.show(
            l.chatDeleted,
            actionLabel: l.undo,
            onAction: () => chat.restore(gone),
          ),
        );
    }
  }

  String _groupName(ChatGroup g) {
    final l = context.l10n;
    return switch (g) {
      ChatGroup.pinned => l.chatsPinned,
      ChatGroup.today => l.chatsToday,
      ChatGroup.yesterday => l.chatsYesterday,
      ChatGroup.week => l.chatsWeek,
      ChatGroup.older => l.chatsOlder,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final history = ref.watch(chatHistoryProvider);
    final currentId = ref.read(chatProvider.notifier).currentId;
    final recordings = {for (final r in ref.watch(recordingsProvider)) r.id: r};
    final shown = [
      for (final t in history.threads)
        if (t.matches(_query)) t,
    ];
    final now = ref.read(clockProvider)();
    final groups = groupThreads(shown, now);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, scroll) => CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.sm,
                Space.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(l.chatHistory, style: text.titleLarge),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _newChat,
                    icon: const Icon(Icons.add_comment_outlined),
                    label: Text(l.newChat),
                  ),
                ],
              ),
            ),
          ),
          if (history.threads.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  0,
                  Space.lg,
                  Space.sm,
                ),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l.searchChats,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l.clearSearch,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    filled: true,
                    fillColor: tokens.surfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.pill),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: Space.sm,
                    ),
                  ),
                ),
              ),
            ),
          if (shown.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Text(
                  history.threads.isEmpty ? l.chatsEmpty : l.chatsNoMatch,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
                ),
              ),
            ),
          for (final (group, threads) in groups) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.md,
                  Space.lg,
                  Space.xs,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    _groupName(group),
                    style: text.labelLarge?.copyWith(color: tokens.inkMuted),
                  ),
                ),
              ),
            ),
            SliverList.builder(
              itemCount: threads.length,
              itemBuilder: (context, i) => _ChatTile(
                thread: threads[i],
                open: threads[i].id == currentId,
                recording: recordings[threads[i].scopeId],
                onTap: () => _open(threads[i]),
                onLongPress: () => unawaited(_actions(threads[i])),
                now: now,
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
        ],
      ),
    );
  }
}

enum _Action { rename, pin, delete }

class _ChatTile extends StatelessWidget {
  const new({
    required this.thread,
    required this.open,
    required this.recording,
    required this.onTap,
    required this.onLongPress,
    required this.now,
  });

  final ChatThread thread;

  /// Today, for showing a time instead of a date.
  final DateTime now;

  /// Whether it's the chat open in the AI tab.
  final bool open;

  /// The recording it's about, when it's about one that still exists.
  final Recording? recording;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final l = context.l10n;
    final dates = MaterialLocalizations.of(context);
    final at = thread.updatedAt;
    final when =
        at.year == now.year && at.month == now.month && at.day == now.day
        ? dates.formatTimeOfDay(TimeOfDay.fromDateTime(at))
        : dates.formatMediumDate(at);
    final about = recording?.displayTitle ?? l.allRecordings;
    return ListTile(
      leading: Icon(
        recording == null
            ? Icons.chat_bubble_outline_rounded
            : recording!.video
            ? Icons.movie_outlined
            : Icons.graphic_eq_rounded,
        color: tokens.brand,
      ),
      title: Text(
        thread.title ?? l.untitledChat,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        open ? '${l.openChat} · $about' : '$about · $when',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: thread.pinned
          ? Icon(Icons.push_pin_rounded, size: 18, color: tokens.inkMuted)
          : null,
      selected: open,
      selectedColor: tokens.ink,
      selectedTileColor: tokens.brand.withValues(alpha: 0.10),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
