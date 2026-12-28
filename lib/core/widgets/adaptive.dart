import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Whether [context] should look and behave like an iPhone or Mac app.
///
/// Reads the theme's platform rather than the device, so tests (and
/// `debugDefaultTargetPlatformOverride`) can switch it.
bool isApple(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

/// One button in [showAppDialog].
class DialogChoice<T> {
  const new(
    this.label,
    this.value, {
    this.primary = false,
    this.destructive = false,
  });

  final String label;

  /// What [showAppDialog] returns when this button is pressed.
  final T value;

  /// The action the alert is about: a filled button on Android, bold on
  /// iPhone.
  final bool primary;

  /// Red on iPhone. Apple reserves this for destructive actions the person
  /// didn't deliberately choose (HIG, Alerts › Buttons).
  final bool destructive;
}

/// An alert: Material on Android, the iOS alert on iPhone.
///
/// List [choices] in reading order with Cancel first. Both platforms put
/// it on the leading side, where Apple's guidelines expect it. Returns the
/// pressed choice's value, or null when dismissed.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required List<DialogChoice<T>> choices,
  String? title,
  String? message,
  Widget? content,
  IconData? icon,
}) {
  assert(message == null || content == null, 'pass message or content');
  final body = content ?? (message == null ? null : Text(message));
  if (isApple(context)) {
    return showCupertinoDialog<T>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: title == null ? null : Text(title),
        content: body,
        actions: [
          for (final c in choices)
            CupertinoDialogAction(
              isDefaultAction: c.primary,
              isDestructiveAction: c.destructive,
              onPressed: () => Navigator.pop(dialog, c.value),
              child: Text(c.label),
            ),
        ],
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (dialog) => AlertDialog(
      icon: icon == null ? null : Icon(icon),
      title: title == null ? null : Text(title),
      content: body,
      actions: [
        for (final c in choices)
          if (c.primary)
            FilledButton(
              onPressed: () => Navigator.pop(dialog, c.value),
              child: Text(c.label),
            )
          else
            TextButton(
              onPressed: () => Navigator.pop(dialog, c.value),
              child: Text(c.label),
            ),
      ],
    ),
  );
}

/// One row in [showChoiceSheet].
class SheetChoice<T> {
  const new(
    this.label,
    this.value, {
    this.icon,
    this.subtitle,
    this.selected = false,
    this.destructive = false,
  });

  final String label;

  /// What [showChoiceSheet] returns when this row is picked.
  final T value;

  /// Shown on Android only: iOS action sheets are text.
  final IconData? icon;
  final String? subtitle;

  /// The current choice: ticked on both platforms.
  final bool selected;

  /// Red on iPhone, as Apple's action sheets show destructive choices.
  final bool destructive;
}

/// Choices about an action: a bottom sheet of rows on Android, an iOS
/// action sheet with a separate Cancel button on iPhone. The picked value,
/// or null when dismissed.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required List<SheetChoice<T>> choices,
  String? title,
  Color? iconColor,
  Color? backgroundColor,
}) {
  if (isApple(context)) {
    return showCupertinoModalPopup<T>(
      context: context,
      builder: (sheet) {
        final brand = Theme.of(sheet).colorScheme.primary;
        return CupertinoActionSheet(
          title: title == null ? null : Text(title),
          actions: [
            for (final c in choices)
              CupertinoActionSheetAction(
                isDestructiveAction: c.destructive,
                onPressed: () => Navigator.pop(sheet, c.value),
                child: Semantics(
                  selected: c.selected,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          c.subtitle == null
                              ? c.label
                              : '${c.label} · ${c.subtitle}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (c.selected) ...[
                        const SizedBox(width: Space.sm),
                        Icon(Icons.check_rounded, size: 20, color: brand),
                      ],
                    ],
                  ),
                ),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(sheet),
            child: Text(sheet.l10n.cancel),
          ),
        );
      },
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: backgroundColor,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
            ),
          for (final c in choices)
            ListTile(
              leading: c.icon == null ? null : Icon(c.icon, color: iconColor),
              title: Text(c.label),
              subtitle: c.subtitle == null ? null : Text(c.subtitle!),
              trailing: c.selected ? const Icon(Icons.check_rounded) : null,
              selected: c.selected,
              onTap: () => Navigator.pop(sheet, c.value),
            ),
        ],
      ),
    ),
  );
}

/// A text field for [showAppDialog]'s content: Material on Android, the iOS
/// field on iPhone, where a Material field has no Material ancestor.
class AdaptiveTextField extends StatelessWidget {
  const new({
    required this.controller,
    required this.label,
    this.maxLength,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    if (isApple(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.md),
        child: CupertinoTextField(
          controller: controller,
          autofocus: true,
          placeholder: label,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [
            if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
          ],
          onSubmitted: onSubmitted,
        ),
      );
    }
    return TextField(
      controller: controller,
      autofocus: true,
      maxLength: maxLength,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(labelText: label),
      onSubmitted: onSubmitted,
    );
  }
}
