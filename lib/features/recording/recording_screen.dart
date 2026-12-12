import 'dart:async';
import 'dart:ui';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/recording/consent_notice.dart';
import 'package:convora/features/recording/phone_audio.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/recording/save_recording_sheet.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RecordingScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen>
    with WidgetsBindingObserver {
  RecordingController get _controller =>
      ref.read(recordingControllerProvider.notifier);

  StreamSubscription<String>? _buttonPresses;

  /// Whether a stop is under way, so a second one is ignored.
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _buttonPresses = ref
        .read(backgroundServiceProvider)
        .buttonPresses
        .listen(_onNotificationButton);
    // Start once the provider is live; autoDispose keeps it scoped here.
    // The very first time, the consent note comes first.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showConsentNoticeOnce(context, ref);
      if (mounted) unawaited(_controller.start());
    });
  }

  @override
  void dispose() {
    unawaited(_buttonPresses?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from system settings: try again if access was granted.
    if (state == AppLifecycleState.resumed) {
      ref.read(backgroundKeeperProvider.notifier).recheck();
      unawaited(_controller.retryIfBlocked());
    }
  }

  void _onNotificationButton(String id) {
    switch (id) {
      case NoticeButtons.pause:
        _controller.pause();
      case NoticeButtons.resume:
        _controller.resume();
      case NoticeButtons.stop:
        unawaited(_stopFromNotification());
      case NoticeButtons.mark:
        _controller.mark();
    }
  }

  /// Stop from the notification, often with the phone locked: no sheet to
  /// name it, so it's kept under the default name and transcribed.
  Future<void> _stopFromNotification() async {
    if (_stopping || !ref.read(recordingControllerProvider).isActive) return;
    _stopping = true;
    final controller = _controller;
    final container = ProviderScope.containerOf(context, listen: false);
    final router = GoRouter.of(context);
    final finished = await controller.stop();
    final path = finished.path;
    if (path == null) {
      _stopping = false;
      return; // error state is shown on screen
    }
    saveUnderDefaultName(
      container,
      path: path,
      duration: finished.duration,
      marks: finished.marks,
    );
    if (!mounted) return;
    controller.discard();
    _leave(router);
  }

  Future<void> _stop() async {
    if (_stopping) return;
    _stopping = true;
    final controller = _controller;
    final router = GoRouter.of(context);
    final finished = await controller.stop();
    if (!mounted) return;
    if (finished.path == null) {
      _stopping = false;
      return; // error state is shown on screen
    }
    await showSaveRecordingSheet(
      context,
      path: finished.path!,
      duration: finished.duration,
      marks: finished.marks,
    );
    if (!mounted) return;
    controller.discard();
    _leave(router);
  }

  void _back() {
    _controller.discard();
    _leave(GoRouter.of(context));
  }

  /// Back to where recording was started from; home when it was opened
  /// straight from the widget, tile or app shortcut.
  void _leave(GoRouter router) {
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/');
    }
  }

  void _mark() {
    if (_controller.mark()) unawaited(HapticFeedback.selectionClick());
  }

  Future<void> _switchMic(MicDevice device) async {
    final state = ref.read(recordingControllerProvider);
    if (!state.isActive) {
      _controller.selectDevice(device);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.switchMicTitle),
        content: Text(context.l10n.switchMicBody(device.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.keepCurrent),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.switchAction),
          ),
        ],
      ),
    );
    if ((ok ?? false) && mounted) {
      _controller
        ..discard()
        ..selectDevice(device);
      await _controller.start();
    }
  }

  /// Turns "Phone audio" on or off, explaining it first when turning on.
  Future<void> _togglePhoneAudio() async {
    final enable = !ref.read(settingsProvider).phoneAudio;
    final state = ref.read(recordingControllerProvider);
    // A few seconds in, starting over loses little; past that, say so.
    final startsOver =
        state.isActive &&
        (state.elapsed >= const Duration(seconds: 5) || state.marks.isNotEmpty);
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(enable ? l.phoneAudioTitle : l.phoneAudioOffTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (enable) ...[
              Text(l.phoneAudioBody),
              const SizedBox(height: Space.md),
              Text(l.phoneAudioCallsNote),
            ],
            if (startsOver) ...[
              if (enable) const SizedBox(height: Space.md),
              Text(l.phoneAudioRestart),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(enable ? l.phoneAudioTurnOn : l.phoneAudioTurnOff),
          ),
        ],
      ),
    );
    if ((ok ?? false) && mounted) {
      await _controller.setPhoneAudio(enabled: enable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final state = ref.watch(recordingControllerProvider);
    final phoneAudioOn = ref.watch(
      settingsProvider.select((s) => s.phoneAudio),
    );
    final phoneAudioOffered =
        ref.watch(phoneAudioSupportedProvider).value ?? false;
    ref.listen(
      recordingControllerProvider.select((s) => s.phoneAudioDeclined),
      (was, declined) {
        if (declined && !(was ?? false)) {
          final toaster = Toaster.maybeOf(context);
          if (toaster != null) {
            unawaited(toaster.show(context.l10n.phoneAudioDeclined));
          }
        }
      },
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final sheetOpen = state.status == RecordingStatus.stopped;
    final showRecorder = state.isActive || sheetOpen;

    final body = SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          children: [
            const SizedBox(height: Space.sm),
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: context.l10n.back,
                  onPressed: _back,
                ),
                const Spacer(),
                const ConvoraLogo(),
              ],
            ),
            const SizedBox(height: Space.lg),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                _MicChip(
                  // Phone audio records with the default mic.
                  devices: state.phoneAudio ? const [] : state.devices,
                  selected: state.phoneAudio ? null : state.device,
                  onSelected: (d) => unawaited(_switchMic(d)),
                ),
                if (phoneAudioOffered)
                  _PhoneAudioChip(
                    on: phoneAudioOn,
                    onPressed: () => unawaited(_togglePhoneAudio()),
                  ),
              ],
            ),
            const SizedBox(height: Space.lg),
            const _Headline(),
            const SizedBox(height: Space.xxl + Space.sm),
            if (showRecorder) ...[
              _StatusLabel(status: state.status),
              const SizedBox(height: Space.sm),
              Semantics(
                label: context.l10n.elapsed(formatClock(state.elapsed)),
                excludeSemantics: true,
                child: Text(
                  formatClock(state.elapsed),
                  style: Theme.of(context).textTheme.displayLarge,
                ),
              ),
              const Spacer(),
              LiveWaveform(
                levels: reduceMotion && state.levels.length > 60
                    ? state.levels.sublist(state.levels.length - 60)
                    : state.levels,
              ),
              const Spacer(),
              // Wraps onto a second line when the labels are long, e.g. in
              // Urdu or at a large text size.
              Wrap(
                alignment: WrapAlignment.center,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  GlassPillButton(
                    label: context.l10n.stop,
                    leading: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    onPressed: state.isActive ? () => unawaited(_stop()) : null,
                  ),
                  GlassPillButton(
                    label: state.isRecording
                        ? context.l10n.pause
                        : context.l10n.resume,
                    leading: Icon(
                      state.isRecording
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: state.isActive ? _controller.togglePause : null,
                  ),
                  Semantics(
                    hint: context.l10n.markMomentHint,
                    child: GlassPillButton(
                      label: state.marks.isEmpty
                          ? context.l10n.markMoment
                          : context.l10n.marksCount(state.marks.length),
                      leading: const Icon(
                        Icons.flag_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      onPressed: state.isActive ? _mark : null,
                    ),
                  ),
                ],
              ),
            ] else ...[
              const Spacer(),
              _MicGate(
                state: state,
                onAllow: () => unawaited(_controller.retryIfBlocked()),
                onOpenSettings: () => unawaited(_controller.openSettings()),
                onRetry: () => unawaited(_controller.retryAfterError()),
                onNotNow: _back,
              ),
              const Spacer(),
            ],
            const SizedBox(height: Space.xl),
          ],
        ),
      ),
    );

    return Scaffold(
      body: GradientBackground(
        colors: tokens.recordingGradient,
        child: ImageFiltered(
          enabled: sheetOpen,
          imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: body,
        ),
      ),
    );
  }
}

