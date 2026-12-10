import 'dart:async';

import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Asks once, on the first open after installing, to allow recording with
/// the phone locked. Settings can ask again later.
class BackgroundPermissionPrompt extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<BackgroundPermissionPrompt> createState() =>
      _BackgroundPermissionPromptState();
}

class _BackgroundPermissionPromptState
    extends ConsumerState<BackgroundPermissionPrompt> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  Future<void> _check() async {
    final permissions = ref.read(backgroundPermissionsProvider);
    if (!permissions.isNeeded || ref.read(settingsProvider).backgroundAsked) {
      return;
    }
    final bool allowed;
    try {
      allowed = await permissions.isAllowed();
    } on Object catch (e) {
      debugPrint('Background permission check failed: $e');
      return;
    }
    if (!mounted || allowed) return;
    ref.read(settingsProvider.notifier).markBackgroundAsked();
    final yes = await showBackgroundPermissionDialog(context);
    if (yes && mounted) {
      try {
        await permissions.request();
      } on Object catch (e) {
        debugPrint('Background permission request failed: $e');
      }
      if (mounted) ref.invalidate(backgroundAllowedProvider);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Explains why, before Android's own prompts. True when the user agrees.
Future<bool> showBackgroundPermissionDialog(BuildContext context) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l = context.l10n;
      final tokens = AppTokens.of(context);
      return AlertDialog(
        icon: Icon(Icons.lock_clock_outlined, color: tokens.brand),
        title: Text(l.bgSheetTitle),
        content: Text(l.bgSheetBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.notNow),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.bgAllow),
          ),
        ],
      );
    },
  );
  return yes ?? false;
}
