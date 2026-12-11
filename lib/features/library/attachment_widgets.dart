import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/export.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user pick photos, a photo from the camera or documents and keeps
/// them with a recording: [recordingId], or one they choose from [choices].
///
/// Returns the recording and what was added, or null when nothing was.
Future<({String recordingId, List<Attachment> added})?> addAttachments(
  BuildContext context,
  WidgetRef ref, {
  String? recordingId,
  List<Recording> choices = const [],
}) async {
  final l = context.l10n;
  final toaster = Toaster.of(context);
  final background = AppTokens.of(context).surfaceCard;
  var id = recordingId;
  if (id == null) {
    if (choices.isEmpty) return null;
    id = choices.length == 1
        ? choices.single.id
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            backgroundColor: background,
            builder: (context) => _RecordingSheet(recordings: choices),
          );
    if (id == null || !context.mounted) return null;
  }
  final repo = ref.read(recordingsProvider.notifier);
  final limit = ref.read(attachmentLimitProvider);
  final room = limit - (repo.byId(id)?.attachments.length ?? 0);
  if (room <= 0) {
    unawaited(toaster.show(l.attachmentsFull(limit), kind: ToastKind.info));
    return null;
  }
  final source = await showModalBottomSheet<PickSource>(
    context: context,
    showDragHandle: true,
    backgroundColor: background,
    builder: (context) => const _SourceSheet(),
  );
  if (source == null) return null;
  final picked = await ref
      .read(attachmentPickerProvider)
      .pick(source, limit: room);
  if (picked.isEmpty) return null;
  final result = await repo.attach(id, picked);
  final name = repo.byId(id)?.name ?? '';
  if (result.skipped > 0) {
    unawaited(toaster.show(l.attachSkipped(limit), kind: ToastKind.info));
  } else if (result.added.isNotEmpty) {
    unawaited(toaster.show(l.attachedTo(result.added.length, name)));
  }
  return result.added.isEmpty ? null : (recordingId: id, added: result.added);
}

IconData attachmentIcon(AttachmentKind kind) => switch (kind) {
  AttachmentKind.image => Icons.image_outlined,
  AttachmentKind.pdf => Icons.picture_as_pdf_outlined,
  AttachmentKind.text => Icons.article_outlined,
};

class _SourceSheet extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final l = context.l10n;
    Widget tile(PickSource source, IconData icon, String label) => ListTile(
      leading: Icon(icon, color: tokens.brand),
      title: Text(label),
      onTap: () => Navigator.of(context).pop(source),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tile(PickSource.photos, Icons.photo_library_outlined, l.attachPhotos),
          tile(PickSource.camera, Icons.photo_camera_outlined, l.attachCamera),
          tile(
            PickSource.documents,
            Icons.description_outlined,
            l.attachDocument,
          ),
        ],
      ),
    );
  }
}

class _RecordingSheet extends StatelessWidget {
  const new({required this.recordings});

  final List<Recording> recordings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final dates = MaterialLocalizations.of(context);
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
              child: Text(
                context.l10n.attachToWhich,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final r in recordings)
              ListTile(
                leading: Icon(Icons.graphic_eq_rounded, color: tokens.brand),
                title: Text(r.name),
                subtitle: Text(dates.formatMediumDate(r.createdAt)),
                onTap: () => Navigator.of(context).pop(r.id),
              ),
          ],
        ),
      ),
    );
  }
}

/// A recording's photos and files, with a button to add more.
class AttachmentsSection extends ConsumerWidget {
  const new({required this.recording, super.key});

  final Recording recording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final items = recording.attachments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.attachmentsTitle,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (items.length < ref.watch(attachmentLimitProvider))
              TextButton.icon(
                onPressed: () => unawaited(
                  addAttachments(context, ref, recordingId: recording.id),
                ),
                icon: const Icon(Icons.add_rounded),
                label: Text(l.addFile),
              ),
          ],
        ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
              itemBuilder: (context, i) =>
                  _AttachmentTile(recordingId: recording.id, item: items[i]),
            ),
          ),
        ],
        const SizedBox(height: Space.xs),
        Text(
          l.attachmentsHint,
          style: text.bodySmall?.copyWith(color: tokens.inkMuted),
        ),
      ],
    );
  }
}

class _AttachmentTile extends ConsumerWidget {
  const new({required this.recordingId, required this.item});

  final String recordingId;
  final Attachment item;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final toaster = Toaster.of(context);
    final files = ref.read(attachmentFilesProvider);
    final bytes = await files.read(item.file);
    if (!context.mounted) return;
    if (bytes == null) {
      unawaited(toaster.show(l.fileMissing, kind: ToastKind.error));
      return;
    }
    if (item.kind == AttachmentKind.pdf) {
      await ref
          .read(shareServiceProvider)
          .shareBytes(bytes, item.name, item.mediaType);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _Viewer(item: item, bytes: bytes),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.removeFileConfirm(item.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.removeFile),
          ),
        ],
      ),
    );
    if (yes ?? false) {
      ref.read(recordingsProvider.notifier).detach(recordingId, item.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final l = context.l10n;
    return Semantics(
      button: true,
      label: item.name,
      hint: l.openFile,
      child: Material(
        color: tokens.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: tokens.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(_open(context, ref)),
          onLongPress: () => unawaited(_remove(context, ref)),
          child: SizedBox(
            width: 96,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.kind == AttachmentKind.image)
                  _Thumbnail(item: item)
                else
                  Padding(
                    padding: const EdgeInsets.all(Space.sm),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(attachmentIcon(item.kind), color: tokens.brand),
                        const SizedBox(height: Space.xs),
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: IconButton(
                    tooltip: l.removeFile,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(_remove(context, ref)),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    style: IconButton.styleFrom(
                      backgroundColor: tokens.surfaceCard.withValues(
                        alpha: 0.85,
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

class _Thumbnail extends ConsumerStatefulWidget {
  const new({required this.item});

  final Attachment item;

  @override
  ConsumerState<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends ConsumerState<_Thumbnail> {
  late final Future<Uint8List?> _bytes = ref
      .read(attachmentFilesProvider)
      .read(widget.item.file);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _bytes,
    builder: (context, snap) {
      final bytes = snap.data;
      if (bytes == null) {
        return Icon(
          Icons.image_outlined,
          color: AppTokens.of(context).inkMuted,
        );
      }
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        cacheWidth: 300,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );
    },
  );
}

/// A photo to zoom into, or a text file to read.
class _Viewer extends StatelessWidget {
  const new({required this.item, required this.bytes});

  final Attachment item;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ),
        body: item.kind == AttachmentKind.image
            ? InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.memory(
                    bytes,
                    semanticLabel: item.name,
                    errorBuilder: (_, _, _) =>
                        Text(l.fileMissing, textAlign: TextAlign.center),
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                child: SelectableText(utf8.decode(bytes, allowMalformed: true)),
              ),
      ),
    );
  }
}