/// Shown instead of the recorder while waiting for, or lacking, mic access.
class _MicGate extends StatelessWidget {
  const new({
    required this.state,
    required this.onAllow,
    required this.onOpenSettings,
    required this.onRetry,
    required this.onNotNow,
  });

  final RecordingState state;
  final VoidCallback onAllow;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;

    final l = context.l10n;
    final content = switch (state.status) {
      RecordingStatus.permissionDenied => (
        l.micNeededTitle,
        l.micNeededBody,
        l.allowMicrophone,
        onAllow,
      ),
      RecordingStatus.permissionBlocked => (
        l.micOffTitle,
        l.micOffBody,
        l.openSettings,
        onOpenSettings,
      ),
      RecordingStatus.error => (
        l.errorTitle,
        state.errorMessage ?? l.recorderStopped,
        l.tryAgain,
        onRetry,
      ),
      _ => null,
    };

    if (content == null) {
      return Semantics(
        label: l.waitingForMic,
        child: CircularProgressIndicator(color: tokens.brand),
      );
    }
    final (title, message, action, onAction) = content;
    return GlassSurface(
      padding: const EdgeInsets.all(Space.xl),
      tint: tokens.surfaceCard.withValues(alpha: 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: tokens.brand,
            foregroundColor: Colors.white,
            child: Icon(
              state.status == RecordingStatus.error
                  ? Icons.error_outline_rounded
                  : Icons.mic_off_rounded,
            ),
          ),
          const SizedBox(height: Space.lg),
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            message,
            style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: tokens.inkButton,
                foregroundColor: tokens.onInkButton,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
                textStyle: text.labelLarge,
              ),
              child: Text(action),
            ),
          ),
          const SizedBox(height: Space.sm),
          TextButton(
            onPressed: onNotNow,
            style: TextButton.styleFrom(
              foregroundColor: tokens.ink,
              minimumSize: const Size.fromHeight(kMinTap),
            ),
            child: Text(context.l10n.notNow),
          ),
        ],
      ),
    );
  }
}

