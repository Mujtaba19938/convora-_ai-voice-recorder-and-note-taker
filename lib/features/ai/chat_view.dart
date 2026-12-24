import 'dart:async';
import 'dart:math' as math;

import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/liquid.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_report.dart';
import 'package:convora/features/ai/answer_glow.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/attachment_widgets.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/voice_note_import.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Ask questions about your recordings and get answers as they arrive.
class ChatView extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<ChatView> {
  final _input = TextEditingController();

  /// Files added since the last question, and the recording they're on.
  var _pending = <Attachment>[];
  String? _pendingFor;

  /// A voice note picked from Files that's still being transcribed; the
  /// chat turns to it once it's ready.
  String? _awaiting;

  /// Runs from the end of an answer until the tab bar goes.
  Timer? _hideNavBar;

  @override
  void dispose() {
    _hideNavBar?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final question = text ?? _input.text;
    if (question.trim().isEmpty) return;
    final scope = ref.read(chatProvider).scopeId;
    final files = [
      if (scope != null && scope == _pendingFor)
        for (final a in _pending) a.name,
    ];
    ref.read(chatProvider.notifier).send(question, files: files);
    _input.clear();
    setState(() => _pending = []);
  }

  /// "+": a voice note or audio file from Files, or photos and documents
  /// for a recording. With no recordings yet, only a voice note can go.
  Future<void> _add(List<Recording> recordings) async {
    if (recordings.isEmpty) return await _addVoiceNotes();
    final l = context.l10n;
    final pick = await showChoiceSheet<_AddChoice>(
      context,
      iconColor: AppTokens.of(context).brand,
      choices: [
        SheetChoice(
          l.voiceNoteFromFiles,
          _AddChoice.voiceNote,
          icon: Icons.graphic_eq_rounded,
        ),
        SheetChoice(
          l.attachPhotos,
          _AddChoice.photos,
          icon: Icons.photo_library_outlined,
        ),
        SheetChoice(
          l.attachCamera,
          _AddChoice.camera,
          icon: Icons.photo_camera_outlined,
        ),
        SheetChoice(
          l.attachDocument,
          _AddChoice.documents,
          icon: Icons.description_outlined,
        ),
      ],
    );
    if (pick == null || !mounted) return;
    final source = switch (pick) {
      _AddChoice.voiceNote => null,
      _AddChoice.photos => PickSource.photos,
      _AddChoice.camera => PickSource.camera,
      _AddChoice.documents => PickSource.documents,
    };
    if (source == null) return await _addVoiceNotes();
    final result = await addAttachments(
      context,
      ref,
      recordingId: ref.read(chatProvider).scopeId,
      choices: recordings,
      source: source,
    );
    if (result == null || !mounted) return;
    final chat = ref.read(chatProvider.notifier);
    if (ref.read(chatProvider).scopeId != result.recordingId) {
      // The files are on that recording, so the question is about it.
      chat.focusOn(result.recordingId);
    }
    setState(() {
      _pending = [
        if (_pendingFor == result.recordingId) ..._pending,
        ...result.added,
      ];
      _pendingFor = result.recordingId;
    });
  }

  Future<void> _addVoiceNotes() async {
    final ids = await importVoiceNotes(context, ref);
    if (ids.isEmpty || !mounted) return;
    // It goes in the conversation straight away (and in History too).
    final repo = ref.read(recordingsProvider.notifier);
    for (final id in ids) {
      if (repo.byId(id) case final r?) {
        ref.read(chatProvider.notifier).addUpload(r.name);
      }
    }
    setState(() => _awaiting = ids.last);
    // It may already be done.
    _onRecordings(null, ref.read(recordingsProvider));
  }

  /// Turns the chat to the awaited voice note once it's transcribed.
  void _onRecordings(List<Recording>? _, List<Recording> next) {
    final id = _awaiting;
    if (id == null) return;
    Recording? r;
    for (final x in next) {
      if (x.id == id) r = x;
    }
    final l = context.l10n;
    final toast = Toaster.of(context);
    if (r == null || r.aiStatus == AiStatus.failed) {
      setState(() => _awaiting = null);
      if (r != null) {
        unawaited(toast.show(l.voiceNoteFailed, kind: ToastKind.error));
      }
      return;
    }
    if (chatReadyRecordings([r]).isEmpty) return;
    setState(() => _awaiting = null);
    ref.read(chatProvider.notifier).focusOn(id);
    unawaited(toast.show(l.voiceNoteReady));
  }

  /// Puts the tab bar away once an answer is complete and its glow has faded.
  void _onChat(ChatState? was, ChatState now) {
    if (now.streaming) {
      _hideNavBar?.cancel();
      return;
    }
    final answered =
        (was?.streaming ?? false) &&
        now.error == null &&
        now.messages.isNotEmpty &&
        !now.messages.last.isUser;
    if (!answered) {
      // A failed answer, or another chat.
      if (now.error != null || now.messages.isEmpty) _showNavBar();
      return;
    }
    // A screen reader's user couldn't tell where the tabs went.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    _hideNavBar?.cancel();
    _hideNavBar = Timer(AnswerGlow.fadeOut, () {
      if (mounted && ref.read(selectedTabProvider) == AppTab.ai) {
        ref.read(navBarHiddenProvider.notifier).hide();
      }
    });
  }

