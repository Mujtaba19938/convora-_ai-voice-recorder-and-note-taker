import 'dart:async';

import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/ai/connection.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Finishes recordings that were waiting for the internet, by itself.
///
/// While any are waiting it checks every [every] whether the AI service can
/// be reached, and also right away when the app opens or comes back to the
/// front. They're done one at a time, oldest first. In offline mode the
/// ones without a transcript don't wait: the phone transcribes them, and
/// only their summary is left for later.
class CatchUp extends Notifier<void> {
  static const every = Duration(seconds: 15);

  Timer? _timer;
  bool _running = false;

  @override
  void build() {
    ref
      ..onDispose(() => _timer?.cancel())
      ..listen(
        recordingsProvider.select((all) => all.any((r) => r.isWaiting)),
        (_, waiting) => _watch(waiting: waiting),
        fireImmediately: true,
      )
      // Offline mode is ready to use now.
      ..listen(offlineModeProvider.select((o) => o.isReady), (_, ready) {
        if (ready) unawaited(run());
      });
    unawaited(_onLoaded());
  }

  /// Recordings left waiting when the app was last closed.
  Future<void> _onLoaded() async {
    await ref.read(recordingsProvider.notifier).ready;
    if (ref.mounted) await run();
  }

  void _watch({required bool waiting}) {
    _timer?.cancel();
    _timer = waiting ? Timer.periodic(every, (_) => unawaited(run())) : null;
  }

  /// Tries the waiting recordings now, stopping if the connection is gone.
  Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      final tried = <String>{};
      while (ref.mounted) {
        // Signed out, the server would turn them down.
        if (ref.read(authServiceProvider).isAvailable &&
            ref.read(authProvider) == null) {
          return;
        }
        final next = ref
            .read(recordingsProvider)
            .where((r) => r.isWaiting && !tried.contains(r.id))
            .toList();
        if (next.isEmpty) return;
        final online = await ref.read(connectionProvider).online();
        if (!ref.mounted) return;
        final processor = ref.read(aiProcessorProvider.notifier);
        final can = online
            ? next
            : next.where(processor.canTranscribeHere).toList();
        if (can.isEmpty) return;
        // Newest first in the library.
        final id = can.last.id;
        tried.add(id);
        await processor.process(id);
      }
    } finally {
      _running = false;
    }
  }
}

final catchUpProvider = NotifierProvider<CatchUp, void>(CatchUp.new);
