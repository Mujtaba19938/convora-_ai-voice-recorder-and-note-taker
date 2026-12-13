import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The first time the user records, reminds them to ask before recording
/// other people; never again after that.
Future<void> showConsentNoticeOnce(BuildContext context, WidgetRef ref) async {
  if (ref.read(settingsProvider).consentShown) return;
  final l = context.l10n;
  await showAppDialog<void>(
    context,
    icon: Icons.record_voice_over_outlined,
    title: l.consentTitle,
    message: l.consentBody,
    choices: [DialogChoice(l.consentOk, null)],
  );
  ref.read(settingsProvider.notifier).markConsentShown();
}