  void _showNavBar() {
    _hideNavBar?.cancel();
    ref.read(navBarHiddenProvider.notifier).show();
  }

  void _removePending(Attachment a) {
    final id = _pendingFor;
    if (id != null) ref.read(recordingsProvider.notifier).detach(id, a.id);
    setState(() => _pending = [..._pending]..remove(a));
  }

  Future<void> _pickScope(List<Recording> recordings) async {
    final picked = await showAppSheet<_Scope>(
      context,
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
    ref
      ..listen(recordingsProvider, _onRecordings)
      ..listen(chatProvider, _onChat);
    final chat = ref.watch(chatProvider);
    final all = ref.watch(recordingsProvider);
    final recordings = chatReadyRecordings(all);
    Recording? awaited;
    for (final r in all) {
      if (r.id == _awaiting) awaited = r;
    }
    Recording? scope;
    for (final r in recordings) {
      if (r.id == chat.scopeId) scope = r;
    }
    final canAsk = recordings.isNotEmpty;
    final navHidden = ref.watch(navBarHiddenProvider);
    final count = chat.messages.length;
    final hasError = chat.error != null;

    final column = Column(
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
                  onAddVoiceNote: _awaiting == null
                      ? () => unawaited(_addVoiceNotes())
                      : null,
                )
              : _TouchDetector(
                  onTouch: _showNavBar,
                  // Reversed, so the newest message stays in view while the
                  // keyboard opens and while an answer streams in.
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      Space.md,
                      Space.lg,
                      Space.md,
                    ),
                    itemCount: count + (hasError ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (hasError && i == 0) {
                        return _ErrorRow(
                          message: chat.error!,
                          onRetry: ref.read(chatProvider.notifier).retry,
                          planLimited: chat.planLimited,
                        );
                      }
                      final index = count - 1 - (hasError ? i - 1 : i);
                      final message = chat.messages[index];
                      return message.isUser
                          ? _UserBubble(message.text, files: message.files)
                          : _AnswerCard(
                              text: message.text,
                              arriving: index == count - 1 && chat.streaming,
                            );
                    },
                  ),
                ),
        ),
        if (awaited != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
            child: _TranscribingRow(
              name: awaited.name,
              waiting: awaited.isWaiting,
            ),
          ),
        // Moves down into the tab bar's place when that is away.
        TweenAnimationBuilder(
          tween: Tween<double>(end: navHidden ? Space.md : navPillClearance),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : navBarMotion,
          curve: Curves.easeInOutCubic,
          builder: (context, clearance, child) => Padding(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              // Rides on the keyboard as it animates in.
              math.max(
                MediaQuery.viewInsetsOf(context).bottom + Space.sm,
                MediaQuery.paddingOf(context).bottom + clearance,
              ),
            ),
            child: child,
          ),
          child: _InputBar(
            controller: _input,
            enabled: canAsk,
            canAdd: _awaiting == null,
            streaming: chat.streaming,
            onSend: _send,
            onStop: ref.read(chatProvider.notifier).stop,
            onAdd: () => unawaited(_add(recordings)),
            pending: chat.scopeId == _pendingFor ? _pending : const [],
            onRemove: _removePending,
          ),
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // Behind everything, and above the keyboard.
        Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: AnswerGlow(
            active: chat.streaming,
            progress: chat.streaming ? chat.messages.last.text.length : 0,
          ),
        ),
        column,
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
    required this.onAddVoiceNote,
  });

  final bool canAsk;
  final bool focused;
  final ValueChanged<String> onSuggestion;

  /// Null while a voice note is already being transcribed.
  final VoidCallback? onAddVoiceNote;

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
          if (!canAsk) ...[
            const SizedBox(height: Space.md),
            Text(
              l.chatNothingVoiceHint,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
            ),
            const SizedBox(height: Space.lg),
            FilledButton.tonalIcon(
              onPressed: onAddVoiceNote,
              icon: const Icon(Icons.graphic_eq_rounded),
              label: Text(l.addVoiceNote),
            ),
          ],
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
  const new(this.text, {this.files = const []});

  final String text;

  /// Names of the files sent with the question.
  final List<String> files;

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final f in files)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.attach_file_rounded,
                            size: 16,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: Space.xs),
                          Flexible(
                            child: Text(
                              f,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // A voice note or video sent with "+" is just its name.
                  if (text.isNotEmpty)
                    Text(
                      text,
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(color: Colors.white),
                    ),
                ],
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
    final toast = Toaster.of(context);
    final copied = context.l10n.answerCopied;
    await Clipboard.setData(ClipboardData(text: text));
    unawaited(toast.show(copied));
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
              Row(
                children: [
                  const Expanded(child: AiLabel()),
                  ReportAiButton(kind: AiContentKind.chat, text: text),
                  IconButton(
                    tooltip: context.l10n.copyAnswer,
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                    onPressed: () => unawaited(_copy(context)),
                  ),
                ],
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
  const new({
    required this.message,
    required this.onRetry,
    this.planLimited = false,
  });

  final String message;
  final VoidCallback onRetry;

  /// Offers the plans instead of a retry, which would fail the same way.
  final bool planLimited;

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
            onPressed: planLimited
                ? () => unawaited(context.push('/plans'))
                : onRetry,
            style: TextButton.styleFrom(foregroundColor: tokens.brand),
            child: Text(
              planLimited ? context.l10n.seePlans : context.l10n.retry,
            ),
          ),
        ],
      ),
    );
  }
}

