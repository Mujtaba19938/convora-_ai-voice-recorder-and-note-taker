import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/waveform.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum SaveSheetResult { saved, cancelled, dismissed }

Future<SaveSheetResult> showSaveRecordingSheet(
  BuildContext context, {
  required Duration duration,
}) async {
  final result = await showModalBottomSheet<SaveSheetResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.05),
    builder: (_) => SaveRecordingSheet(duration: duration),
  );
  return result ?? SaveSheetResult.dismissed;
}

class SaveRecordingSheet extends ConsumerStatefulWidget {
  const new({required this.duration, super.key});

  final Duration duration;

  @override
  ConsumerState<SaveRecordingSheet> createState() => _SaveRecordingSheetState();
}

class _SaveRecordingSheetState extends ConsumerState<SaveRecordingSheet> {
  late final TextEditingController _name;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    _name = TextEditingController(
      text: 'Recording ${months[now.month - 1]} ${now.day}',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    ref
        .read(recordingsProvider.notifier)
        .add(
          name: name.isEmpty ? 'Untitled recording' : name,
          duration: widget.duration,
        );
    Navigator.of(context).pop(SaveSheetResult.saved);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.lg,
            Space.lg,
            Space.lg,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(Radii.xl),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 30,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Name This Recording',
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                  CircleIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Close',
                    size: 36,
                    onPressed: () =>
                        Navigator.of(context).pop(SaveSheetResult.dismissed),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Container(
                padding: const EdgeInsets.all(Space.xs + 2),
                decoration: BoxDecoration(
                  color: Palette.mist,
                  borderRadius: BorderRadius.circular(Radii.sm + 2),
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: _playing ? 'Pause preview' : 'Play preview',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radii.sm),
                        onTap: () => setState(() => _playing = !_playing),
                        child: Container(
                          width: kMinTap - 4,
                          height: kMinTap - 4,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(Radii.sm),
                          ),
                          child: Icon(
                            _playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: tokens.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: StaticWaveform(
                        color: tokens.inkMuted,
                        bars: 34,
                        seed: 3,
                        barWidth: 1.4,
                        height: 30,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: tokens.recordDot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      formatLong(widget.duration),
                      style: text.bodySmall?.copyWith(
                        color: tokens.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Recording name',
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                ),
              ),
              const SizedBox(height: Space.lg),
              Row(
                children: [
                  Expanded(
                    child: _SheetButton(
                      label: 'Cancel',
                      background: Palette.mist,
                      foreground: tokens.ink,
                      onPressed: () =>
                          Navigator.of(context).pop(SaveSheetResult.cancelled),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: _SheetButton(
                      label: 'Save',
                      background: tokens.ink,
                      foreground: Colors.white,
                      onPressed: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const new({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(50),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      child: Text(label),
    );
  }
}
