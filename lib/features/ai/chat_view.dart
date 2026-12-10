import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Ask questions about your recordings and get answers as they arrive.
class ChatView extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<ChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final question = text ?? _input.text;
    if (question.trim().isEmpty) return;
    ref.read(chatProvider.notifier).send(question);
    _input.clear();
  }

  /// Keeps the newest message in view as the answer grows.
  void _followBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _pickScope(List<Recording> recordings) async {
    final picked = await showModalBottomSheet<_Scope>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppTokens.of(context).surfaceCard,
      builder: (context) => _ScopeSheet(
        recordings: recordings,
        current: ref.read(chatProvider).scopeId,
      ),
    );
    if (picked != null && mounted) {
      ref.read(chatProvider.notifier).focusOn(picked.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider);
    final recordings = chatReadyRecordings(ref.watch(recordingsProvider));
    Recording? scope;
    for (final r in recordings) {
      if (r.id == chat.scopeId) scope = r;
    }
    ref.listen(chatProvider.select((c) => c.messages), (_, _) {
      _followBottom();
    });

    final canAsk = recordings.isNotEmpty;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bottom = keyboard
        ? Space.sm
        : MediaQuery.paddingOf(context).bottom + navPillClearance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canAsk)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _ScopeChip(
                label: scope?.name ?? context.l10n.allRecordings,
                focused: scope != null,
                onTap: () => unawaited(_pickScope(recordings)),
              ),
            ),
          ),
        Expanded(
          child: chat.messages.isEmpty
              ? _EmptyChat(
                  canAsk: canAsk,
                  focused: scope != null,
                  onSuggestion: _send,
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.lg,
                    Space.md,
                  ),
                  itemCount:
                      chat.messages.length + (chat.error == null ? 0 : 1),
                  itemBuilder: (context, i) {
                    if (i == chat.messages.length) {
                      return _ErrorRow(
                        message: chat.error!,
                        onRetry: ref.read(chatProvider.notifier).retry,
                      );
                    }
                    final message = chat.messages[i];
                    final last = i == chat.messages.length - 1;
                    return message.isUser
                        ? _UserBubble(message.text)
                        : _AnswerCard(
                            text: message.text,
                            arriving: last && chat.streaming,
                          );
                  },
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, bottom),
          child: _InputBar(
            controller: _input,
            enabled: canAsk,
            streaming: chat.streaming,
            onSend: _send,
            onStop: ref.read(chatProvider.notifier).stop,
          ),
        ),
      ],
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const new({required this.label, required this.focused, required this.onTap});

  final String label;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return ActionChip(
      onPressed: onTap,
      tooltip: context.l10n.chooseScope,
      avatar: Icon(
        focused ? Icons.graphic_eq_rounded : Icons.library_music_outlined,
        size: 18,
        color: tokens.brand,
      ),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(context.l10n.askingAbout(label), maxLines: 2)),
          const SizedBox(width: Space.xs),
          Icon(Icons.expand_more_rounded, size: 18, color: tokens.inkMuted),
        ],
      ),
      backgroundColor: tokens.surfaceCard.withValues(alpha: 0.85),
      side: BorderSide(color: tokens.cardBorder),
      shape: const StadiumBorder(),
    );
  }
}

/// A sheet result: the chosen recording id, or null for all recordings.
typedef _Scope = ({String? id});

class _ScopeSheet extends StatelessWidget {
  const new({required this.recordings, required this.current});

  final List<Recording> recordings;
  final String? current;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final dates = MaterialLocalizations.of(context);
    final l = context.l10n;

