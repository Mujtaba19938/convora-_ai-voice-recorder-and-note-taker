import 'dart:async';
import 'dart:ui';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/recording/save_recording_sheet.dart';
import 'package:convora/theme/tokens.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Start once the provider is live; autoDispose keeps it scoped here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_controller.start());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from system settings: try again if access was granted.
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.retryIfBlocked());
    }
  }

  Future<void> _stop() async {
    final controller = _controller;
    final router = GoRouter.of(context);
    final finished = await controller.stop();
    if (!mounted) return;
    if (finished.path == null) return; // error state is shown on screen
    await showSaveRecordingSheet(
      context,
      path: finished.path!,
      duration: finished.duration,
    );
    if (!mounted) return;
    controller.discard();
    router.pop();
  }

  void _back() {
    _controller.discard();
    GoRouter.of(context).pop();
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
        title: const Text('Switch microphone?'),
        content: Text(
          'Recording will restart using ${device.label}. '
          'What has been recorded so far will be discarded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep current'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Switch'),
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

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final state = ref.watch(recordingControllerProvider);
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
                  tooltip: 'Back',
                  onPressed: _back,
                ),
                const Spacer(),
                const ConvoraLogo(),
              ],
            ),
            const SizedBox(height: Space.lg),
            _MicChip(
              devices: state.devices,
              selected: state.device,
              onSelected: (d) => unawaited(_switchMic(d)),
            ),
            const SizedBox(height: Space.lg),
            const _Headline(),
            const SizedBox(height: Space.xxl + Space.sm),
            if (showRecorder) ...[
              _StatusLabel(status: state.status),
              const SizedBox(height: Space.sm),
              Semantics(
                label: 'Elapsed ${formatClock(state.elapsed)}',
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
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GlassPillButton(
                    label: 'Stop',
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
                  const SizedBox(width: Space.sm),
                  GlassPillButton(
                    label: state.isRecording ? 'Pause' : 'Resume',
                    leading: Icon(
                      state.isRecording
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: state.isActive ? _controller.togglePause : null,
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

    final content = switch (state.status) {
      RecordingStatus.permissionDenied => (
        'Microphone access needed',
        'Convora needs your microphone to record. '
            'Audio stays on your device.',
        'Allow microphone',
        onAllow,
      ),
      RecordingStatus.permissionBlocked => (
        'Microphone is turned off',
        'Microphone access is blocked for Convora. Turn it on in Settings, '
            'then come back to start recording.',
        'Open settings',
        onOpenSettings,
      ),
      RecordingStatus.error => (
        'Something went wrong',
        state.errorMessage ?? 'The recorder stopped unexpectedly.',
        'Try again',
        onRetry,
      ),
      _ => null,
    };

    if (content == null) {
      return Semantics(
        label: 'Waiting for microphone',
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
            child: const Text('Not now'),
          ),
        ],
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
    final label = selected?.label ?? 'Default mic';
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
      return Semantics(label: 'Microphone: $label', child: chip);
    }
    return PopupMenuButton<MicDevice>(
      tooltip: 'Choose microphone',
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
      label: 'AI-Powered Recording Made Simple',
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'AI-Powered\nRecording Made\n'),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    color: tokens.ink.withValues(alpha: 0.08),
                    child: Text('Simple', style: style),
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
            recording ? 'Recording' : 'Paused',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
