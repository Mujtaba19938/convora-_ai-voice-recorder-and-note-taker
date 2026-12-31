import 'dart:async';
import 'dart:math' as math;

import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/border_beam.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_report.dart';
import 'package:convora/features/ai/ai_tab.dart';
import 'package:convora/features/ai/answer_glow.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/voice_message.dart';
import 'package:convora/features/home/app_shell.dart';
import 'package:convora/features/library/attachment_widgets.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/voice_note_import.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_controller.dart'
    show formatClock;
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

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The microphone goes quiet in the background: what was said until then
    // is sent.
    _lifecycle = AppLifecycleListener(
      onPause: () => unawaited(ref.read(voiceMessageProvider.notifier).send()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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

  /// The microphone: listens to a question in place of the text box.
  Future<void> _speak() async {
    FocusScope.of(context).unfocus();
    final l = context.l10n;
    final toast = Toaster.of(context);
    final allowed = await ref.read(voiceMessageProvider.notifier).start((text) {
      if (mounted) {
        _send(text);
      } else {
        ref.read(chatProvider.notifier).send(text);
      }
    });
    switch (allowed) {
      case MicPermission.granted:
        return;
      case MicPermission.denied:
        unawaited(toast.show(l.voiceMicNeeded, kind: ToastKind.error));
      case MicPermission.permanentlyDenied:
        unawaited(
          toast.show(
            l.voiceMicOff,
            kind: ToastKind.error,
            actionLabel: l.openSettings,
            onAction: () =>
                unawaited(ref.read(recorderServiceProvider).openSettings()),
          ),
        );
    }
  }

  /// The tab bar goes with the text box when a voice message starts. After
  /// the answer it stays away until the chat is touched.
  void _onVoice(VoiceState? was, VoiceState now) {
    if (now.isActive) {
      // A screen reader's user couldn't tell where the tabs went.
      if (!(was?.isActive ?? false) &&
          !MediaQuery.accessibleNavigationOf(context)) {
        ref.read(navBarHiddenProvider.notifier).hide();
      }
      return;
    }
    final chat = ref.read(chatProvider);
    final answered =
        was?.phase == VoicePhase.answering &&
        chat.error == null &&
        chat.messages.isNotEmpty &&
        !chat.messages.last.isUser;
    if (!answered) _showNavBar();
  }

  void _onChat(ChatState? was, ChatState now) {
    // Another chat was opened: the voice message was meant for the last one.
    if (was != null && was.messages != now.messages) {
      unawaited(ref.read(voiceMessageProvider.notifier).leave());
    }
    // A failed answer, or a new chat.
    if (now.error != null || now.messages.isEmpty) _showNavBar();
  }

  void _showNavBar() {
    if (ref.read(voiceMessageProvider).isActive) return;
    ref.read(navBarHiddenProvider.notifier).show();
  }

  void _leave(Object? _, Object? _) =>
      unawaited(ref.read(voiceMessageProvider.notifier).leave());

  void _removePending(Attachment a) {
    final id = _pendingFor;
    if (id != null) ref.read(recordingsProvider.notifier).detach(id, a.id);
    setState(() => _pending = [..._pending]..remove(a));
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
    ref
      ..listen(recordingsProvider, _onRecordings)
      ..listen(chatProvider, _onChat)
      ..listen(voiceMessageProvider, _onVoice)
      ..listen(selectedTabProvider, _leave)
      ..listen(aiTabModeProvider, _leave);
    final voice = ref.watch(voiceMessageProvider);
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
          child: _VoiceSwap(
            voice: voice,
            onCancel: () =>
                unawaited(ref.read(voiceMessageProvider.notifier).cancel()),
            onSend: () =>
                unawaited(ref.read(voiceMessageProvider.notifier).send()),
            onRetry: () =>
                unawaited(ref.read(voiceMessageProvider.notifier).retry()),
            child: BorderBeam(
              // From sending a question until its answer is complete.
              active: chat.streaming && !voice.isActive,
              radius: _InputBar._radius,
              child: _InputBar(
                controller: _input,
                enabled: canAsk,
                canAdd: _awaiting == null,
                streaming: chat.streaming,
                onSend: _send,
                onSpeak: () => unawaited(_speak()),
                onStop: ref.read(chatProvider.notifier).stop,
                onAdd: () => unawaited(_add(recordings)),
                pending: chat.scopeId == _pendingFor ? _pending : const [],
                onRemove: _removePending,
              ),
            ),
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
            active: switch (voice.phase) {
              VoicePhase.listening ||
              VoicePhase.transcribing ||
              VoicePhase.answering => true,
              VoicePhase.idle || VoicePhase.failed => false,
            },
            voice: voice.phase == VoicePhase.listening
                ? () => glowFromLevel(
                    ref.read(voiceMessageProvider.notifier).level,
                  )
                : null,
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
          Flexible(
            child: Text(
              context.l10n.readingRecordings,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.inkMuted),
            ),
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

/// The text box, or a voice message in its place: one fades into the other.
class _VoiceSwap extends StatelessWidget {
  const new({
    required this.voice,
    required this.onCancel,
    required this.onSend,
    required this.onRetry,
    required this.child,
  });

  final VoiceState voice;
  final VoidCallback onCancel;
  final VoidCallback onSend;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final speaking = voice.isActive;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : navBarMotion;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IgnorePointer(
          ignoring: speaking,
          child: ExcludeFocus(
            excluding: speaking,
            child: ExcludeSemantics(
              excluding: speaking,
              child: AnimatedSlide(
                offset: Offset(0, speaking ? 0.4 : 0),
                duration: duration,
                curve: Curves.easeInOutCubic,
                child: AnimatedOpacity(
                  opacity: speaking ? 0 : 1,
                  duration: duration,
                  curve: Curves.easeInOut,
                  child: child,
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          ignoring: !speaking,
          child: AnimatedSwitcher(
            duration: duration,
            child: speaking
                ? _VoiceBar(
                    voice: voice,
                    onCancel: onCancel,
                    onSend: onSend,
                    onRetry: onRetry,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

/// A voice message under way: cancel, how far it has got, and send.
class _VoiceBar extends StatelessWidget {
  const new({
    required this.voice,
    required this.onCancel,
    required this.onSend,
    required this.onRetry,
  });

  final VoiceState voice;
  final VoidCallback onCancel;
  final VoidCallback onSend;
  final VoidCallback onRetry;

  static const _button = 56.0;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final phase = voice.phase;
    final answering = phase == VoicePhase.answering;

    Widget button(
      IconData icon,
      String tooltip,
      VoidCallback onPressed, {
      bool main = false,
    }) => IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: main
            ? tokens.inkButton
            : tokens.surfaceCard.withValues(alpha: 0.92),
        foregroundColor: main ? tokens.onInkButton : tokens.ink,
        fixedSize: const Size.square(_button),
        minimumSize: const Size.square(_button),
      ),
      icon: Icon(icon, size: 26),
    );

    return Row(
      children: [
        if (answering)
          const SizedBox.square(dimension: _button)
        else
          button(Icons.close_rounded, l.cancel, onCancel),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Center(
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surfaceCard.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        switch (phase) {
                          VoicePhase.idle ||
                          VoicePhase.listening => l.voiceListening,
                          VoicePhase.transcribing => l.voiceTranscribing,
                          VoicePhase.answering => l.voiceAnswering,
                          VoicePhase.failed => voice.error ?? '',
                        },
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: phase == VoicePhase.failed
                              ? tokens.recordDot
                              : tokens.ink,
                        ),
                      ),
                    ),
                    if (phase == VoicePhase.listening)
                      Text(
                        formatClock(voice.elapsed),
                        style: text.labelMedium?.copyWith(
                          color: tokens.inkMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        switch (phase) {
          VoicePhase.listening => button(
            Icons.arrow_upward_rounded,
            l.send,
            onSend,
            main: true,
          ),
          VoicePhase.answering => button(
            Icons.stop_rounded,
            l.stop,
            onCancel,
            main: true,
          ),
          VoicePhase.failed when voice.planLimited => button(
            Icons.workspace_premium_outlined,
            l.seePlans,
            () => unawaited(context.push('/plans')),
            main: true,
          ),
          VoicePhase.failed => button(
            voice.heardNothing ? Icons.mic_rounded : Icons.refresh_rounded,
            l.tryAgain,
            onRetry,
            main: true,
          ),
          VoicePhase.idle ||
          VoicePhase.transcribing => const SizedBox.square(dimension: _button),
        },
      ],
    );
  }
}

/// The pill at the bottom: add files, type or speak, send.
class _InputBar extends StatelessWidget {
  const new({
    required this.controller,
    required this.enabled,
    required this.canAdd,
    required this.streaming,
    required this.onSend,
    required this.onSpeak,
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

  /// Asks by voice instead.
  final VoidCallback onSpeak;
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
                  // The microphone makes way for Send once there's text.
                  final typed = value.text.trim().isNotEmpty;
                  final (icon, tooltip, action) = streaming
                      ? (Icons.stop_rounded, l.stop, onStop)
                      : typed
                      ? (Icons.arrow_upward_rounded, l.send, onSend)
                      : (Icons.mic_rounded, l.voiceMessage, onSpeak);
                  return IconButton.filled(
                    tooltip: tooltip,
                    onPressed: streaming || enabled ? action : null,
                    style: IconButton.styleFrom(
                      backgroundColor: tokens.inkButton,
                      foregroundColor: tokens.onInkButton,
                      disabledBackgroundColor: circle,
                      disabledForegroundColor: tokens.inkMuted,
                      fixedSize: const Size.square(_button),
                      minimumSize: const Size.square(_button),
                    ),
                    icon: Icon(icon),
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