    Widget tile({
      required String title,
      required String? id,
      String? subtitle,
      IconData icon = Icons.graphic_eq_rounded,
    }) {
      final selected = id == current;
      return ListTile(
        leading: Icon(icon, color: tokens.brand),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: selected
            ? Icon(Icons.check_rounded, color: tokens.brand)
            : null,
        selected: selected,
        selectedColor: tokens.ink,
        onTap: () => Navigator.of(context).pop<_Scope>((id: id)),
      );
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Text(l.askAbout, style: text.titleMedium),
            ),
            tile(
              title: l.allRecordings,
              subtitle: l.withTranscripts(recordings.length),
              id: null,
              icon: Icons.library_music_outlined,
            ),
            for (final r in recordings)
              tile(
                title: r.name,
                subtitle: dates.formatMediumDate(r.createdAt),
                id: r.id,
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const new({
    required this.canAsk,
    required this.focused,
    required this.onSuggestion,
  });

  final bool canAsk;
  final bool focused;
  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final suggestions = focused
        ? [
            l.suggestThisRecording,
            l.suggestActions,
            l.suggestThreeBullets,
            l.suggestOpenQuestions,
          ]
        : [
            l.suggestLastRecording,
            l.suggestThisWeek,
            l.suggestMyActions,
            l.suggestMostTalked,
          ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        children: [
          const SizedBox(height: Space.lg),
          Icon(Icons.forum_outlined, size: 40, color: tokens.brand),
          const SizedBox(height: Space.md),
          Text(
            canAsk ? l.chatEmptyTitle : l.chatNothingTitle,
            textAlign: TextAlign.center,
            style: text.titleLarge?.copyWith(color: tokens.headline),
          ),
          const SizedBox(height: Space.sm),
          Text(
            canAsk ? l.chatEmptyBody : l.chatNothingBody,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
          ),
          if (canAsk) ...[
            const SizedBox(height: Space.lg),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final s in suggestions)
                  ActionChip(
                    label: Text(s),
                    onPressed: () => onSuggestion(s),
                    backgroundColor: tokens.surfaceCard.withValues(alpha: 0.85),
                    side: BorderSide(color: tokens.cardBorder),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        bottom: Space.md,
        start: Space.xxl,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.brandDeep,
            borderRadius: const BorderRadiusDirectional.only(
              topStart: Radius.circular(Radii.md),
              topEnd: Radius.circular(Radii.md),
              bottomStart: Radius.circular(Radii.md),
              bottomEnd: Radius.circular(Space.xs),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.sm + 2,
            ),
            child: Semantics(
              label: context.l10n.youAsked,
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const new({required this.text, required this.arriving});

  final String text;
  final bool arriving;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.l10n.answerCopied;
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        bottom: Space.md,
        end: Space.lg,
      ),
      child: GlassSurface(
        tint: tokens.surfaceCard.withValues(alpha: 0.9),
        radius: Radii.md,
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 16, color: tokens.brand),
                const SizedBox(width: Space.xs),
                Text(
                  'Convora',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: tokens.brand),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            if (text.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: Space.md),
                child: _Thinking(),
              )
            else
              SelectableText(text, style: style),
            if (!arriving && text.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  tooltip: context.l10n.copyAnswer,
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: tokens.inkMuted,
                  ),
                  onPressed: () => unawaited(_copy(context)),
                ),
              )
            else
              const SizedBox(height: Space.md),
          ],
        ),
      ),
    );
  }
}

/// "Reading your recordings…" with a pulsing dot while the answer starts.
class _Thinking extends StatefulWidget {
  const new();

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Semantics(
      liveRegion: true,
      label: context.l10n.readingRecordings,
      excludeSemantics: true,
      child: Row(
        children: [
          FadeTransition(
            opacity: Tween<double>(begin: 0.3, end: 1).animate(_pulse),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: tokens.brand,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            context.l10n.readingRecordings,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: tokens.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const new({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: tokens.recordDot, size: 20),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.recordDot),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: tokens.brand),
            child: Text(context.l10n.retry),
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const new({
    required this.controller,
    required this.enabled,
    required this.streaming,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool streaming;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return GlassSurface(
      tint: tokens.surfaceCard.withValues(alpha: 0.9),
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.md,
        Space.xs,
        Space.xs,
        Space.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              minLines: 1,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: enabled
                    ? context.l10n.chatEmptyTitle
                    : context.l10n.nothingToAsk,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: Space.md),
              ),
            ),
          ),
          const SizedBox(width: Space.xs),
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) {
              final canSend = enabled && value.text.trim().isNotEmpty;
              return IconButton.filled(
                tooltip: streaming ? context.l10n.stop : context.l10n.send,
                onPressed: streaming ? onStop : (canSend ? onSend : null),
                style: IconButton.styleFrom(
                  backgroundColor: tokens.inkButton,
                  foregroundColor: tokens.onInkButton,
                  minimumSize: const Size.square(kMinTap + 4),
                ),
                icon: Icon(
                  streaming ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
