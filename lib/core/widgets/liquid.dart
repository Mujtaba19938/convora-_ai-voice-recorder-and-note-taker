import 'package:convora/core/widgets/glass.dart';
import 'package:convora/theme/tokens.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A bottom sheet of Liquid Glass, as tall as its content.
///
/// Fields, buttons and switches inside draw flat, never as glass on glass.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final tokens = AppTokens.of(context);
  return GlassModalSheet.show<T>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    bottomBorderRadius: 38,
    // Mostly opaque: the screen behind must not read through the text.
    settings: tintedGlass(context, tokens.surfaceCard.withValues(alpha: 0.86)),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    expandedColor: tokens.surfaceCard,
    expandedDarkColor: tokens.surfaceCard,
    builder: (sheet) => InheritedGlassSurfaceStyle(
      surfaceStyle: GlassSurfaceStyle.solid,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          // Clear of the drag handle.
          padding: const EdgeInsets.only(top: Space.xl),
          child: builder(sheet),
        ),
      ),
    ),
  );
}

/// One button in a [GlassAlert].
typedef GlassAlertAction = ({
  String label,
  VoidCallback? onPressed,
  bool primary,
  bool destructive,
});

/// An alert of Liquid Glass, for `showDialog`. Give it Cancel first.
class GlassAlert extends StatelessWidget {
  const new({
    required this.title,
    required this.actions,
    this.content,
    super.key,
  });

  final String? title;
  final Widget? content;
  final List<GlassAlertAction> actions;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final theme = Theme.of(context);
    final title = this.title;
    final content = this.content;
    return Theme(
      // Fields need a darker fill here: the usual one is white on white.
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: tokens.ink.withValues(alpha: 0.07),
        ),
      ),
      child: GlassDialog(
        // Mostly opaque: the screen behind must not read through the text.
        settings: tintedGlass(
          context,
          tokens.surfaceCard.withValues(alpha: 0.9),
        ),
        // The dialog's own title and labels don't take the app's font.
        actionTextStyle: TextStyle(
          fontFamily: theme.textTheme.bodyMedium?.fontFamily,
        ),
        content: InheritedGlassSurfaceStyle(
          surfaceStyle: GlassSurfaceStyle.solid,
          child: Material(
            type: MaterialType.transparency,
            textStyle: theme.textTheme.bodyMedium,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (title != null && content != null)
                  const SizedBox(height: Space.sm),
                if (content != null) Flexible(child: content),
              ],
            ),
          ),
        ),
        actions: [
          for (final a in actions)
            GlassDialogAction(
              label: a.label,
              onPressed: a.onPressed,
              isPrimary: a.primary,
              isDestructive: a.destructive,
              tintColor: a.primary && !a.destructive ? tokens.brand : null,
            ),
        ],
      ),
    );
  }
}

/// A row with a Liquid Glass switch; a tap anywhere on it flips the switch.
class GlassSwitchTile extends StatelessWidget {
  const new({
    required this.title,
    required this.value,
    required this.onChanged,
    this.secondary,
    this.subtitle,
    super.key,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: ListTile(
        enabled: change != null,
        leading: secondary,
        title: title,
        subtitle: subtitle,
        trailing: GlassSwitch(
          value: value,
          activeColor: AppTokens.of(context).brand,
          onChanged: change,
        ),
        onTap: change == null ? null : () => change(!value),
      ),
    );
  }
}

/// One choice in a [GlassSegments].
class GlassChoice<T> {
  const new(this.value, this.label);

  final T value;
  final String label;
}

/// A few choices side by side, with a Liquid Glass pill on the picked one.
class GlassSegments<T> extends StatelessWidget {
  const new({
    required this.choices,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<GlassChoice<T>> choices;
  final T selected;

  /// Null disables the control.
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    // Taller with large text, so labels aren't cut.
    final height = MediaQuery.textScalerOf(context)
        .scale(kMinTap)
        .clamp(kMinTap, 72.0);
    return GlassSegmentedControl(
      height: height,
      useOwnLayer: true,
      enabled: onSelected != null,
      backgroundColor: tokens.ink.withValues(alpha: 0.07),
      // The usual grey pill is too light for the green label in dark mode.
      indicatorColor: Theme.of(context).brightness == Brightness.dark
          ? tokens.brand.withValues(alpha: 0.2)
          : null,
      selectedTextStyle: style?.copyWith(
        color: tokens.brand,
        fontWeight: FontWeight.w600,
      ),
      unselectedTextStyle: style?.copyWith(color: tokens.ink),
      segments: [for (final c in choices) GlassSegment(label: c.label)],
      selectedIndex: choices.indexWhere((c) => c.value == selected),
      onSegmentSelected: (i) => onSelected?.call(choices[i].value),
    );
  }
}
