import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_tab.dart';
import 'package:convora/features/ai/voice_message.dart';
import 'package:convora/features/background/background_permission_prompt.dart';
import 'package:convora/features/home/home_screen.dart';
import 'package:convora/features/library/history_tab.dart';
import 'package:convora/features/library/share_import_listener.dart';
import 'package:convora/features/library/widget_recordings.dart';
import 'package:convora/features/reminders/calendar_tab.dart';
import 'package:convora/features/settings/settings_tab.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum AppTab {
  record(Icons.radio_button_checked),
  history(Icons.history_rounded),
  calendar(Icons.calendar_month_rounded),
  ai(Icons.auto_awesome),
  settings(Icons.settings_rounded);

  new(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    record => l.tabRecord,
    history => l.tabHistory,
    calendar => l.tabCalendar,
    ai => l.tabAi,
    settings => l.tabSettings,
  };
}

/// The tab the shell shows; other screens can switch it.
class SelectedTab extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.record;

  // A method reads better as a tear-off for the nav pill.
  // ignore: use_setters_to_change_properties
  void select(AppTab tab) => state = tab;
}

final selectedTabProvider = NotifierProvider<SelectedTab, AppTab>(
  SelectedTab.new,
);

/// Whether the AI chat has put the tab bar away, to leave room for an answer.
class NavBarHidden extends Notifier<bool> {
  @override
  bool build() => false;

  void hide() => state = true;
  void show() => state = false;
}

final navBarHiddenProvider = NotifierProvider<NavBarHidden, bool>(
  NavBarHidden.new,
);

/// How long the tab bar takes to go or come back.
const navBarMotion = Duration(milliseconds: 420);

/// Height of the floating tab bar.
const double _navBarHeight = 64;

/// Room the floating tab bar takes at the bottom of a tab, above the safe
/// area.
const double navPillClearance = Space.lg + _navBarHeight + Space.sm;

/// Gradient background, tab content and the floating tab bar.
class AppShell extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final tab = ref.watch(selectedTabProvider);
    // Anywhere but the chat it's back.
    void showBar(Object? _, Object? _) =>
        ref.read(navBarHiddenProvider.notifier).show();
    ref
      ..listen(selectedTabProvider, showBar)
      ..listen(aiTabModeProvider, showBar);
    final hidden = tab == AppTab.ai && ref.watch(navBarHiddenProvider);
    final speaking =
        tab == AppTab.ai &&
        ref.watch(voiceMessageProvider.select((v) => v.isActive));
    return PopScope(
      // Back ends a voice message, then brings the bar back, and only then
      // leaves the app.
      canPop: !hidden && !speaking,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (speaking) {
          unawaited(ref.read(voiceMessageProvider.notifier).cancel());
        } else {
          ref.read(navBarHiddenProvider.notifier).show();
        }
      },
      child: BackgroundPermissionPrompt(
        child: ShareImportListener(
          child: WidgetRecordingsListener(
            child: Scaffold(
              extendBody: true,
              // Tabs keep their full height and see the keyboard inset
              // themselves: the chat input rides on the keyboard, which
              // simply covers the pill.
              resizeToAvoidBottomInset: false,
              body: GradientBackground(
                colors: tokens.homeGradient,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IndexedStack(
                        index: tab.index,
                        children: const [
                          HomeTab(),
                          HistoryTab(),
                          CalendarTab(),
                          AiTab(),
                          SettingsTab(),
                        ],
                      ),
                    ),
                    Positioned(
                      left: Space.lg,
                      right: Space.lg,
                      bottom: MediaQuery.paddingOf(context).bottom + Space.lg,
                      child: Center(
                        // Wide on phones; not stretched across a tablet.
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: _HideableBar(
                            hidden: hidden,
                            child: _NavPill(
                              selected: tab,
                              onSelected: ref
                                  .read(selectedTabProvider.notifier)
                                  .select,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides the tab bar down and fades it out, or back in.
class _HideableBar extends StatelessWidget {
  const new({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : navBarMotion;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: AnimatedSlide(
          offset: Offset(0, hidden ? 0.6 : 0),
          duration: duration,
          curve: Curves.easeInOutCubic,
          child: AnimatedOpacity(
            opacity: hidden ? 0 : 1,
            duration: duration,
            curve: Curves.easeInOut,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The floating tab bar, as on iPhone: a capsule with the five tabs
/// side by side, each an icon over its name, and a soft capsule behind
/// the one that's open.
class _NavPill extends StatelessWidget {
  const new({required this.selected, required this.onSelected});

  final AppTab selected;
  final ValueChanged<AppTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return GlassSurface(
      role: GlassRole.controls,
      radius: Radii.pill,
      padding: const EdgeInsets.all(5),
      tint: Color.alphaBlend(
        tokens.brand.withValues(alpha: 0.10),
        // Solid: content scrolls under it, and nothing is blurred.
        tokens.surfaceCard,
      ),
      child: SizedBox(
        height: _navBarHeight - 10,
        child: Row(
          children: [
            for (final tab in AppTab.values)
              Expanded(
                child: _NavItem(
                  tab: tab,
                  selected: tab == selected,
                  onTap: () => onSelected(tab),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const new({required this.tab, required this.selected, required this.onTap});

  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final label = tab.label(context.l10n);
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlassPressable(
          child: AnimatedContainer(
            duration: animate
                ? const Duration(milliseconds: 220)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.pill),
              color: selected
                  ? tokens.brand.withValues(alpha: 0.16)
                  : Colors.transparent,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  tab.icon,
                  size: 24,
                  color: selected ? tokens.brand : tokens.ink,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  // The bar keeps its size with large text; the names
                  // stay readable and the screen reader says them in full.
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.2),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? tokens.brand : tokens.ink,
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
