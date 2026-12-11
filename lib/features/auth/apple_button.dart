import 'dart:async';

import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// "Continue with Apple", shown next to Google sign-in.
///
/// A placeholder for now: Apple sign-in isn't wired up, so a tap only says
/// it's coming. Hidden, like the Google button, when this build has no
/// accounts.
class AppleSignInButton extends ConsumerWidget {
  const new({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(authServiceProvider).isAvailable) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    // Apple's style: black on light screens, white on dark ones.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? Colors.white : Colors.black;
    final foreground = dark ? Colors.black : Colors.white;
    return FilledButton(
      onPressed: enabled
          ? () => unawaited(
              Toaster.of(context).show(l.appleComingSoon, kind: ToastKind.info),
            )
          : null,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ExcludeSemantics(child: Icon(Icons.apple, size: 22)),
          const SizedBox(width: Space.md),
          Flexible(
            child: Text(l.continueWithApple, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
