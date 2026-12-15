import 'dart:async';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Turns audio shared into the app (e.g. a WhatsApp voice note) into a
/// recording and opens it.
///
/// It sits in the signed-in shell, so a share that opened the app while
/// signed out waits in the share sheet's inbox until the user is in.
class ShareImportListener extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ShareImportListener> createState() =>
      _ShareImportListenerState();
}

class _ShareImportListenerState extends ConsumerState<ShareImportListener> {
  StreamSubscription<List<SharedFile>>? _sub;
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    final inbox = ref.read(shareInboxProvider);
    _sub = inbox.incoming.listen(
      _enqueue,
      onError: (Object e, StackTrace st) =>
          debugPrint('Receiving shared files failed: $e\n$st'),
    );
    unawaited(
      inbox.initial().then(
        _enqueue,
        onError: (Object e, StackTrace st) {
          debugPrint('Reading shared files failed: $e\n$st');
        },
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _enqueue(List<SharedFile> files) {
    if (files.isEmpty) return;
    // One share at a time, in order.
    _queue = _queue.then((_) => _import(files));
  }

  Future<void> _import(List<SharedFile> files) async {
    final importer = ref.read(audioImporterProvider);
    final inbox = ref.read(shareInboxProvider);
    final results = [for (final f in files) await importer.import(f)];
    await inbox.done();
    if (!mounted) return;
    final l = context.l10n;
    final toast = Toaster.of(context);
    final imported = results.whereType<Imported>().toList();
    final String message;
    if (imported.isNotEmpty) {
      message = imported.any((r) => r.video)
          ? l.importedVideo
          : l.importedVoiceNote;
    } else if (results.any((r) => r is ImportFailed)) {
      message = l.importFailed;
    } else {
      message = l.unsupportedAudio;
    }
    unawaited(
      toast.show(
        message,
        kind: imported.isEmpty ? ToastKind.error : ToastKind.success,
      ),
    );
    if (imported.length == 1) {
      unawaited(context.push('/recording/${imported.single.id}'));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
