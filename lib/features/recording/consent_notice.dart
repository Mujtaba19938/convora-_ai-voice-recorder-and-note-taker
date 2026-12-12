import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The first time the user records, reminds them to ask before recording
/// other people; never again after that.
Future<void> showConsentNoticeOnce(BuildContext context, WidgetRef ref) async {
  if (ref.read(settingsProvider).consentShown) return;
  final l = context.l10n;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.record_voice_over_outlined),
      title: Text(l.consentTitle),
      content: Text(l.consentBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.consentOk),
        ),
      ],
    ),
  );
  ref.read(settingsProvider.notifier).markConsentShown();
}
