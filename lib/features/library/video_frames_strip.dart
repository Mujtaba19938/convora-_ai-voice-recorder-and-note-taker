import 'dart:async';
import 'dart:typed_data';

import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/recording_detail_screen.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The stills taken from a video, in time order, each with its time; a tap
/// plays the sound from there.
class VideoFramesStrip extends StatelessWidget {
  const new({required this.frames, required this.onPlayFrom, super.key});

  final List<VideoFrame> frames;
  final ValueChanged<Duration> onPlayFrom;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.movie_outlined,
              size: 18,
              color: AppTokens.of(context).brand,
            ),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text(
                context.l10n.videoFrames,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: frames.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
            itemBuilder: (context, i) => _FrameTile(
              frame: frames[i],
              onTap: () => onPlayFrom(frames[i].at),
            ),
          ),
        ),
      ],
    );
  }
}

class _FrameTile extends ConsumerStatefulWidget {
  const new({required this.frame, required this.onTap});

  final VideoFrame frame;
  final VoidCallback onTap;

  @override
  ConsumerState<_FrameTile> createState() => _FrameTileState();
}

class _FrameTileState extends ConsumerState<_FrameTile> {
  late final Future<Uint8List?> _bytes = ref
      .read(attachmentFilesProvider)
      .read(widget.frame.file);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final time = clockTime(widget.frame.at);
    return Semantics(
      button: true,
      label: context.l10n.videoFrameAt(time),
      excludeSemantics: true,
      child: Material(
        color: tokens.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: tokens.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: SizedBox(
            width: 140,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FutureBuilder(
                  future: _bytes,
                  builder: (context, snap) {
                    final bytes = snap.data;
                    if (bytes == null) {
                      return Icon(Icons.movie_outlined, color: tokens.inkMuted);
                    }
                    return Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      cacheWidth: 420,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    );
                  },
                ),
                PositionedDirectional(
                  start: Space.xs,
                  bottom: Space.xs,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xB3000000),
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        time,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: const Color(0xFFFFFFFF)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