/// The "Phone audio" switch: records what the phone plays with the mic.
class _PhoneAudioChip extends StatelessWidget {
  const new({required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final foreground = on ? Colors.white : tokens.ink;
    return Semantics(
      button: true,
      toggled: on,
      label: context.l10n.phoneAudio,
      hint: on ? context.l10n.phoneAudioOn : null,
      excludeSemantics: true,
      child: Material(
        color: on ? tokens.brand : tokens.surfaceCard,
        shape: const StadiumBorder(),
        shadowColor: Colors.black.withValues(alpha: 0.2),
        elevation: 2,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: kMinTap - 6),
            padding: const EdgeInsets.symmetric(horizontal: Space.md + 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? Icons.check_rounded : Icons.phone_android_rounded,
                  size: 16,
                  color: foreground,
                ),
                const SizedBox(width: 6),
                Text(
                  context.l10n.phoneAudio,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: foreground, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MicChip extends StatelessWidget {
  const new({
    required this.devices,
    required this.selected,
    required this.onSelected,
  });

  final List<MicDevice> devices;
  final MicDevice? selected;
  final ValueChanged<MicDevice> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final label = selected?.label ?? context.l10n.defaultMic;
    final canPick = devices.length > 1;
    final chip = Container(
      constraints: const BoxConstraints(minHeight: kMinTap - 6),
      padding: const EdgeInsets.symmetric(horizontal: Space.md + 2),
      decoration: BoxDecoration(
        color: tokens.surfaceCard,
        borderRadius: BorderRadius.circular(Radii.pill),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.graphic_eq_rounded, size: 16, color: tokens.ink),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.ink, fontSize: 13),
            ),
          ),
          if (canPick) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: tokens.ink,
            ),
          ],
        ],
      ),
    );
    if (!canPick) {
      return Semantics(label: context.l10n.micNamed(label), child: chip);
    }
    return PopupMenuButton<MicDevice>(
      tooltip: context.l10n.chooseMic,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      color: tokens.surfaceCard,
      itemBuilder: (_) => [
        for (final d in devices)
          CheckedPopupMenuItem(
            value: d,
            checked: d == selected,
            child: Text(d.label),
          ),
      ],
      child: chip,
    );
  }
}

class _Headline extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final style = Theme.of(context).textTheme.displaySmall!;
    return Semantics(
      header: true,
      label: context.l10n.heroLabel,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: context.l10n.heroLead),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    color: tokens.ink.withValues(alpha: 0.08),
                    child: Text(context.l10n.heroAccent, style: style),
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: style,
          ),
          PositionedDirectional(
            start: -14,
            top: style.fontSize! * 0.95,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: tokens.brand,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(
                Icons.graphic_eq_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const new({required this.status});

  final RecordingStatus status;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final recording = status == RecordingStatus.recording;
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Shape differs with state too, so colour isn't the only signal.
          if (recording)
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: tokens.recordDot,
                shape: BoxShape.circle,
              ),
            )
          else
            Icon(Icons.pause_rounded, size: 12, color: tokens.inkMuted),
          const SizedBox(width: 6),
          Text(
            recording ? context.l10n.recordingNow : context.l10n.paused,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