/// Calls [onTouch] when the conversation is tapped or scrolled by hand.
class _TouchDetector extends StatelessWidget {
  const new({required this.onTouch, required this.child});

  final VoidCallback onTouch;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => onTouch(),
    onPointerSignal: (_) => onTouch(),
    child: RepaintBoundary(child: child),
  );
}

/// The pill at the bottom: add files, type, send.
class _InputBar extends StatelessWidget {
  const new({
    required this.controller,
    required this.enabled,
    required this.canAdd,
    required this.streaming,
    required this.onSend,
    required this.onStop,
    required this.onAdd,
    required this.pending,
    required this.onRemove,
  });

  final TextEditingController controller;
  final bool enabled;

  /// Whether "+" works: also with nothing to ask about yet, since a voice
  /// note can be added from Files.
  final bool canAdd;
  final bool streaming;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final VoidCallback onAdd;

  /// Files added since the last question, shown above the text.
  final List<Attachment> pending;
  final ValueChanged<Attachment> onRemove;

  // A round 44 dp button inside a 56 dp pill.
  static const _button = 44.0;
  static const _radius = 28.0;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final l = context.l10n;
    // A faint wash of the text colour: shows on the pill in light and dark.
    final circle = tokens.ink.withValues(alpha: 0.08);
    return GlassSurface(
      role: GlassRole.controls,
      radius: _radius,
      tint: tokens.surfaceCard.withValues(alpha: 0.92),
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pending.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.xs,
                Space.xs,
                Space.xs,
                Space.xs,
              ),
              // Wraps to a new line rather than running past the pill.
              child: Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final a in pending)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsetsDirectional.only(start: 2),
                      avatar: Icon(attachmentIcon(a.kind), size: 16),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Text(
                          a.name,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      onDeleted: () => onRemove(a),
                      deleteIcon: const Icon(Icons.close_rounded, size: 16),
                      deleteButtonTooltipMessage: l.removeFile,
                      shape: const StadiumBorder(),
                      side: BorderSide(color: tokens.cardBorder),
                      backgroundColor: circle,
                    ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton.filledTonal(
                tooltip: l.addFiles,
                onPressed: canAdd && !streaming ? onAdd : null,
                style: IconButton.styleFrom(
                  backgroundColor: circle,
                  foregroundColor: tokens.ink,
                  disabledBackgroundColor: circle,
                  fixedSize: const Size.square(_button),
                  minimumSize: const Size.square(_button),
                ),
                icon: const Icon(Icons.add_rounded, size: 26),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: enabled ? l.chatEmptyTitle : l.nothingToAsk,
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    // Centres one line on the 44 dp buttons.
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: Space.xs),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, value, _) {
                  final canSend = enabled && value.text.trim().isNotEmpty;
                  return IconButton.filled(
                    tooltip: streaming ? l.stop : l.send,
                    onPressed: streaming ? onStop : (canSend ? onSend : null),
                    style: IconButton.styleFrom(
                      backgroundColor: tokens.inkButton,
                      foregroundColor: tokens.onInkButton,
                      disabledBackgroundColor: circle,
                      disabledForegroundColor: tokens.inkMuted,
                      fixedSize: const Size.square(_button),
                      minimumSize: const Size.square(_button),
                    ),
                    icon: Icon(
                      streaming
                          ? Icons.stop_rounded
                          : Icons.arrow_upward_rounded,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What "+" in the chat adds.
enum _AddChoice { voiceNote, photos, camera, documents }

/// "Transcribing ‹name›…" while a voice note from Files is on its way.
class _TranscribingRow extends StatelessWidget {
  const new({required this.name, required this.waiting});

  final String name;

  /// Whether it waits for the internet.
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          if (waiting)
            Icon(Icons.cloud_off_rounded, size: 14, color: tokens.inkMuted)
          else
            SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator.adaptive(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(tokens.brand),
              ),
            ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              waiting
                  ? '$name · ${context.l10n.statusWaiting}'
                  : context.l10n.transcribingVoiceNote(name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}
