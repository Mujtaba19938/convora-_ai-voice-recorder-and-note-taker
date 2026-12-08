import 'dart:async';
import 'dart:ui';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/waveform.dart';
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

class _RecordingScreenState extends ConsumerState<RecordingScreen> {
  String _mic = 'Default mic';

  @override
  void initState() {
    super.initState();
    // Start once the provider is live; autoDispose keeps it scoped here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(recordingControllerProvider.notifier).start();
    });
  }

  Future<void> _stop() async {
    final controller = ref.read(recordingControllerProvider.notifier);
    final router = GoRouter.of(context);
    final duration = controller.stop();
    if (!mounted) return;
    final result = await showSaveRecordingSheet(context, duration: duration);
    if (!mounted) return;
    switch (result) {
      case SaveSheetResult.saved:
      case SaveSheetResult.cancelled:
        controller.discard();
        router.pop();
      case SaveSheetResult.dismissed:
        controller.reopen();
    }
  }

  Future<void> _back() async {
    final router = GoRouter.of(context);
    ref.read(recordingControllerProvider.notifier).discard();
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final state = ref.watch(recordingControllerProvider);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final sheetOpen = state.status == RecordingStatus.stopped;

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
                  onPressed: () => unawaited(_back()),
                ),
                const Spacer(),
                const ConvoraLogo(),
              ],
            ),
            const SizedBox(height: Space.lg),
            _MicChip(label: _mic, onSelected: (m) => setState(() => _mic = m)),
            const SizedBox(height: Space.lg),
            const _Headline(),
            const SizedBox(height: Space.xxl + Space.sm),
            _StatusLabel(status: state.status),
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: false,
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
                  ? state.levels.sublist(0, 60)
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
                  onPressed: state.status == RecordingStatus.idle
                      ? null
                      : () => unawaited(_stop()),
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
                  onPressed: () => ref
                      .read(recordingControllerProvider.notifier)
                      .togglePause(),
                ),
              ],
            ),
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

class _MicChip extends StatelessWidget {
  const new({required this.label, required this.onSelected});

  final String label;
  final ValueChanged<String> onSelected;

  static const _options = ['Default mic', 'iPhone microphone', 'AirPods Pro'];

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Choose microphone',
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      color: Colors.white,
      itemBuilder: (_) => [
        for (final o in _options)
          CheckedPopupMenuItem(value: o, checked: o == label, child: Text(o)),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: kMinTap - 6),
        padding: const EdgeInsets.symmetric(horizontal: Space.md + 2),
        decoration: BoxDecoration(
          color: Colors.white,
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
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.ink, fontSize: 13),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: tokens.ink,
            ),
          ],
        ),
      ),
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
