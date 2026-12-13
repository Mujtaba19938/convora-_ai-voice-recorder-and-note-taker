import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Full-width black stadium button (Get started, Continue, Log in).
class InkPillButton extends StatelessWidget {
  const new({
    required this.label,
    required this.onPressed,
    super.key,
    this.busy = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;

  /// Shows a spinner and ignores taps.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: tokens.inkButton,
        foregroundColor: tokens.onInkButton,
        disabledBackgroundColor: tokens.inkButton.withValues(
          alpha: busy ? 1 : 0.35,
        ),
        disabledForegroundColor: tokens.onInkButton,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w500),
      ),
      child: busy
          ? Semantics(
              label: context.l10n.working(label),
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation(tokens.onInkButton),
                ),
              ),
            )
          : Text(label),
    );
  }
}
